import Foundation
import UserNotifications
import DailyReadingCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

public struct InAppNotificationBanner: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let subtitle: String
    public let body: String
    public let sfSymbol: String

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String,
        body: String,
        sfSymbol: String = "bell.badge.fill"
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.sfSymbol = sfSymbol
    }
}

@MainActor
public final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    public static let shared = NotificationManager()

    @Published public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published public private(set) var scheduledSpecs: [ScheduledNotificationSpec] = []
    @Published public private(set) var lastDebugBannerSummary: String? = nil
    @Published public var activeInAppBanner: InAppNotificationBanner? = nil

    private var bannerDismissTask: Task<Void, Never>? = nil

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    /// Ensures macOS and iOS actually display notification banners & sound even when Daily Reading is open in the foreground.
    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .list, .sound]
    }

    public func presentInAppBanner(title: String, subtitle: String, body: String, sfSymbol: String = "bell.badge.fill") {
        let banner = InAppNotificationBanner(title: title, subtitle: subtitle, body: body, sfSymbol: sfSymbol)
        activeInAppBanner = banner
        bannerDismissTask?.cancel()
        bannerDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_500_000_000)
            guard !Task.isCancelled else { return }
            if self?.activeInAppBanner?.id == banner.id {
                self?.activeInAppBanner = nil
            }
        }
    }

    public func dismissInAppBanner() {
        bannerDismissTask?.cancel()
        activeInAppBanner = nil
    }

    public func openSystemNotificationSettings() {
        #if os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
        #elseif os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #endif
    }

    public func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        self.authorizationStatus = settings.authorizationStatus
    }

    public func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorizationStatus()
            if granted {
                registerForSilentCloudKitPush()
            }
            return granted
        } catch {
            await refreshAuthorizationStatus()
            return false
        }
    }

    /// Registers for silent remote pushes (`content-available: 1`) so CloudKit Private Database
    /// changes from Mac wake iPhone/iPad in the background to cancel tonight's 22:00 guilt-trip nudge.
    public func registerForSilentCloudKitPush() {
        #if os(iOS)
        UIApplication.shared.registerForRemoteNotifications()
        #elseif os(macOS)
        NSApplication.shared.registerForRemoteNotifications()
        #endif
    }

    /// Reconciles local `UNUserNotificationCenter` triggers (`06:30`, `22:00`, `22:30` BJT plus smart
    /// exam countdown, mistake clinic, and afternoon reading spark triggers) against synced state.
    public func syncSchedule(
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        weeklyQuizzes: [WeeklyCraftQuizDTO] = [],
        monthlyExams: [MonthlyExamDTO] = [],
        preferences: ReaderPreferences,
        now: Date = Date()
    ) async {
        let coreSpecs = BJTScheduler.buildDailySchedule(
            now: now,
            readings: readings,
            craftNotes: craftNotes,
            preferences: preferences,
            suppressCelebratoryNightlyIfCompleted: false
        )
        let smartSpecs = BJTScheduler.buildSmartContextualNotifications(
            now: now,
            readings: readings,
            craftNotes: craftNotes,
            weeklyQuizzes: weeklyQuizzes,
            monthlyExams: monthlyExams,
            preferences: preferences
        )
        let allSpecs = coreSpecs + smartSpecs
        self.scheduledSpecs = allSpecs

        let center = UNUserNotificationCenter.current()
        // Remove previous Daily Reading scheduled slots before installing refreshed BJT triggers
        let pending = await center.pendingNotificationRequests()
        let managedIds = pending
            .map(\.identifier)
            .filter { $0.hasPrefix("daily_reading_") }
        if !managedIds.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: managedIds)
        }

        guard preferences.notificationsEnabled else { return }
        await refreshAuthorizationStatus()
        guard authorizationStatus == .authorized || authorizationStatus == .provisional else { return }

        let targetTZ = BJTScheduler.resolvedTimeZone(preferences.timezoneIdentifier)
        for spec in allSpecs where !spec.isSuppressedDueToCrossDeviceCompletion {
            let content = UNMutableNotificationContent()
            content.title = spec.title
            content.subtitle = spec.subtitle
            content.body = spec.body
            content.sound = .default

            var dateMatching = DateComponents()
            dateMatching.timeZone = targetTZ
            dateMatching.hour = spec.hour
            dateMatching.minute = spec.minute

            let isCoreDaily = (spec.slot == .morningReadingDrop || spec.slot == .nightlyOwlCheckIn || spec.slot == .eveningCraftModule)
            let trigger = UNCalendarNotificationTrigger(dateMatching: dateMatching, repeats: isCoreDaily)
            let request = UNNotificationRequest(
                identifier: spec.slot.rawValue,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    /// Smart cross-device cancellation: called immediately when local or CloudKit-synced `completed == true`
    /// arrives for today's BJT reading, removing any pending guilt-trip alert from Notification Center.
    public func cancelNightlyGuiltTripForCompletedDay(
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        preferences: ReaderPreferences
    ) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [
            DailyNotificationSlot.nightlyOwlCheckIn.rawValue,
            DailyNotificationSlot.afternoonReadingSpark.rawValue
        ])
        center.removeDeliveredNotifications(withIdentifiers: [
            DailyNotificationSlot.nightlyOwlCheckIn.rawValue,
            DailyNotificationSlot.afternoonReadingSpark.rawValue
        ])
        await syncSchedule(readings: readings, craftNotes: craftNotes, preferences: preferences)
    }

    /// Fires an immediate 1-second local notification (plus an instant in-app banner preview) so the user
    /// can test any of the 3 escalating Duolingo-style Owl tiers even if macOS Focus / Do Not Disturb is active.
    public func fireImmediateDebugPreview(_ evaluation: OwlCheckInEvaluation) async {
        presentInAppBanner(
            title: evaluation.headline,
            subtitle: evaluation.badgeLabel,
            body: evaluation.message,
            sfSymbol: evaluation.state.sfSymbolName
        )

        let granted = await requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = evaluation.headline
        content.subtitle = evaluation.badgeLabel
        content.body = evaluation.message
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let reqId = "daily_reading_debug_preview_\(evaluation.state.rawValue)_\(Int(Date().timeIntervalSince1970))"
        let request = UNNotificationRequest(identifier: reqId, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)

        if granted {
            self.lastDebugBannerSummary = "Sent system + in-app alert: \(evaluation.headline)"
        } else {
            self.lastDebugBannerSummary = "Shown in-app preview. Enable Daily Reading in System Settings -> Notifications to also see macOS/iOS lock-screen banners."
        }
    }

    /// Fires an immediate 1-second preview of any smart contextual notification (exam countdown, mistake clinic, etc.).
    public func fireImmediateSpecPreview(_ spec: ScheduledNotificationSpec) async {
        presentInAppBanner(
            title: spec.title,
            subtitle: spec.subtitle,
            body: spec.body,
            sfSymbol: "bell.badge.fill"
        )

        let granted = await requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = spec.title
        content.subtitle = spec.subtitle
        content.body = spec.body
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let reqId = "daily_reading_debug_spec_\(spec.slot.rawValue)_\(Int(Date().timeIntervalSince1970))"
        let request = UNNotificationRequest(identifier: reqId, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)

        if granted {
            self.lastDebugBannerSummary = "Sent system + in-app alert: \(spec.title)"
        } else {
            self.lastDebugBannerSummary = "Shown in-app preview. Enable Daily Reading in System Settings -> Notifications to also see macOS/iOS banners."
        }
    }
}
