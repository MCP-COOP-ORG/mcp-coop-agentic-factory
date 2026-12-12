---
id: "mod:app-composition"
entityType: "Module"
title: "App Composition"
summary: "Hexagonal dependency injection root wiring headless Engine*/PlatformServices backends to PresentationState ports off the main thread and assembling WorkbenchRootView."
layer: "Composition"
status: "active"
updated_at: "2026-12-12"
unit: "AppComposition"
execution: "main-actor"
visibility: "public"
constraints: []
allowed_deps: []
tags: ["composition-root", "live-ports", "background-wiring"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/AppComposition/AppEnvironmentContainer.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/BrowserWebViewHostRepresentable.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/DemoSeed/UIDemoSeedBootstrapper.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/DemoSeed/UIDemoSeedOfflineTurnMock.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/DemoSeed/UIDemoSeedTokens.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/DemoSeed/UIDemoSeedWorkspaceIO.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/DemoSeed/UIDemoSeedZeroTrustHooks.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts+Execution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts+ExecutionHelpers.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts+SpeculativeRace.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts+Browser.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts+Inspector.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts+SpeculativeRace.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts+SquadAndHandoffs.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+BackgroundExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+ChatExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+HarnessExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveProjectsAndSettingsPorts+Evals.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveProjectsAndSettingsPorts+ZeroTrust.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveProjectsAndSettingsPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeDeltaBatcher.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeEventStreamBinder.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph+Bootstrap.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph+EgressPolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchHeaderBreadcrumbsView.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchRootView.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchShortcutsAndNavigation.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/AppCompositionIntegrationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ContextGraphMissionMapIntegrationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/EgressDomainAuthorizationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/EvalGoldenCaseWiringTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/HeaderBreadcrumbsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ModalHostAndShowcaseTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ModelReadinessWiringTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/MultiSessionBinderIsolationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/PipelineLivePortsAndBinderTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/SquadAndHandoffsCompositionTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ZeroTrustCompositionIntegrationTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[flow-harness-control-deck-and-mcp-configuration]]"
  - type: "CONTAINS"
    target: "[[flow-live-browser-handoff-and-navigation]]"
  - type: "CONTAINS"
    target: "[[flow-model-readiness-probe]]"
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-engine-context]]"
  - type: "USES"
    target: "[[mod-engine-runtime]]"
  - type: "USES"
    target: "[[mod-engine-sandbox]]"
  - type: "USES"
    target: "[[mod-feature-chat]]"
  - type: "USES"
    target: "[[mod-feature-diagnostics]]"
  - type: "USES"
    target: "[[mod-feature-orchestration]]"
  - type: "USES"
    target: "[[mod-feature-projects]]"
  - type: "USES"
    target: "[[mod-feature-settings]]"
  - type: "USES"
    target: "[[mod-feature-source-control]]"
  - type: "USES"
    target: "[[mod-feature-terminal]]"
  - type: "USES"
    target: "[[mod-platform-services]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "USES"
    target: "[[mod-system-harness]]"
  - type: "IMPLEMENTS"
    target: "[[con-sidebar-projects-and-conversations]]"
  - type: "IMPLEMENTS"
    target: "[[con-trailing-sidebar-diagnostics-and-changes]]"
  - type: "USES"
    target: "[[con-model-readiness-probe]]"
---
# App Composition

Hexagonal dependency injection root wiring headless Engine*/PlatformServices backends to PresentationState ports off the main thread and assembling WorkbenchRootView.

## 1. Architectural Role
- Instantiates `RuntimeServiceGraph` (injecting a single shared `SessionCatalogService` into `AgentKernel` and `ProjectLessonMemoryStore` for episodic project lessons), binds `RuntimeEventStreamBinder` + `RuntimeDeltaBatcher` (SSE chunk coalescing with mandatory tail-flush before structural events, plus `.lessonCandidateProposed` background persistence) from `AgentEventBus.subscribeDomainEvents()` to `WorkbenchEventDispatcher`, gates turn-time lesson loading on `isLearnedGuardrailsInjectionEnabled`, and delegates egress policy, session teardown, and harness persistence to Engine coordinators (`EgressPolicyCoordinator`, `SessionLifecycleCoordinator`, `HarnessPersistenceCoordinator`).
- Composes all seven autonomous `Feature*` widgets, `BrowserWebViewHostRepresentable` (`WKWebView` bridge), and `WorkbenchHeaderBreadcrumbsView` into `WorkbenchShell` (`WorkbenchRootView` with `navigationSearchHandler` focus routing and reactive `WorkbenchSidebarCommands` binding primary/secondary chords from `SettingsStore.keyboardShortcuts` persisted via `AppProfileStore`), centralized modal/escalation hosting (`WorkbenchModalHostModifier` exhaustively routing `WorkbenchEscalationKind` including `.projectTrust` and `.allowForSession` vs `.allowForProject` separation), and the sole `public` boundary for `App`.

## 2. Hard Invariants & Boundaries
- Sole target allowed to declare `public` symbols (`AppEnvironmentContainer`, `WorkbenchRootView`, `WorkbenchSidebarCommands`), which must never leak `package`-internal types.
- Zero synchronous Keychain or disk I/O in `init()` (`Frame 0` warms `ZeroSecretGatewayService` asynchronously in `bootstrap()`); every disk, Git, Keychain, or AST/context operation in `Live*Ports` executes inside `@concurrent` helpers off `@MainActor`.

## 3. State & Data Rules
- Wraps escalation continuations in `withTaskCancellationHandler` and cancels session escalations on `cancelTurn`/`stopMainAgentCascade`, resolves active-project `projectSecurityPolicy` consistently across `BrowserSessionRegistry` and `SettingsStore`, hydrates `securityAuditEvents` alongside session diagnostics, and evicts `BrowserSessionRegistry` + `TerminalSessionPool` on session deletion and `shutdown()`.
