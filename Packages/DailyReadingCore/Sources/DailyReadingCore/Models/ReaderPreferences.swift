import Foundation

public enum ReaderTheme: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case paper = "Paper"
    case sepia = "Sepia"
    case dark = "Dark"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .paper: return "Warm Ivory & Ink"
        case .sepia: return "Archival Vellum"
        case .dark: return "Midnight Study"
        }
    }

    public var backgroundHex: String {
        switch self {
        case .paper: return "#FAF8F3"
        case .sepia: return "#F3E9D7"
        case .dark: return "#161618"
        }
    }

    public var elevatedSurfaceHex: String {
        switch self {
        case .paper: return "#FFFFFF"
        case .sepia: return "#FAF2E4"
        case .dark: return "#202024"
        }
    }

    public var primaryTextHex: String {
        switch self {
        case .paper: return "#1C1A17"
        case .sepia: return "#2B2118"
        case .dark: return "#EDE9E0"
        }
    }

    public var secondaryTextHex: String {
        switch self {
        case .paper: return "#5C564E"
        case .sepia: return "#695846"
        case .dark: return "#A39E93"
        }
    }

    public var accentHex: String {
        switch self {
        case .paper: return "#7C2D26"
        case .sepia: return "#8A3B22"
        case .dark: return "#D49B6A"
        }
    }
}

public enum ReaderFontFamily: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case georgia = "Georgia"
    case newYork = "New York"
    case palatino = "Palatino"
    case baskerville = "Baskerville"

    public var id: String { rawValue }

    public var postScriptFamilyName: String {
        switch self {
        case .georgia: return "Georgia"
        case .newYork: return "New York"
        case .palatino: return "Palatino"
        case .baskerville: return "Baskerville"
        }
    }
}

public enum ReadingColumnWidth: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case compact = "Compact"
    case standard = "Balanced"
    case wide = "Wide"
    case full = "Full Screen"

    public var id: String { rawValue }

    public var normalMaxWidth: Double {
        switch self {
        case .compact: return 580
        case .standard: return 680
        case .wide: return 840
        case .full: return 1120
        }
    }

    public var focusMaxWidth: Double {
        switch self {
        case .compact: return 740
        case .standard: return 920
        case .wide: return 1080
        case .full: return 1320
        }
    }
}

public struct ReaderPreferences: Codable, Hashable, Sendable {
    public var theme: ReaderTheme
    public var fontFamily: ReaderFontFamily
    public var fontSizePoints: Double
    public var globalFontScale: Double
    public var lineSpacingPoints: Double
    public var paragraphSpacingPoints: Double
    public var readingColumnWidth: ReadingColumnWidth
    public var minimalistMode: Bool
    public var showLineNumbersForVerse: Bool
    public var timezoneIdentifier: String
    public var morningDropHour: Int
    public var morningDropMinute: Int
    public var nightlyCheckInHour: Int
    public var nightlyCheckInMinute: Int
    public var eveningCraftHour: Int
    public var eveningCraftMinute: Int
    public var notificationsEnabled: Bool
    public var enableExamCountdownAlerts: Bool
    public var enableMistakeReviewAlerts: Bool
    public var enableAfternoonSparkAlert: Bool
    public var hideFutureSpoilers: Bool
    public var requireCompletionBeforeAdvancing: Bool
    public var manuallyUnlockedDays: [Int]
    public var preferredNarrationVoice: String

    public init(
        theme: ReaderTheme = .paper,
        fontFamily: ReaderFontFamily = .georgia,
        fontSizePoints: Double = 18.0,
        globalFontScale: Double = 1.0,
        lineSpacingPoints: Double = 7.0,
        paragraphSpacingPoints: Double = 14.0,
        readingColumnWidth: ReadingColumnWidth = .standard,
        minimalistMode: Bool = false,
        showLineNumbersForVerse: Bool = true,
        timezoneIdentifier: String = "Asia/Shanghai",
        morningDropHour: Int = 6,
        morningDropMinute: Int = 30,
        nightlyCheckInHour: Int = 22,
        nightlyCheckInMinute: Int = 0,
        eveningCraftHour: Int = 22,
        eveningCraftMinute: Int = 30,
        notificationsEnabled: Bool = true,
        enableExamCountdownAlerts: Bool = true,
        enableMistakeReviewAlerts: Bool = true,
        enableAfternoonSparkAlert: Bool = false,
        hideFutureSpoilers: Bool = true,
        requireCompletionBeforeAdvancing: Bool = true,
        manuallyUnlockedDays: [Int] = [],
        preferredNarrationVoice: String = "Charon"
    ) {
        self.theme = theme
        self.fontFamily = fontFamily
        self.fontSizePoints = fontSizePoints
        self.globalFontScale = globalFontScale
        self.lineSpacingPoints = lineSpacingPoints
        self.paragraphSpacingPoints = paragraphSpacingPoints
        self.readingColumnWidth = readingColumnWidth
        self.minimalistMode = minimalistMode
        self.showLineNumbersForVerse = showLineNumbersForVerse
        self.timezoneIdentifier = timezoneIdentifier
        self.morningDropHour = morningDropHour
        self.morningDropMinute = morningDropMinute
        self.nightlyCheckInHour = nightlyCheckInHour
        self.nightlyCheckInMinute = nightlyCheckInMinute
        self.eveningCraftHour = eveningCraftHour
        self.eveningCraftMinute = eveningCraftMinute
        self.notificationsEnabled = notificationsEnabled
        self.enableExamCountdownAlerts = enableExamCountdownAlerts
        self.enableMistakeReviewAlerts = enableMistakeReviewAlerts
        self.enableAfternoonSparkAlert = enableAfternoonSparkAlert
        self.hideFutureSpoilers = hideFutureSpoilers
        self.requireCompletionBeforeAdvancing = requireCompletionBeforeAdvancing
        self.manuallyUnlockedDays = manuallyUnlockedDays
        self.preferredNarrationVoice = preferredNarrationVoice
    }

