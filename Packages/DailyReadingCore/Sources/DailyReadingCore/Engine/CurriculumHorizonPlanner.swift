import Foundation

public struct HorizonUnitBlueprint: Hashable, Sendable, Identifiable {
    public var id: Int { unitNumber }
    public let unitNumber: Int
    public let title: String
    public let dayRange: ClosedRange<Int>
    public let gradeLevelTier: String
    public let suggestedAuthors: [String]
}

public struct HorizonStatusSnapshot: Hashable, Sendable {
    public let loadedDaysCount: Int
    public let completedDaysCount: Int
    public let highestLoadedDay: Int
    public let highestLoadedUnit: Int
    public let remainingUnreadDays: Int
    public let readingsPerYear: Int
    public let unitsPerYear: Int
    public let currentYearNumber: Int
    public let completedInCurrentYear: Int
    public let threeYearTargetDays: Int
    public let nextUnitBlueprint: HorizonUnitBlueprint
    public let upcomingBlueprints: [HorizonUnitBlueprint]

    public init(
        loadedDaysCount: Int,
        completedDaysCount: Int,
        highestLoadedDay: Int,
        highestLoadedUnit: Int,
        remainingUnreadDays: Int,
        readingsPerYear: Int = CurriculumHorizonPlanner.readingsPerYear,
        unitsPerYear: Int = CurriculumHorizonPlanner.unitsPerYear,
        currentYearNumber: Int? = nil,
        completedInCurrentYear: Int? = nil,
        threeYearTargetDays: Int = CurriculumHorizonPlanner.threeYearTargetDays,
        nextUnitBlueprint: HorizonUnitBlueprint,
        upcomingBlueprints: [HorizonUnitBlueprint]
    ) {
        self.loadedDaysCount = loadedDaysCount
        self.completedDaysCount = completedDaysCount
        self.highestLoadedDay = highestLoadedDay
        self.highestLoadedUnit = highestLoadedUnit
        self.remainingUnreadDays = remainingUnreadDays
        self.readingsPerYear = readingsPerYear
        self.unitsPerYear = unitsPerYear
        self.currentYearNumber = currentYearNumber ?? ((completedDaysCount / max(1, readingsPerYear)) + 1)
        self.completedInCurrentYear = completedInCurrentYear ?? (completedDaysCount % max(1, readingsPerYear))
        self.threeYearTargetDays = threeYearTargetDays
        self.nextUnitBlueprint = nextUnitBlueprint
        self.upcomingBlueprints = upcomingBlueprints
    }
}

public enum CurriculumHorizonPlanner {
    public static let readingsPerYear = 224 // 32 Units x 7 days (~4.3/week, ~141 built-in buffer days/year)
    public static let unitsPerYear = 32
    public static let threeYearTargetDays = 672 // 96 Units = 24 Monthly Cycles = 8 Quarterly Retrospectives

