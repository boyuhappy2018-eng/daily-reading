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

public struct ReaderPreferences: Codable, Hashable, Sendable {
    public var theme: ReaderTheme
    public var fontFamily: ReaderFontFamily
    public var fontSizePoints: Double
    public var lineSpacingPoints: Double
    public var showLineNumbersForVerse: Bool
    public var timezoneIdentifier: String
    public var morningDropHour: Int
    public var morningDropMinute: Int
    public var nightlyCheckInHour: Int
    public var nightlyCheckInMinute: Int
    public var eveningCraftHour: Int
    public var eveningCraftMinute: Int
    public var notificationsEnabled: Bool

    public init(
        theme: ReaderTheme = .paper,
        fontFamily: ReaderFontFamily = .georgia,
        fontSizePoints: Double = 18.0,
        lineSpacingPoints: Double = 7.0,
        showLineNumbersForVerse: Bool = true,
        timezoneIdentifier: String = "Asia/Shanghai",
        morningDropHour: Int = 6,
        morningDropMinute: Int = 30,
        nightlyCheckInHour: Int = 22,
        nightlyCheckInMinute: Int = 0,
        eveningCraftHour: Int = 22,
        eveningCraftMinute: Int = 30,
        notificationsEnabled: Bool = true
    ) {
        self.theme = theme
        self.fontFamily = fontFamily
        self.fontSizePoints = fontSizePoints
        self.lineSpacingPoints = lineSpacingPoints
        self.showLineNumbersForVerse = showLineNumbersForVerse
        self.timezoneIdentifier = timezoneIdentifier
        self.morningDropHour = morningDropHour
        self.morningDropMinute = morningDropMinute
        self.nightlyCheckInHour = nightlyCheckInHour
        self.nightlyCheckInMinute = nightlyCheckInMinute
        self.eveningCraftHour = eveningCraftHour
        self.eveningCraftMinute = eveningCraftMinute
        self.notificationsEnabled = notificationsEnabled
    }
}
