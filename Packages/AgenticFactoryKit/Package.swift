// swift-tools-version: 6.4
import PackageDescription

// Общие строгие флаги Swift 6.4 для всех модулей AgenticFactoryKit (запрет транзитивных импортов, явные экзистенциалы и контроль безопасности памяти SE-0458).
let baseSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .strictMemorySafety(),
    .treatAllWarnings(as: .error, .when(configuration: .release))
]

// Фоновые и доменные таргеты работают вне главного потока (nonisolated по умолчанию).
let headlessSwiftSettings: [SwiftSetting] = baseSwiftSettings

// Сторы состояния, дизайн-система и UI-виджеты изолированы на @MainActor по умолчанию.
let uiSwiftSettings: [SwiftSetting] = baseSwiftSettings + [
    .defaultIsolation(MainActor.self)
]

let package = Package(
    name: "AgenticFactoryKit",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(
            name: "AgenticFactoryKit",
            targets: [
                "CommonFoundation",
                "Domain",
                "SystemHarness",
                "PlatformServices",
                "EngineSandbox",
                "EngineContext",
                "EngineRuntime",
                "PresentationState",
                "DesignSystem",
                "FeatureProjects",
                "FeatureOrchestration",
                "FeatureChat",
                "FeatureTerminal",
                "FeatureSourceControl",
                "FeatureDiagnostics",
                "FeatureSettings",
                "AppComposition"
            ]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", from: "1.2.0"),
        .package(url: "https://github.com/krzyzanowskim/STTextView", from: "2.0.0"),
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk", from: "0.12.1"),
        .package(url: "https://github.com/apple/containerization.git", from: "0.57.0")
    ],
    targets: [
        // MARK: - 1. Foundation & Domain (nonisolated)

        .target(
            name: "CommonFoundation",
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "Domain",
            dependencies: ["CommonFoundation"],
            swiftSettings: headlessSwiftSettings
        ),

        // MARK: - 2. Headless Engine (nonisolated)

        .target(
            name: "SystemHarness",
            dependencies: ["Domain"],
            resources: [
                .process("Resources/Dataset")
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "PlatformServices",
            dependencies: ["Domain"],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "EngineSandbox",
            dependencies: [
                "Domain",
                "CommonFoundation",
                .product(name: "Containerization", package: "containerization")
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "EngineContext",
            dependencies: ["Domain", "CommonFoundation"],
            resources: [
                .process("TechStack/Resources")
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "EngineRuntime",
            dependencies: [
                "Domain",
                "CommonFoundation",
                "SystemHarness",
                "PlatformServices",
                "EngineSandbox",
                "EngineContext",
                .product(name: "MCP", package: "swift-sdk")
            ],
            swiftSettings: headlessSwiftSettings
        ),

        // MARK: - 3. Presentation State & Design System (@MainActor)

        .target(
            name: "PresentationState",
            dependencies: ["Domain"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "DesignSystem",
            dependencies: ["Domain"],
            resources: [
                .process("Localization/Resources")
            ],
            swiftSettings: uiSwiftSettings
        ),

        // MARK: - 4. Semantic Feature Widgets (@MainActor)

        .target(
            name: "FeatureProjects",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureOrchestration",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureChat",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureTerminal",
            dependencies: [
                "Domain",
                "PresentationState",
                "DesignSystem",
                .product(name: "SwiftTerm", package: "SwiftTerm")
            ],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureSourceControl",
            dependencies: [
                "Domain",
                "PresentationState",
                "DesignSystem",
                .product(name: "STTextView", package: "STTextView")
            ],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureDiagnostics",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureSettings",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "AppComposition",
            dependencies: [
                "Domain",
                "CommonFoundation",
                "SystemHarness",
                "PlatformServices",
                "EngineSandbox",
                "EngineContext",
                "EngineRuntime",
                "PresentationState",
                "DesignSystem",
                "FeatureProjects",
                "FeatureOrchestration",
                "FeatureChat",
                "FeatureTerminal",
                "FeatureSourceControl",
                "FeatureDiagnostics",
                "FeatureSettings"
            ],
            swiftSettings: uiSwiftSettings
        ),

        // MARK: - 5. Isolated Module Tests (Swift Testing, zero TEST_HOST)

        .testTarget(
            name: "CommonFoundationTests",
            dependencies: ["CommonFoundation"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain", "SystemHarness"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "PlatformServicesTests",
            dependencies: ["PlatformServices", "Domain"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "EngineSandboxTests",
            dependencies: ["EngineSandbox"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "EngineContextTests",
            dependencies: ["EngineContext"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "EngineRuntimeTests",
            dependencies: [
                "EngineRuntime",
                "Domain",
                "EngineSandbox",
                "EngineContext",
                "SystemHarness",
                "CommonFoundation"
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "PresentationStateTests",
            dependencies: ["PresentationState", "Domain"],
            swiftSettings: uiSwiftSettings
        ),
        .testTarget(
            name: "DesignSystemTests",
            dependencies: ["DesignSystem", "Domain"],
            swiftSettings: uiSwiftSettings
        ),
        .testTarget(
            name: "AppCompositionTests",
            dependencies: [
                "AppComposition",
                "PresentationState",
                "DesignSystem",
                "Domain",
                "EngineRuntime",
                "EngineSandbox",
                "PlatformServices",
                "EngineContext",
                "SystemHarness"
            ],
            swiftSettings: uiSwiftSettings
        ),
        .testTarget(
            name: "FeaturesTests",
            dependencies: [
                "FeatureProjects",
                "FeatureOrchestration",
                "FeatureChat",
                "FeatureTerminal",
                "FeatureSourceControl",
                "FeatureDiagnostics",
                "FeatureSettings",
                "AppComposition",
                "Domain",
                "PresentationState",
                "DesignSystem"
            ],
            swiftSettings: uiSwiftSettings
        )
    ],
    swiftLanguageModes: [.v6]
)
