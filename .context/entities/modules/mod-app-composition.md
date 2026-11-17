---
id: "mod:app-composition"
entityType: "Module"
title: "App Composition"
summary: "App Composition module within build unit AppComposition (9 source files)."
layer: "Composition"
status: "active"
updated_at: "2026-11-17"
unit: "AppComposition"
execution: "main-actor"
visibility: "public"
constraints: []
allowed_deps: []
tags: ["app-composition"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/AppComposition/AppEnvironmentContainer.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveChatAndComposerPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveOrchestrationAndInspectorPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LivePorts+BackgroundExecution.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/LiveProjectsAndSettingsPorts.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeEventStreamBinder.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/RuntimeServiceGraph.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchModalHostModifier.swift"
  - "Packages/AgenticFactoryKit/Sources/AppComposition/WorkbenchRootView.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/AppCompositionIntegrationTests.swift"
  - "Packages/AgenticFactoryKit/Tests/AppCompositionTests/ModalHostAndShowcaseTests.swift"
relations:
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
---
# App Composition

App Composition module within build unit AppComposition (9 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
