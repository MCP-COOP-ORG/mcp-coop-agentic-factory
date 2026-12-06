---
id: "sys:app"
entityType: "System"
title: "App System"
summary: "Thin application entry point, dependency injection root, background live port adapters, and cross-layer UI <-> Engine workflows."
layer: "Composition"
status: "active"
updated_at: "2026-12-06"
tags: ["composition-root", "di-wiring", "e2e-workflows"]
relations:
  - type: "CONTAINS"
    target: "[[mod-app]]"
  - type: "CONTAINS"
    target: "[[mod-app-composition]]"
  - type: "CONTAINS"
    target: "[[flow-interactive-slash-modes-and-learning]]"
  - type: "CONTAINS"
    target: "[[flow-hexagonal-bootstrap-and-event-projection]]"
  - type: "CONTAINS"
    target: "[[flow-context-progressive-retrieval]]"
  - type: "CONTAINS"
    target: "[[flow-sidebar-catalog-and-project-settings]]"
  - type: "CONTAINS"
    target: "[[flow-trailing-sidebar-logs-changes-and-artifacts]]"
  - type: "CONTAINS"
    target: "[[flow-group-chat-timeline-and-undo]]"
  - type: "CONTAINS"
    target: "[[flow-pipeline-mission-control-and-cascade-stop]]"
  - type: "CONTAINS"
    target: "[[flow-telemetry-observatory-and-quota-pipeline]]"
  - type: "USES"
    target: "[[sys-engine]]"
  - type: "USES"
    target: "[[sys-features]]"
---
# App System

Top-level composition branch uniting the executable shell (`mod-app`), the dependency-injection root (`mod-app-composition`), UI smoke/E2E tests, and end-to-end cross-layer workflows.

## 1. Architectural Role
- Wires `sys-engine` actors and services into `sys-presentation` stores via struct-witness `*ActionPort` adapters, `RuntimeEventStreamBinder`, and `RuntimeDeltaBatcher`.
- Serves as the Lowest Common Ancestor container for cross-layer application workflows such as `flow-hexagonal-bootstrap-and-event-projection` and `flow-context-progressive-retrieval`.

## 2. Hard Invariants & Boundaries
- `mod-app-composition` is the sole target permitted to declare `public` entry points (`AppEnvironmentContainer`, `WorkbenchRootView`, `WorkbenchSidebarCommands`) consumed by `App/`.
- Every disk, Git, Keychain, or context-scanner call invoked from UI action ports MUST hop off `@MainActor` through `@concurrent` background helpers.

## 3. State & Data Rules
- Owns process-lifetime dependency graph construction, bridges asynchronous `AgentEventBus` streams onto `@MainActor` observable stores, and coordinates graceful `shutdown()` teardown on application exit.
