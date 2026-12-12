// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Arc7z",
    defaultLocalization: "ru",
    platforms: [.macOS("14.4")],
    products: [
        .executable(name: "Arc7z", targets: ["Arc7zApp"]),
        .library(name: "Arc7zPreviews", targets: ["Arc7zPresentation"]),
        .library(name: "Arc7zPluginAPI", targets: ["Arc7zPluginAPI"])
    ],
    targets: [
        .target(name: "Arc7zDomain", path: "Sources/Domain"),
        .target(name: "Arc7zPluginAPI", path: "Sources/PluginAPI"),
        .target(name: "Arc7zApplication", dependencies: ["Arc7zDomain", "Arc7zPluginAPI"], path: "Sources/Application"),
        .target(name: "Arc7zLocalization", dependencies: ["Arc7zDomain"], path: "Sources/Localization",
                resources: [.process("Resources")]),
        .target(name: "Arc7zInfrastructure",
                dependencies: ["Arc7zDomain", "Arc7zApplication", "Arc7zLocalization", "Arc7zPluginAPI"],
                path: "Sources/Infrastructure"),
        .target(name: "Arc7zPresentation",
                dependencies: ["Arc7zDomain", "Arc7zApplication", "Arc7zLocalization", "Arc7zPluginAPI"],
                path: "Sources/Presentation"),
        .executableTarget(name: "Arc7zApp",
                          dependencies: ["Arc7zApplication", "Arc7zInfrastructure", "Arc7zPresentation", "Arc7zLocalization"],
                          path: "Sources/App"),
        .testTarget(name: "Arc7zTests",
                    dependencies: ["Arc7zDomain", "Arc7zApplication", "Arc7zLocalization",
                                   "Arc7zInfrastructure", "Arc7zPresentation", "Arc7zPluginAPI"],
                    path: "Tests")
    ]
)
