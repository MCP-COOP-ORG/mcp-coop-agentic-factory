---
id: "graph:index"
entityType: "GraphIndex"
title: "MCP COOP — Architecture Context Index"
summary: "Native macOS 26+ Swift 6.2 agentic IDE and harness orchestrator built on a 17-target modular SPM package."
layer: "CrossCutting"
status: "active"
updated_at: "2026-11-17"
tags: ["architecture-map", "hexagonal-kit"]
workspace:
  source_roots: ["App", "Packages/AgenticFactoryKit/Sources"]
  test_roots: ["Packages/AgenticFactoryKit/Tests", "UITests"]
  code_extensions: [".swift"]
  ignored_dirs: [".build", "DerivedData", "agentic-factory", "agentic-factoryTests", "agentic-factoryUITests"]
  forbidden_tags: ["swift", "swift6", "swiftui", "macos", "apple", "spm", "xcode"]
relations:
  - type: "CONTAINS"
    target: "[[sys-foundation]]"
  - type: "CONTAINS"
    target: "[[sys-engine]]"
  - type: "CONTAINS"
    target: "[[sys-presentation]]"
  - type: "CONTAINS"
    target: "[[sys-features]]"
  - type: "CONTAINS"
    target: "[[sys-app]]"
  - type: "CONTAINS"
    target: "[[dec-2026-11-17-modular-kit-architecture]]"
---

# MCP COOP (`AgenticFactoryKit`) — Architecture Context Root

Native macOS 26+ agentic development environment (`MCP COOP.app`, scheme `AgenticFactoryApp`) engineered as a thin Xcode entry shell over a single multi-target Swift 6.2 package (`Packages/AgenticFactoryKit`: `17` source targets + `10` instant `Swift Testing` targets).

## 1. Level-1 Architectural Systems (`5` Radial Branches)

| System Branch | Layer | Default Execution | Contained Build Targets & Scope |
| :--- | :--- | :--- | :--- |
| `sys-foundation` | `Domain` | `nonisolated` | `CommonFoundation`, `Domain` — pure `Sendable` entities, value objects, typed errors, and `*ActionPort` contracts (`0%` UI). |
| `sys-engine` | `Infrastructure` | `nonisolated` | `SystemHarness`, `PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime` — `AgentKernel`, `[THK]⇄[DEC]→[EXC]`, `MCP`, AST/Context, Seatbelt & Micro-VM (`0%` SwiftUI). |
| `sys-presentation` | `Presentation` | `@MainActor` | `PresentationState` (`8` `@Observable` stores + `ModalRouter`) and `DesignSystem` (`23`-slot `ThemePalette`, `.plain` primitives, `WorkbenchShell`, EN/RU `Bundle.module`). |
| `sys-features` | `Features` | `@MainActor` | `7` isolated widgets: `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings`. |
| `sys-app` | `Composition` | `@MainActor` + `@concurrent` | `App` (`AgenticFactoryApp`), `AppComposition` (DI graph, `Live*Ports`, `RuntimeEventStreamBinder`, `WorkbenchRootView`), `UITests`, and cross-layer `UI <-> Engine` workflows. |

## 2. Non-Negotiable Repository Invariants

- **Strict Engine / UI Decoupling:** `Feature*`, `DesignSystem`, and `PresentationState` NEVER import `Engine*` or `PlatformServices`; cross-layer calls traverse `*ActionPort` struct witnesses bound exclusively in `AppComposition`.
- **Narrow Visibility & SDK Encapsulation:** `0` `public` declarations exist outside `AppComposition`; third-party SDKs are isolated via `internal import` (`MCP` in `EngineRuntime`, `SwiftTerm` in `FeatureTerminal`, `STTextView` in `FeatureSourceControl`).
- **Non-Blocking Main Thread (`SE-0461`):** Every disk I/O, Git, Keychain, or AST call invoked from `AppComposition` MUST run inside `@concurrent` background helpers (`LivePorts+BackgroundExecution`).
- **Zero-Hardcode & Cohesive Modularity:** `100%` of colors, metrics, typography, SF Symbols (`AppSymbols`), and EN/RU strings (`Localizable.xcstrings`) live in `DesignSystem`; every `.swift` file stays strictly `< 500` lines.
- **Authoritative Quality Gate:** `make verify` (`make audit` + `swift test` + `xcodebuild`) MUST pass with `0` issues and `0` warnings.
