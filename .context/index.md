---
id: "graph:index"
entityType: "GraphIndex"
title: "MCP COOP — Architecture Context Index"
summary: "Native macOS 26.0+ Swift 6.4 agentic IDE and harness orchestrator built on a 17-target modular SPM package with strict memory safety."
layer: "CrossCutting"
status: "active"
updated_at: "2026-11-30"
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
  - type: "CONTAINS"
    target: "[[dec-2026-12-06-model-evals-and-learning-loop]]"
---

# MCP COOP (`AgenticFactoryKit`) — Architecture Context Root

Native macOS 26.0+ agentic development environment (`MCP COOP.app`) engineered as a thin Xcode entry shell over a single multi-target Swift 6.4 package (`Packages/AgenticFactoryKit`: `17` source targets + `10` hostless `Swift Testing` targets, `.strictMemorySafety()` `SE-0458`). For full 5-layer DAG rules, Swift 6.4 policy, Zero-Trust architecture, and the 6-contour quality gate, see `spec/ARCHITECTURE.md` and `AGENTS.md`.

## 1. Level-1 Architectural Systems (`5` Radial Branches)

| System Branch | Layer | Default Execution | Contained Build Targets & Scope |
| :--- | :--- | :--- | :--- |
| `sys-foundation` | `Domain` | `nonisolated` | `CommonFoundation`, `Domain` — pure `Sendable` entities, value objects, typed errors, concurrency primitives (`MutexBox`, `CoalescingGate`), and `12` core I/O contract files (`0%` UI). |
| `sys-engine` | `Infrastructure` | `nonisolated` | `SystemHarness`, `PlatformServices`, `EngineSandbox`, `EngineContext`, `EngineRuntime` — `AgentKernel`, `Thinking⇄Decision→Execution`, `MCP`, AST/Context, Seatbelt, `MicroVM`, Zero-Trust Egress/Browser (`0%` SwiftUI). |
| `sys-presentation` | `Presentation` | `@MainActor` | `PresentationState` (`AppWorkspaceContext` SSOT, `WorkbenchStateContainer`, `WorkbenchEventDispatcher`, `8` `@Observable` stores, `ModalRouter`, `Projections/`) and `DesignSystem` (`24`-slot `ThemePalette`, `DSButtonStyle`, `DSPopoverContainer`, `WorkbenchShell`, EN/RU `Bundle.module`). |
| `sys-features` | `Features` | `@MainActor` | `7` isolated widgets (`0` horizontal imports): `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings`. |
| `sys-app` | `Composition` | `@MainActor` + `@concurrent` | `App` (`AgenticFactoryApp`, graceful `⌘Q` teardown), `AppComposition` (sole `public` facade, DI graph, `@concurrent` `Live*Ports`, `RuntimeEventStreamBinder`, `WorkbenchRootView`), `UITests`, and cross-layer workflows. |

## 2. Core Architectural Guardrails

- **Strict UI / Engine Decoupling & UDF SSOT:** `Feature*`, `DesignSystem`, and `PresentationState` NEVER import `Engine*` or `PlatformServices`; cross-store intents route via `WorkbenchEventDispatcher` (`AppWorkspaceContext` SSOT) and cross-layer calls traverse `Sendable` `*ActionPort` struct witnesses bound in `AppComposition`.
- **Narrow Visibility & SDK Encapsulation:** `0` `public` symbols outside `AppComposition`; third-party SDKs stay isolated via `internal import` (`MCP` in `EngineRuntime`, `Containerization` in `EngineSandbox`, `SwiftTerm` in `FeatureTerminal`, `STTextView` in `FeatureSourceControl`, `Charts` in `FeatureOrchestration`, `WebKit` in `EngineSandbox/BrowserSandbox`).
- **Non-Blocking Main Thread (`SE-0461`):** `0` sync Keychain/disk calls on `Frame 0`; all disk, Git, Keychain, and AST/context I/O in `AppComposition` runs inside `@concurrent` helpers.
- **Verification & Governance:** All Swift 6.4 compiler rules, Zero-Bypass lint/Periphery rules, and 12-contour `.context/` validation are governed by `spec/ARCHITECTURE.md` and `AGENTS.md` (`make verify`).

## 3. AI Navigation Map (Task -> Entry Node)

| Engineering Task | Start Here |
| :--- | :--- |
| Full architecture handbook, DAG, Swift 6.4 & quality gates | `spec/ARCHITECTURE.md`, `AGENTS.md`, `Makefile` |
| UI screens, theming, EN/RU copy, `DesignSystem` primitives | `sys-features`, `sys-presentation` (`mod-design-system`, `mod-presentation-state`) |
| Cross-layer `UI <-> Engine` port wiring, bootstrap & teardown | `sys-foundation` (`mod-domain-contracts`), `sys-app` (`mod-app-composition`) |
| Agent loop `Thinking⇄Decision→Execution`, LLM, MCP, KV-cache, telemetry | `sys-engine` (`mod-engine-runtime`, `mod-engine-context`, `mod-system-harness`) |
| Model readiness probes, Golden Dataset & headless `make eval` | `sys-engine` (`mod-engine-runtime-evaluation`, `mod-eval-cli`, `con-model-readiness-probe`, `con-eval-golden-dataset-and-cli`), `sys-app` (`flow-model-readiness-probe`) |
| Sandbox, Seatbelt, `MicroVM`, Egress/Zero-Secret, Browser, Git/CoW | `sys-engine` (`mod-engine-sandbox`, `con-zero-trust-sandbox-and-egress-guard`, `con-hardened-browser-split-horizon`) |
| Architectural decisions & rationale | `dec-2026-11-17-modular-kit-architecture`, `dec-2026-11-17-runtime-sandbox-security`, `dec-2026-11-17-ui-state-design-system` |
