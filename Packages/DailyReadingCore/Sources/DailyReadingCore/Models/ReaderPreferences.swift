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
    case charter = "Charter"
    case sfRounded = "SF Soft Rounded"
    case avenirNext = "Avenir Next"
    case optima = "Optima"
    case gillSans = "Gill Sans"
    case systemSans = "San Francisco"

    public var id: String { rawValue }

    public var postScriptFamilyName: String {
        switch self {
        case .systemSans: return "SF Pro Text"
        case .sfRounded: return "SF Pro Rounded"
        default: return rawValue
        }
    }

    public var isSans: Bool {
        switch self {
        case .avenirNext, .optima, .gillSans, .systemSans, .sfRounded: return true
        default: return false
        }
    }

    public var blurb: String {
        switch self {
        case .georgia: return "Classic screen serif"
        case .newYork: return "Editorial Apple serif"
        case .palatino: return "Renaissance calligraphic"
        case .baskerville: return "Eighteenth-century transitional"
        case .charter: return "Crisp book serif"
        case .sfRounded: return "Gentle rounded humanist"
        case .avenirNext: return "Warm humanist sans (Frutiger school)"
        case .optima: return "Soft flared humanist"
        case .gillSans: return "Friendly British humanist"
        case .systemSans: return "Clean modern sans"
        }
    }

    public var cssStack: String {
        switch self {
        case .georgia: return "Georgia, 'Times New Roman', serif"
        case .newYork: return "'New York', ui-serif, Georgia, serif"
        case .palatino: return "Palatino, 'Palatino Linotype', 'Book Antiqua', serif"
        case .baskerville: return "Baskerville, 'Baskerville Old Face', Georgia, serif"
        case .charter: return "Charter, 'Bitstream Charter', Georgia, serif"
        case .sfRounded: return "ui-rounded, 'SF Pro Rounded', 'Avenir Next', system-ui, sans-serif"
        case .avenirNext: return "'Avenir Next', Avenir, 'Segoe UI', Candara, sans-serif"
        case .optima: return "Optima, Candara, 'Segoe UI', sans-serif"
        case .gillSans: return "'Gill Sans', 'Gill Sans MT', Calibri, sans-serif"
        case .systemSans: return "-apple-system, 'SF Pro Text', system-ui, sans-serif"
        }
    }
}

public enum ReaderLayoutMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case webScroll = "Web Scroll"
    case bookPages = "Book Pages"
    public var id: String { rawValue }
}

public enum PageTurnStyle: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case slide = "Slide"
    case curl = "Page Curl"
    case fade = "Fade"
    case instant = "Instant"
    public var id: String { rawValue }
}

public enum PageDensity: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case airy = "Airy"
    case balanced = "Balanced"
    case compact = "Compact"
    public var id: String { rawValue }

    /// Horizontal and vertical page margin as a fraction of the page size.
    public var marginFraction: Double {
        switch self {
        case .airy: return 0.11
        case .balanced: return 0.08
        case .compact: return 0.05
        }
    }

    public var lineHeightMultiplier: Double {
        switch self {
        case .airy: return 1.62
        case .balanced: return 1.48
        case .compact: return 1.34
        }
    }
}

public enum BookSpreadPreference: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case auto = "Auto"
    case single = "Single Page"
    case twoPage = "Two Pages"
    public var id: String { rawValue }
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

