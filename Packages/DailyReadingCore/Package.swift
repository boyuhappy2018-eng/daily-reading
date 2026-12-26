// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DailyReadingCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "DailyReadingCore",
            targets: ["DailyReadingCore"]
        )
    ],
    targets: [
        .target(
            name: "DailyReadingCore",
            resources: [
                .process("Resources/SeedPayload_Days1_2.json"),
                .process("Resources/Curriculum_Unit1_Full.json"),
                .process("Resources/Curriculum_Month1_Units2_to_4.json"),
                .copy("Resources/page-flip.browser.js")
            ]
        ),
        .testTarget(
            name: "DailyReadingCoreTests",
            dependencies: ["DailyReadingCore"]
        )
    ]
)
