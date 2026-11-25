---
id: "dec:2026-11-17.modular-kit-architecture"
entityType: "DecisionLog"
title: "Modular Kit, Compiler & Bootstrap Decisions"
summary: "Cross-cutting architectural decisions governing the 17-target hexagonal package, strict compiler isolation, Context Graph v3.0, two-phase bootstrap, and dev/test ergonomics."
layer: "CrossCutting"
status: "active"
superseded_by: null
updated_at: "2026-11-25"
tags: ["hexagonal-ports", "compiler-isolation", "cold-bootstrap", "context-graph-v3"]
decisions:
  - id: "DEC-2026-11-17-01"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-02"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-03"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-04"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-17-05"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-21-06"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-25-07"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-11-25-08"
    status: "active"
    superseded_by: null
relations: []
---

# Modular Kit, Compiler & Bootstrap Decisions

Cross-cutting foundation decisions across `MCP COOP` (`AgenticFactoryKit`).

## `DEC-2026-11-17-01`: Single Multi-Target Hexagonal Package, Hostless Tests & Struct-Witness Ports
- **Why:** Monolithic app targets couple UI views directly to background runtime actors, leak third-party SDKs (`MCP`, `SwiftTerm`, `STTextView`) globally, and force slow `TEST_HOST` application launches for unit tests.
- **Decision:** House all production logic inside one local package (`17` `package`-scoped source targets + `10` hostless `Swift Testing` targets, `0` `public` symbols outside `mod-app-composition`), decoupling `Feature*` and `PresentationState` from `Engine*` via `Sendable` `*ActionPort` struct witnesses.

## `DEC-2026-11-17-02`: Split Default Actor Isolation & Strict Access Control (`SE-0409` / `SE-0461` / `SE-0466`)
- **Why:** App-wide main-actor defaults cause `MainActor` creep across background parsers and codecs, while transitive imports leak internal module boundaries.
- **Decision:** Compile Foundation/Engine targets as `nonisolated` by default and UI/State targets with `.defaultIsolation(MainActor.self)` (marking `Shape.path(in:)` and pure token enums `nonisolated`), enforce `ExistentialAny` and `InternalImportsByDefault` (`package import` only when re-exported in `package` signatures), and require explicit `package init` on cross-target structs.

## `DEC-2026-11-17-03`: Spanning-Tree Context Graph v3.0 & 3-Stage Progressive Retrieval
- **Why:** Flat context graphs with prose wikilinks turn visual topology into a hairball and waste prompt tokens by dumping leaf modules at Turn 0.
- **Decision:** Enforce `SCHEMA.md v3.0` (`CONTAINS` `in-degree == 1` spanning tree, `"[[stem]]"` on all YAML `relations[].target` for full Obsidian graph rendering, zero prose wikilinks, Turn-0 `<context_graph_index>` restricted to `treeDepth <= 2` hubs, and `query_context` Parent-Hub Traversal Guard).

## `DEC-2026-11-17-04`: Two-Phase `0 ms` Non-Blocking Cold Bootstrap & `@concurrent` Port Execution
- **Why:** Synchronous disk, Git, Keychain, or AST scanning during app startup freezes `@MainActor` before the first window frame appears.
- **Decision:** Render `Frame 0` of `WorkbenchShell` immediately using cached theme/locale preferences from `UserDefaults`, load lightweight project/settings catalogs in parallel `@concurrent` tasks, and stream heavy AST/`.context/`/Git/`JSONL` hydration asynchronously via `LivePorts+BackgroundExecution`.

## `DEC-2026-11-17-05`: Development Rebuild Keychain Bypass & Headless PTY Test Guard
- **Why:** Ad-hoc unsigned debug rebuilds repeatedly trigger system Keychain password modals, while spawning live login PTY shells inside unit/preview runners hangs CI processes.
- **Decision:** Support `MCP_COOP_DISABLE_KEYCHAIN=1` (`InMemoryKeychainStore` fallback in debug schemes) and guard `TerminalSessionPool` so live login shells never spawn under `.xctest` or preview hosts.

## `DEC-2026-11-21-06`: Swift 6.4 Strict Memory Safety (`SE-0458`), Zero-Bypass Quality Gate & Legacy Cutover
- **Why:** Unchecked pointer calls, linter suppressions (`periphery:ignore`, `function_parameter_count` disables), and in-repo legacy archives silently erode architectural discipline and create false-green quality gates.
- **Decision:** Upgrade all 17 source + 10 test targets to Swift 6.4 (`macOS 26.0+`) with `.strictMemorySafety()` (`SE-0458`) and `0` warnings; move legacy directories out of the repo to `../agentic-factory-archive/`; index all 10 SPM test targets in Periphery; and hard-block `periphery:ignore` and quality-rule `swiftlint:disable` in `scripts/kit_audit_engine.py` (`make verify` = 6 contours, `0` issues).

## `DEC-2026-11-25-07`: Unified `RuntimeDomainEvent` Stream, UDF `WorkbenchEventDispatcher` & SOLID Boundary Cleanup
- **Why:** Fragmented engine event channels (3 `AgentEventBus` streams, separate `SecurityAuditLedgerStore` stream, and callback-drilling `AgentKernelTurnCallbacks`), scattered cross-store mutations in `AppComposition`/Views, bloated `*ActionPort`/`RuntimeContracts`, and UI-only projection engines in `Domain` eroded UDF traceability and widened incremental rebuild blast radius.
- **Decision:** Unify all engine signals into `RuntimeDomainEvent` on `AgentEventBus`, route them through a single `@MainActor` `WorkbenchEventDispatcher` backed by `AppWorkspaceContext` SSOT, extract `EgressPolicyCoordinator`/`SessionLifecycleCoordinator`/`HarnessPersistenceCoordinator`/`CheckoutUndoService`/`TurnRunnerBridgeService` out of `AppComposition`/`AgentKernel`, segregate `BrowserSessionStore` + 4 `OrchestrationActionPort` ISP sub-ports + `Runtime*Contracts`, break `EngineSandbox` `MicroVM <-> Seatbelt` coupling via `Boundary/`, and move 9 pure UI-only projection files out of `Domain` into `PresentationState/Projections/`.

## `DEC-2026-11-25-08`: Post-Audit Concurrency, Cascade Teardown & Explicit DAG Hardening
- **Why:** Residual synchronous Keychain/disk calls in `AppComposition` (`Frame 0` `ZeroSecretGatewayService` init and `Live*Ports` helpers), unlinked `willTerminate` shutdown, leaked `WKWebView` sessions on chat deletion, and implicit/unused `Package.swift` target edges risked UI stalls and orphaned child processes.
- **Decision:** Defer `ZeroSecretGatewayService` Keychain inspection to `@concurrent` `bootstrap()`, offload all `Live*Ports` catalog/scanner I/O to `@concurrent` helpers, wire `NSApplication.willTerminateNotification -> AppEnvironmentContainer.shutdown()` (evicting `BrowserSessionRegistry`, `TerminalSessionPool`, `MCPSessionPool`, `SandboxEgressProxyService`, and `AppleContainerSandboxRuntime`), inject a single shared `SessionCatalogService` into `AgentKernel`, and prune unused `PlatformServices` / single-conformer YAGNI protocols while declaring explicit `CommonFoundation` dependencies.
