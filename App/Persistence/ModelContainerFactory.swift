import Foundation
import SwiftData

public enum SyncBackendMode: String, Sendable {
    case cloudKitPrivateDB = "iCloud Private Database (Active)"
    case localSwiftData = "Local SwiftData (Ready for Apple Developer Team iCloud Sync)"
    case inMemoryTesting = "In-Memory Test Container"
}

public struct ContainerCreationOutcome {
    public let container: ModelContainer
    public let syncMode: SyncBackendMode
}

public enum ModelContainerFactory {
    public static let cloudKitContainerIdentifier = "iCloud.com.dailyreading.app"

    public static var fullSchema: Schema {
        Schema([
            ReadingEntry.self,
            VocabWord.self,
            CraftNote.self,
            WeeklyCraftQuiz.self,
            MonthlyExam.self
        ])
    }

    /// Creates a CloudKit-backed `ModelContainer` when signed with iCloud capabilities,
    /// and automatically falls back to local persistent `ModelConfiguration` when running locally
    /// without a paid Apple Developer Team CloudKit entitlement yet—guaranteeing zero launch crashes.
    public static func makeProductionContainer(
        preferCloudKit: Bool = false,
        inMemory: Bool = false
    ) throws -> ContainerCreationOutcome {
        if inMemory {
            let memConfig = ModelConfiguration(schema: fullSchema, isStoredInMemoryOnly: true)
            let container = try ModelContainer(for: fullSchema, configurations: [memConfig])
            return ContainerCreationOutcome(container: container, syncMode: .inMemoryTesting)
        }

        let cloudKitOptIn = preferCloudKit || UserDefaults.standard.bool(forKey: "DailyReading.enableCloudKitSync")
        if cloudKitOptIn {
            do {
                let ckConfig = ModelConfiguration(
                    schema: fullSchema,
                    isStoredInMemoryOnly: false,
                    cloudKitDatabase: .private(cloudKitContainerIdentifier)
                )
                let container = try ModelContainer(for: fullSchema, configurations: [ckConfig])
                return ContainerCreationOutcome(container: container, syncMode: .cloudKitPrivateDB)
            } catch {
                // Graceful fallback to local SwiftData store when iCloud entitlement is not yet enabled
            }
        }

        let localConfig = ModelConfiguration(
            schema: fullSchema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: fullSchema, configurations: [localConfig])
        return ContainerCreationOutcome(container: container, syncMode: .localSwiftData)
    }
}
