// swift-tools-version: 6.2
import PackageDescription

// Общие строгие флаги Swift 6 для всех модулей AgenticFactoryKit (запрет транзитивных импортов и явные экзистенциалы).
let baseSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault")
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
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk", from: "0.12.1")
    ],
    targets: [
        // MARK: - 1. Foundation & Domain (nonisolated)

        .target(
            name: "CommonFoundation",
            exclude: [
                "README.md",
                "Concurrency/README.md",
                "Crypto/README.md",
                "Formatting/README.md"
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "Domain",
            dependencies: ["CommonFoundation"],
            exclude: [
                "README.md",
                "Contracts/README.md",
                "Entities/README.md",
                "Errors/README.md",
                "ValueObjects/README.md"
            ],
            swiftSettings: headlessSwiftSettings
        ),

        // MARK: - 2. Headless Engine (nonisolated)

        .target(
            name: "SystemHarness",
            dependencies: ["Domain"],
            exclude: [
                "README.md",
                "Compiler/README.md",
                "Loader/README.md",
                "Resources/README.md",
                "Resources/Dataset/README.md"
            ],
            resources: [
                .process("Resources/Dataset")
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "PlatformServices",
            dependencies: ["Domain"],
            exclude: [
                "README.md",
                "Keychain/README.md",
                "Speech/README.md",
                "WorkspaceSystem/README.md"
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "EngineSandbox",
            dependencies: ["Domain", "CommonFoundation"],
            exclude: [
                "README.md",
                "Boundary/README.md",
                "BrowserSandbox/README.md",
                "MicroVM/README.md",
                "NetworkGuard/README.md",
                "Persistence/README.md",
                "Seatbelt/README.md",
                "ShellInspection/README.md"
            ],
            swiftSettings: headlessSwiftSettings
        ),
        .target(
            name: "EngineContext",
            dependencies: ["Domain", "CommonFoundation"],
            exclude: [
                "README.md",
                "GraphScanner/README.md",
                "ObsidianBridge/README.md",
                "SwiftAST/README.md",
                "TechStack/README.md",
                "TechStack/Resources/README.md"
            ],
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
            exclude: [
                "README.md",
                "Caching/README.md",
                "Execution/README.md",
                "Harness/README.md",
                "Kernel/README.md",
                "LLM/README.md",
                "MCP/README.md"
            ],
            swiftSettings: headlessSwiftSettings
        ),

        // MARK: - 3. Presentation State & Design System (@MainActor)

        .target(
            name: "PresentationState",
            dependencies: ["Domain"],
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "DesignSystem",
            dependencies: ["Domain"],
            exclude: [
                "README.md",
                "Accessibility/README.md",
                "AppKitBridges/README.md",
                "Gallery/README.md",
                "Localization/README.md",
                "Localization/Resources/README.md",
                "Patterns/README.md",
                "Primitives/README.md",
                "Shell/README.md",
                "Tokens/README.md"
            ],
            resources: [
                .process("Localization/Resources")
            ],
            swiftSettings: uiSwiftSettings
        ),

        // MARK: - 4. Semantic Feature Widgets (@MainActor)

        .target(
            name: "FeatureProjects",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureOrchestration",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureChat",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            exclude: ["README.md"],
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
            exclude: ["README.md"],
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
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureDiagnostics",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),
        .target(
            name: "FeatureSettings",
            dependencies: ["Domain", "PresentationState", "DesignSystem"],
            exclude: ["README.md"],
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
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),

        // MARK: - 5. Isolated Module Tests (Swift Testing, zero TEST_HOST)

        .testTarget(
            name: "CommonFoundationTests",
            dependencies: ["CommonFoundation"],
            exclude: ["README.md"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain", "SystemHarness"],
            exclude: ["README.md"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "PlatformServicesTests",
            dependencies: ["PlatformServices", "Domain"],
            exclude: ["README.md"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "EngineSandboxTests",
            dependencies: ["EngineSandbox"],
            exclude: ["README.md"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "EngineContextTests",
            dependencies: ["EngineContext"],
            exclude: ["README.md"],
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
            exclude: ["README.md"],
            swiftSettings: headlessSwiftSettings
        ),
        .testTarget(
            name: "PresentationStateTests",
            dependencies: ["PresentationState", "Domain"],
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        ),
        .testTarget(
            name: "DesignSystemTests",
            dependencies: ["DesignSystem", "Domain"],
            exclude: ["README.md"],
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
            exclude: ["README.md"],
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
            exclude: ["README.md"],
            swiftSettings: uiSwiftSettings
        )
    ],
    swiftLanguageModes: [.v6]
)
