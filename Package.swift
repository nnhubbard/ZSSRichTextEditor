// swift-tools-version: 6.2
import PackageDescription

let swiftSettings: [SwiftSetting] = [
    // This is a UI library: everything touches WebKit or SwiftUI, so isolate to the main actor by default.
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "ZSSRichTextEditor",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "ZSSRichTextEditor", targets: ["ZSSRichTextEditor"]),
    ],
    targets: [
        .target(
            name: "ZSSRichTextEditor",
            resources: [.process("Resources")],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "ZSSRichTextEditorTests",
            dependencies: ["ZSSRichTextEditor"],
            swiftSettings: swiftSettings
        ),
    ]
)