    private enum CodingKeys: String, CodingKey {
        case theme
        case fontFamily
        case fontSizePoints
        case globalFontScale
        case lineSpacingPoints
        case paragraphSpacingPoints
        case readingColumnWidth
        case minimalistMode
        case showLineNumbersForVerse
        case timezoneIdentifier
        case morningDropHour
        case morningDropMinute
        case nightlyCheckInHour
        case nightlyCheckInMinute
        case eveningCraftHour
        case eveningCraftMinute
        case notificationsEnabled
        case enableExamCountdownAlerts
        case enableMistakeReviewAlerts
        case enableAfternoonSparkAlert
        case hideFutureSpoilers
        case requireCompletionBeforeAdvancing
        case manuallyUnlockedDays
        case preferredNarrationVoice
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.theme = try c.decodeIfPresent(ReaderTheme.self, forKey: .theme) ?? .paper
        self.fontFamily = try c.decodeIfPresent(ReaderFontFamily.self, forKey: .fontFamily) ?? .georgia
        self.fontSizePoints = try c.decodeIfPresent(Double.self, forKey: .fontSizePoints) ?? 18.0
        self.globalFontScale = try c.decodeIfPresent(Double.self, forKey: .globalFontScale) ?? 1.0
        self.lineSpacingPoints = try c.decodeIfPresent(Double.self, forKey: .lineSpacingPoints) ?? 7.0
        self.paragraphSpacingPoints = try c.decodeIfPresent(Double.self, forKey: .paragraphSpacingPoints) ?? 14.0
        self.readingColumnWidth = try c.decodeIfPresent(ReadingColumnWidth.self, forKey: .readingColumnWidth) ?? .standard
        self.minimalistMode = try c.decodeIfPresent(Bool.self, forKey: .minimalistMode) ?? false
        self.showLineNumbersForVerse = try c.decodeIfPresent(Bool.self, forKey: .showLineNumbersForVerse) ?? true
        self.timezoneIdentifier = try c.decodeIfPresent(String.self, forKey: .timezoneIdentifier) ?? "Asia/Shanghai"
        self.morningDropHour = try c.decodeIfPresent(Int.self, forKey: .morningDropHour) ?? 6
        self.morningDropMinute = try c.decodeIfPresent(Int.self, forKey: .morningDropMinute) ?? 30
        self.nightlyCheckInHour = try c.decodeIfPresent(Int.self, forKey: .nightlyCheckInHour) ?? 22
        self.nightlyCheckInMinute = try c.decodeIfPresent(Int.self, forKey: .nightlyCheckInMinute) ?? 0
        self.eveningCraftHour = try c.decodeIfPresent(Int.self, forKey: .eveningCraftHour) ?? 22
        self.eveningCraftMinute = try c.decodeIfPresent(Int.self, forKey: .eveningCraftMinute) ?? 30
        self.notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        self.enableExamCountdownAlerts = try c.decodeIfPresent(Bool.self, forKey: .enableExamCountdownAlerts) ?? true
        self.enableMistakeReviewAlerts = try c.decodeIfPresent(Bool.self, forKey: .enableMistakeReviewAlerts) ?? true
        self.enableAfternoonSparkAlert = try c.decodeIfPresent(Bool.self, forKey: .enableAfternoonSparkAlert) ?? false
        self.hideFutureSpoilers = try c.decodeIfPresent(Bool.self, forKey: .hideFutureSpoilers) ?? true
        self.requireCompletionBeforeAdvancing = try c.decodeIfPresent(Bool.self, forKey: .requireCompletionBeforeAdvancing) ?? true
        self.manuallyUnlockedDays = try c.decodeIfPresent([Int].self, forKey: .manuallyUnlockedDays) ?? []
        self.preferredNarrationVoice = try c.decodeIfPresent(String.self, forKey: .preferredNarrationVoice) ?? "Charon"
    }
}
