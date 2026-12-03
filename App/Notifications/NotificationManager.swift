import Foundation
import UserNotifications
import DailyReadingCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

@MainActor
public final class NotificationManager: ObservableObject {
    public static let shared = NotificationManager()

    @Published public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published public private(set) var scheduledSpecs: [ScheduledNotificationSpec] = []
    @Published public private(set) var lastDebugBannerSummary: String? = nil

    private init() {}

    public func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        self.authorizationStatus = settings.authorizationStatus
    }

    public func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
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

    /// Reconciles local `UNUserNotificationCenter` triggers (`06:30`, `22:00`, `22:30` BJT)
    /// against current completion state across synced devices.
    public func syncSchedule(
        readings: [ReadingEntryDTO],
        craftNotes: [CraftNoteDTO],
        preferences: ReaderPreferences,
        now: Date = Date()
    ) async {
        let specs = BJTScheduler.buildDailySchedule(
            now: now,
            readings: readings,
            craftNotes: craftNotes,
            preferences: preferences,
            suppressCelebratoryNightlyIfCompleted: false
        )
        self.scheduledSpecs = specs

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
        for spec in specs where !spec.isSuppressedDueToCrossDeviceCompletion {
            let content = UNMutableNotificationContent()
            content.title = spec.title
            content.subtitle = spec.subtitle
            content.body = spec.body
            content.sound = .default

            var dateMatching = DateComponents()
            dateMatching.timeZone = targetTZ
            dateMatching.hour = spec.hour
            dateMatching.minute = spec.minute

            let trigger = UNCalendarNotificationTrigger(dateMatching: dateMatching, repeats: true)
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
        center.removePendingNotificationRequests(withIdentifiers: [DailyNotificationSlot.nightlyOwlCheckIn.rawValue])
        center.removeDeliveredNotifications(withIdentifiers: [DailyNotificationSlot.nightlyOwlCheckIn.rawValue])
        await syncSchedule(readings: readings, craftNotes: craftNotes, preferences: preferences)
    }

    /// Fires an immediate 1-second local notification so the user can preview any of the 3 escalating
    /// Duolingo-style Owl tiers (or Celebrate state) right from Settings.
    public func fireImmediateDebugPreview(_ evaluation: OwlCheckInEvaluation) async {
        _ = await requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = evaluation.headline
        content.subtitle = evaluation.badgeLabel
        content.body = evaluation.message
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let reqId = "daily_reading_debug_preview_\(evaluation.state.rawValue)"
        let request = UNNotificationRequest(identifier: reqId, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
        self.lastDebugBannerSummary = "Queued '\(evaluation.state.rawValue)' banner: \(evaluation.headline)"
    }
}
