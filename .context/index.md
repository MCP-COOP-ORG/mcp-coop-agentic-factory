---
id: "graph:index"
entityType: "GraphIndex"
title: "MCP COOP — Architecture Context Index"
summary: "Native macOS 26.0+ Swift 6.4 agentic IDE and harness orchestrator built on a 17-target modular SPM package with strict memory safety."
layer: "CrossCutting"
status: "active"
updated_at: "2026-11-25"
tags: ["architecture-map", "hexagonal-kit"]
workspace:
  source_roots: ["App", "Packages/AgenticFactoryKit/Sources"]
  test_roots: ["Packages/AgenticFactoryKit/Tests", "UITests"]
  code_extensions: [".swift"]
  ignored_dirs: [".build", "DerivedData"]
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

Native macOS 26.0+ agentic development environment (`MCP COOP.app`, schemes `AgenticFactoryApp` / `AgenticFactoryApp-Verify` / `AgenticFactoryApp-Release`) engineered as a thin Xcode entry shell over a single multi-target Swift 6.4 package (`Packages/AgenticFactoryKit`: `17` source targets + `10` parallel `Swift Testing` targets, `.strictMemorySafety()` `SE-0458`).

## 1. Level-1 Architectural Systems (`5` Radial Branches)

| System Branch | Layer | Default Execution | Contained Build Targets & Scope |
| :--- | :--- | :--- | :--- |
| `sys-foundation` | `Domain` | `nonisolated` | `CommonFoundation`, `Domain` — pure `Sendable` entities, value objects, typed errors, and `*ActionPort` contracts (`0%` UI). |
| `sys-engine` | `Infrastructure` | `nonisolated` | `SystemHarness`, `PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime` — `AgentKernel`, `[THK]⇄[DEC]→[EXC]`, `MCP`, AST/Context, Seatbelt & Micro-VM (`0%` SwiftUI). |
| `sys-presentation` | `Presentation` | `@MainActor` | `PresentationState` (`AppWorkspaceContext` SSOT, `WorkbenchEventDispatcher`, `8` `@Observable` stores + `OrchestrationSubStates` + `ModalRouter`) and `DesignSystem` (`24`-slot `ThemePalette`, `.plain` primitives, `WorkbenchShell`, EN/RU `Bundle.module`). |
| `sys-features` | `Features` | `@MainActor` | `7` isolated widgets: `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings`. |
| `sys-app` | `Composition` | `@MainActor` + `@concurrent` | `App` (`AgenticFactoryApp` + `willTerminate` shutdown), `AppComposition` (DI graph, `@concurrent` `Live*Ports`, `RuntimeEventStreamBinder`, `WorkbenchRootView`), `UITests`, and cross-layer `UI <-> Engine` workflows. |

## 2. Non-Negotiable Repository Invariants

- **Strict Engine / UI Decoupling & UDF SSOT:** `Feature*`, `DesignSystem`, and `PresentationState` NEVER import `Engine*` or `PlatformServices`; cross-store navigation/actions route via `WorkbenchEventDispatcher` (`AppWorkspaceContext` SSOT) and cross-layer calls traverse `*ActionPort` struct witnesses bound exclusively in `AppComposition`.
- **Narrow Visibility & SDK Encapsulation:** `0` `public` declarations exist outside `AppComposition`; third-party SDKs are isolated via `internal import` (`MCP` in `EngineRuntime`, `Containerization` in `EngineSandbox`, `SwiftTerm` in `FeatureTerminal`, `STTextView` in `FeatureSourceControl`).
- **Non-Blocking Main Thread (`SE-0461`):** `0` synchronous Keychain/disk calls in `init()` (`Frame 0`); every disk I/O, Git, Keychain, or AST call invoked from `AppComposition` MUST run inside `@concurrent` background helpers (`LivePorts+*Execution`).
- **Zero-Hardcode & Cohesive Modularity:** `100%` of colors, metrics, typography, SF Symbols (`AppSymbols`), and EN/RU strings (`Localizable.xcstrings`) live in `DesignSystem`; every `.swift` file stays strictly `<= 500` lines (`function_body_length <= 55`).
- **Authoritative 6-Contour Quality Gate:** `make verify` (`kit_audit_engine` + `03-context-check --strict` + `SwiftFormat --lint` + `SwiftLint --strict` + `swift test` across `10` targets + `xcodebuild` `0` strict warnings + `Periphery --strict`) MUST pass with `0` issues and `0` warnings.

## 3. Compiler, Complexity & Zero-Bypass Standards

- **Swift 6.4 Strict Flags:** `.strictMemorySafety()` (`SE-0458`), `ExistentialAny`, `InternalImportsByDefault`, `NonisolatedNonsendingByDefault` (`SE-0461`); localize `unsafe` to minimal C/POSIX calls and wrap `~Copyable` `Mutex` in `Sendable` box classes across escaping/`async` boundaries.
- **Hard Ceilings & Anti-Cheat:** `<= 500` lines/file, `function_body_length <= 55`, `closure_body_length <= 45`, `cyclomatic_complexity <= 10`, `function_parameter_count <= 5` (use typed `*Request`/`*Context` structs), `0` `// periphery:ignore`, and `0` quality-rule `// swiftlint:disable` in `App/` and `Sources/` (enforced by `scripts/kit_audit_engine.py`).
- **Zero Staged Micro-VM Retention:** `EngineSandbox/MicroVM/**` (`apple/containerization` SPM + `KernelAssetManager` + `OCIImageManager` + `AppleContainerSandboxRuntime`) is fully live-wired in `AppComposition` with `com.apple.security.virtualization = true` (`0` `.periphery.yml` Micro-VM exemptions); legacy archives live outside the repo in `../agentic-factory-archive/`.

## 4. AI Navigation Map (Task -> Entry Node)

| Engineering Task | Start Here |
| :--- | :--- |
| Full system topology, DAG & entity map | `spec/mcp-coop-architecture-v2-master-sdd.md`, `.context/index.md` |
| UI screens, theming, EN/RU copy, AppKit panels | `sys-features`, `sys-presentation` (`DesignSystem`, `PresentationState`) |
| Cross-layer `UI <-> Engine` port wiring & bootstrap | `sys-foundation` (`mod-domain-contracts`), `sys-app` (`mod-app-composition`) |
| Agent loop `[THK]⇄[DEC]→[EXC]`, LLM, MCP, telemetry | `sys-engine` (`mod-engine-runtime-*`, `mod-engine-context`) |
| Sandbox, Seatbelt, Git/APFS shadow diffs, Micro-VM | `sys-engine` (`mod-engine-sandbox-*`), `spec/zero-trust-sandbox-v2-sdd.md` |
| Quality gates, build scripts, Swift 6.4 policy | `AGENTS.md`, `spec/swift64-six-contour-quality-gate-sdd.md`, `Makefile` |
