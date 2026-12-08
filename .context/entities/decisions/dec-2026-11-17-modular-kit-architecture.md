---
id: "dec:2026-11-17.modular-kit-architecture"
entityType: "DecisionLog"
title: "Modular Kit, Compiler & Bootstrap Decisions"
summary: "Cross-cutting architectural decisions governing the 17-target hexagonal package, strict compiler isolation, Context Graph v3.0, two-phase bootstrap, and Wave 1–3 hardening."
layer: "CrossCutting"
status: "active"
superseded_by: null
updated_at: "2026-12-08"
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
  - id: "DEC-2026-11-30-09"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-12-08-01"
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
- **Why:** Fragmented engine event channels, scattered cross-store mutations in `AppComposition`/Views, bloated `*ActionPort` and domain contract protocols, and UI-only projection engines in `Domain` eroded UDF traceability and widened incremental rebuild blast radius.
- **Decision:** Unify all engine signals into `RuntimeDomainEvent` on `AgentEventBus`, route them through a single `@MainActor` `WorkbenchEventDispatcher` backed by `AppWorkspaceContext` SSOT, extract `EgressPolicyCoordinator`/`SessionLifecycleCoordinator`/`HarnessPersistenceCoordinator`/`CheckoutUndoService`/`TurnRunnerBridgeService` out of `AppComposition`/`AgentKernel`, segregate `BrowserSessionStore` + 4 `OrchestrationStore` ISP sub-ports + focused `Domain/Contracts/` files, break `EngineSandbox` `MicroVM <-> Seatbelt` coupling via `Boundary/`, and move UI-only projection engines out of `Domain` into `PresentationState/Projections/`.

## `DEC-2026-11-25-08`: Post-Audit Concurrency, Cascade Teardown & Explicit DAG Hardening
- **Why:** Residual synchronous Keychain/disk calls in `AppComposition` (`Frame 0` `ZeroSecretGatewayService` init and `Live*Ports` helpers), unlinked quit teardown, leaked `WKWebView` sessions on chat deletion, and implicit/unused `Package.swift` target edges risked UI stalls and orphaned child processes.
- **Decision:** Defer `ZeroSecretGatewayService` Keychain inspection to `@concurrent` `bootstrap()`, offload all `Live*Ports` catalog/scanner I/O to `@concurrent` helpers, wire `AppLifecycleDelegate` (`NSApplicationDelegate` + `TerminationReplyGate`) to `AppEnvironmentContainer.shutdown()`, inject a single shared `SessionCatalogService` into `AgentKernel`, and prune unused `PlatformServices` edges while declaring explicit `CommonFoundation` dependencies.

## `DEC-2026-11-30-09`: YAGNI Contract Pruning, Wave 1–3 Hardening & 12-Contour Semantic Context Gate
- **Why:** Single-conformer domain protocols added indirection without DI value, unbounded caches/pools risked RAM growth, holding `Mutex` across I/O or IPC stalled cooperative threads, and fragmented specs drifted from live code symbols.
- **Decision:** Prune 17 YAGNI single-conformer protocols from `Domain/Contracts/` (retaining 12 real I/O & polymorphic contract files); enforce RAM/LRU quotas in `BranchPromptCacheCoordinator`, `ToolOutputReadCacheStore`, `MCPSessionPool`, and `WarmMicroVMContainerPool`; move `MacOSKeychainService` IPC and `SandboxProcessRunner` pipe draining outside `Mutex` while introducing single-flight `CoalescingGate` and `RuntimeDeltaBatcher`; consolidate documentation into `spec/ARCHITECTURE.md` guarded by 12-contour `03-context-check.py --strict` (ghost symbols, canonical sections, cross-doc links, and contract coverage).

## `DEC-2026-12-08-01`: Unified Recursive Agent + 15-Role `SystemHarness` Blueprints, `#H-N` Blackboard & Zero Abbreviations
- **Why:** Splitting a fixed main agent from 4 singleton subagents prevented parallel same-role workers, nested delegation, and custom root roles, while legacy cryptic abbreviations and `Codable` fallbacks added parsing complexity and prompt noise.
- **Decision:** Unify all session participants under `AgentInstanceID` (`<roleSlug>-<ordinal>`) and `AgentInstanceDescriptor` (`parentAgentID`, `depth`, bounded by `SystemHarnessSessionPreset.maxDelegationDepth`), bundle 15 specialist role blueprints in `SystemHarness` with in-memory `search_role_blueprints` discovery and `#H-N` `HandoffEnvelope` / `HandoffChipProjection` blackboard exchange, and remove all legacy abbreviations and fallback decoders in favor of full names ("Think", "Decide", "Execute", "Coordinator", and 14 specialist roles).
