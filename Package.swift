// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Arc7z",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Arc7zCore", path: "Sources", exclude: [
            "Arc7zApp.swift", "ArchivePreviewView.swift", "ArchiveSettingsView.swift",
            "BrowserView.swift", "Dialogs.swift", "FinderServices.swift"
        ]),
        .testTarget(name: "Arc7zTests", dependencies: ["Arc7zCore"], path: "Tests")
    ]
)