public struct CatchUpAnchorEvent: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let usedOnDateBJT: String
    public let anchoredDayNumber: Int
    public let clearedDebtDays: Int
    public let createdAtISO: String

    public init(
        id: String = UUID().uuidString,
        usedOnDateBJT: String,
        anchoredDayNumber: Int,
        clearedDebtDays: Int,
        createdAtISO: String
    ) {
        self.id = id
        self.usedOnDateBJT = usedOnDateBJT
        self.anchoredDayNumber = anchoredDayNumber
        self.clearedDebtDays = clearedDebtDays
        self.createdAtISO = createdAtISO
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
    public var scheduleOffsetDays: Int
    public var anchoredDayNumber: Int?
    public var catchUpHistory: [CatchUpAnchorEvent]
    public var preferredNarrationVoice: String
    public var layoutMode: ReaderLayoutMode
    public var pageTurnStyle: PageTurnStyle
    public var pageTurnSpeed: Double
    public var pageDensity: PageDensity
    public var bookSpread: BookSpreadPreference

    public var clampedPageTurnSpeed: Double {
        min(2.0, max(0.5, pageTurnSpeed))
    }

    public var curlFlippingTimeMs: Int {
        Int((650.0 / clampedPageTurnSpeed).rounded())
    }

    public var slideFadeDurationSeconds: Double {
        max(0.10, min(0.70, 0.28 / clampedPageTurnSpeed))
    }

    public var pageTurnSpeedLabel: String {
        switch clampedPageTurnSpeed {
        case ..<0.8: return "Slow"
        case ..<1.25: return "Natural"
        case ..<1.65: return "Brisk"
        default: return "Snappy"
        }
    }

    public var friendlyTimezoneLabel: String {
        switch timezoneIdentifier {
        case "Asia/Shanghai": return "Beijing Time"
        case "Asia/Hong_Kong": return "Hong Kong"
        case "Europe/London": return "London"
        case "America/New_York": return "New York"
        default:
            let city = timezoneIdentifier.split(separator: "/").last.map(String.init) ?? timezoneIdentifier
            return city.replacingOccurrences(of: "_", with: " ")
        }
    }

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
        scheduleOffsetDays: Int = 0,
        anchoredDayNumber: Int? = nil,
        catchUpHistory: [CatchUpAnchorEvent] = [],
        preferredNarrationVoice: String = "Charon",
        layoutMode: ReaderLayoutMode = .webScroll,
        pageTurnStyle: PageTurnStyle = .curl,
        pageTurnSpeed: Double = 1.0,
        pageDensity: PageDensity = .balanced,
        bookSpread: BookSpreadPreference = .auto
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
        self.scheduleOffsetDays = scheduleOffsetDays
        self.anchoredDayNumber = anchoredDayNumber
        self.catchUpHistory = catchUpHistory
        self.preferredNarrationVoice = preferredNarrationVoice
        self.layoutMode = layoutMode
        self.pageTurnStyle = pageTurnStyle
        self.pageTurnSpeed = min(2.0, max(0.5, pageTurnSpeed))
        self.pageDensity = pageDensity
        self.bookSpread = bookSpread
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
        case scheduleOffsetDays
        case anchoredDayNumber
        case catchUpHistory
        case preferredNarrationVoice
        case layoutMode
        case pageTurnStyle
        case pageTurnSpeed
        case pageDensity
        case bookSpread
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.theme = try c.decodeIfPresent(ReaderTheme.self, forKey: .theme) ?? .paper
        self.fontFamily = (try c.decodeIfPresent(String.self, forKey: .fontFamily)).flatMap(ReaderFontFamily.init(rawValue:)) ?? .georgia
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
        self.scheduleOffsetDays = try c.decodeIfPresent(Int.self, forKey: .scheduleOffsetDays) ?? 0
        self.anchoredDayNumber = try c.decodeIfPresent(Int.self, forKey: .anchoredDayNumber)
        self.catchUpHistory = try c.decodeIfPresent([CatchUpAnchorEvent].self, forKey: .catchUpHistory) ?? []
        self.preferredNarrationVoice = try c.decodeIfPresent(String.self, forKey: .preferredNarrationVoice) ?? "Charon"
        self.layoutMode = (try c.decodeIfPresent(String.self, forKey: .layoutMode)).flatMap(ReaderLayoutMode.init(rawValue:)) ?? .webScroll
        self.pageTurnStyle = (try c.decodeIfPresent(String.self, forKey: .pageTurnStyle)).flatMap(PageTurnStyle.init(rawValue:)) ?? .curl
        let decodedSpeed = try c.decodeIfPresent(Double.self, forKey: .pageTurnSpeed) ?? 1.0
        self.pageTurnSpeed = min(2.0, max(0.5, decodedSpeed))
        self.pageDensity = (try c.decodeIfPresent(String.self, forKey: .pageDensity)).flatMap(PageDensity.init(rawValue:)) ?? .balanced
        self.bookSpread = (try c.decodeIfPresent(String.self, forKey: .bookSpread)).flatMap(BookSpreadPreference.init(rawValue:)) ?? .auto
    }
}
