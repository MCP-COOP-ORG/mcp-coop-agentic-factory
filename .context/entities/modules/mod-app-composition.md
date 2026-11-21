---
id: "mod:app-composition"
entityType: "Module"
title: "App Composition"
summary: "Hexagonal dependency injection root wiring headless Engine*/PlatformServices backends to PresentationState ports off the main thread and assembling WorkbenchRootView."
layer: "Composition"
status: "active"
updated_at: "2026-11-21"
unit: "AppComposition"
execution: "main-actor"
visibility: "public"
constraints: []
allowed_deps: []
tags: ["composition-root", "live-ports", "background-wiring"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/AppComposition/AppEnvironmentContainer.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts+Execution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts+ExecutionHelpers.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts+Inspector.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+BackgroundExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+ChatExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+HarnessExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveProjectsAndSettingsPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeEventStreamBinder.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph+Bootstrap.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph+EgressPolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchHeaderBreadcrumbsView.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchRootView.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/AppCompositionIntegrationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ContextGraphMissionMapIntegrationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/EgressDomainAuthorizationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/HeaderBreadcrumbsTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ModalHostAndShowcaseTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/PipelineLivePortsAndBinderTests.swift"
relations:
  - type: "CONTAINS"
    target: "[[flow-harness-control-deck-and-mcp-configuration]]"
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
---
# App Composition

Hexagonal dependency injection root wiring headless Engine*/PlatformServices backends to PresentationState ports off the main thread and assembling WorkbenchRootView.

## 1. Architectural Role
- Instantiates RuntimeServiceGraph, binds AgentEventBus streams to observable stores via RuntimeEventStreamBinder, and implements all Live*Ports adapters (including @concurrent Git branch checkout and commit).
- Composes all seven autonomous Feature* widgets and WorkbenchHeaderBreadcrumbsView (Git branch, project, and chat Liquid Glass menus) into WorkbenchShell (WorkbenchRootView) with centralized modal/escalation hosting and exposes the sole public boundary for App.

## 2. Hard Invariants & Boundaries
- Sole target allowed to declare public symbols (AppEnvironmentContainer, WorkbenchRootView), which must never leak package-internal types.
- Every disk, Git, Keychain, or AST/context operation triggered by UI ports executes inside @concurrent helpers off @MainActor.

## 3. State & Data Rules
- Coordinates the active runtime session lifecycle, wires SandboxEgressProxyService domain authorization (project allowlist, session rules, and interactive escalation modals off @MainActor), and bridges asynchronous background outcomes back onto main-actor stores.