    /// Canonical spiral blueprint extending from Section 4.2 & 4.3 across Units 1–12 (First 84-Day Term & beyond).
    public static let canonicalBlueprints: [HorizonUnitBlueprint] = [
        HorizonUnitBlueprint(
            unitNumber: 1,
            title: "Unit 1: Wrath, Pride & Power",
            dayRange: 1...7,
            gradeLevelTier: "Grade 10 · Seminar Foundation",
            suggestedAuthors: ["Homer", "Niccolò Machiavelli", "William Shakespeare", "Friedrich Nietzsche", "Euripides", "William Blake", "Percy Bysshe Shelley"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 2,
            title: "Unit 2: Selfhood, Perception & Memory",
            dayRange: 8...14,
            gradeLevelTier: "Grade 10 · Seminar Foundation",
            suggestedAuthors: ["Sappho", "St. Augustine", "Michel de Montaigne", "Emily Dickinson", "Matsuo Bashō", "Marcel Proust", "Virginia Woolf"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 3,
            title: "Unit 3: Justice, Law & Conscience",
            dayRange: 15...21,
            gradeLevelTier: "Grade 10 · Seminar Foundation",
            suggestedAuthors: ["Sophocles", "Plato", "Henry David Thoreau", "Herman Melville", "Frederick Douglass", "John Stuart Mill", "W. B. Yeats"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 4,
            title: "Unit 4: Time, Mortality & Meaning",
            dayRange: 22...28,
            gradeLevelTier: "Grade 10 · Month 1 Capstone",
            suggestedAuthors: ["Lucretius", "John Donne", "John Keats", "Leo Tolstoy", "T. S. Eliot", "Marcus Aurelius", "Emily Brontë"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 5,
            title: "Unit 5: Language, Illusion & Reality",
            dayRange: 29...35,
            gradeLevelTier: "Grade 10 → 11 Bridge",
            suggestedAuthors: ["Zhuangzi", "Miguel de Cervantes", "René Descartes", "Jorge Luis Borges", "Ludwig Wittgenstein", "Roland Barthes", "Italo Calvino"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 6,
            title: "Unit 6: Desire, Alienation & the Modern City",
            dayRange: 36...42,
            gradeLevelTier: "Grade 10 → 11 Bridge",
            suggestedAuthors: ["Ovid", "Li Bai", "Charles Baudelaire", "Fyodor Dostoevsky", "Anton Chekhov", "Rainer Maria Rilke", "James Baldwin"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 7,
            title: "Unit 7: Fate, Freedom & Moral Responsibility",
            dayRange: 43...49,
            gradeLevelTier: "Grade 11 · Comparative Hermeneutics",
            suggestedAuthors: ["Aeschylus", "Bhagavad Gita", "Immanuel Kant", "Mary Shelley", "Søren Kierkegaard", "Albert Camus", "Kazuo Ishiguro"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 8,
            title: "Unit 8: Empire, Voice & Postcolonial Memory",
            dayRange: 50...56,
            gradeLevelTier: "Grade 11 · Comparative Hermeneutics",
            suggestedAuthors: ["Herodotus", "Michel de Montaigne", "Jonathan Swift", "Joseph Conrad", "Chinua Achebe", "Derek Walcott", "Seamus Heaney"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 9,
            title: "Unit 9: Nature, Wonder & the Sublime",
            dayRange: 57...63,
            gradeLevelTier: "Grade 11 · Month 2–3 Transition",
            suggestedAuthors: ["Dao De Jing", "William Wordsworth", "Samuel Taylor Coleridge", "Walt Whitman", "Gerard Manley Hopkins", "Wallace Stevens", "Elizabeth Bishop"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 10,
            title: "Unit 10: Gender, Silence & Agency",
            dayRange: 64...70,
            gradeLevelTier: "Grade 11 · Seminar Depth",
            suggestedAuthors: ["Murasaki Shikibu", "Jane Austen", "Charlotte Brontë", "Henrik Ibsen", "Simone de Beauvoir", "Sylvia Plath", "Toni Morrison"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 11,
            title: "Unit 11: Skepticism, Faith & Doubt",
            dayRange: 71...77,
            gradeLevelTier: "Grade 12 · University Readiness",
            suggestedAuthors: ["Book of Job", "Blaise Pascal", "David Hume", "George Herbert", "Fyodor Dostoevsky", "Flannery O'Connor", "Wisława Szymborska"]
        ),
        HorizonUnitBlueprint(
            unitNumber: 12,
            title: "Unit 12: Art, Witness & Historical Ruin",
            dayRange: 78...84,
            gradeLevelTier: "Grade 12 · Term 1 Retrospective Capstone",
            suggestedAuthors: ["Thucydides", "Dante Alighieri", "John Milton", "Walter Benjamin", "Paul Celan", "Hannah Arendt", "Anne Carson"]
        )
    ]

    public static func blueprint(forUnit unitNumber: Int) -> HorizonUnitBlueprint {
        if let match = canonicalBlueprints.first(where: { $0.unitNumber == unitNumber }) {
            return match
        }
        let startDay = (unitNumber - 1) * 7 + 1
        let endDay = startDay + 6
        let yearNumber = ((unitNumber - 1) / unitsPerYear) + 1
        let tier: String
        switch yearNumber {
        case 1:
            tier = "Year 1 · Seminar Foundation (Days 1–224)"
        case 2:
            tier = "Year 2 · Comparative Hermeneutics (Days 225–448)"
        case 3:
            tier = "Year 3 · Oxford/Ivy Seminar Depth (Days 449–672)"
        default:
            tier = "Year \(yearNumber) · Beyond-Canon Spiral"
        }
        return HorizonUnitBlueprint(
            unitNumber: unitNumber,
            title: "Unit \(unitNumber): Comparative Literature & Philosophy Spiral",
            dayRange: startDay...endDay,
            gradeLevelTier: tier,
            suggestedAuthors: ["Plato", "Dante Alighieri", "Spinoza", "Jane Austen", "Kafka", "Toni Morrison", "Anne Carson"]
        )
    }

    public static func inspectHorizon(readings: [ReadingEntryDTO]) -> HorizonStatusSnapshot {
        let readings = readings.scheduled
        let highestDay = readings.map(\.dayNumber).max() ?? 0
        let highestUnit = max(1, (highestDay - 1) / 7 + 1)
        let nextUnitNumber = (highestDay / 7) + 1
        let nextBlueprint = blueprint(forUnit: nextUnitNumber)
        let upcoming = (nextUnitNumber...(nextUnitNumber + 3)).map { blueprint(forUnit: $0) }
        let completed = readings.filter(\.completed).count
        let remaining = readings.filter { !$0.completed }.count

        return HorizonStatusSnapshot(
            loadedDaysCount: readings.count,
            completedDaysCount: completed,
            highestLoadedDay: highestDay,
            highestLoadedUnit: highestUnit,
            remainingUnreadDays: remaining,
            readingsPerYear: readingsPerYear,
            unitsPerYear: unitsPerYear,
            currentYearNumber: (completed / readingsPerYear) + 1,
            completedInCurrentYear: completed % readingsPerYear,
            threeYearTargetDays: threeYearTargetDays,
            nextUnitBlueprint: nextBlueprint,
            upcomingBlueprints: upcoming
        )
    }
}
