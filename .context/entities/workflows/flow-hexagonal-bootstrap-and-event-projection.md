---
id: "flow:app.hexagonal-bootstrap-and-projection"
entityType: "Workflow"
title: "Two-Phase Cold Bootstrap, Live Port Dispatch & Event-Bus UI Projection"
summary: "0ms main-actor startup, @concurrent *ActionPort execution, AgentEventBus -> @Observable store projection, PTY terminal sync, and atomic Undo rollback."
layer: "Composition"
status: "active"
updated_at: "2026-11-24"
tags: ["two-phase-bootstrap", "event-projection", "concurrent-ports", "atomic-undo"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-app]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-persistence]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-kernel]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-chat]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-orchestration]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-source-control]]"
  - type: "ROUTES_TO"
    target: "[[mod-feature-diagnostics]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
  - type: "USES"
    target: "[[con-five-contour-kv-caching-and-telemetry]]"
---

# Two-Phase Cold Bootstrap, Live Port Dispatch & Event-Bus UI Projection

0ms main-actor startup, @concurrent *ActionPort execution, AgentEventBus -> @Observable store projection, PTY terminal sync, and atomic Undo rollback.

## 1. Execution Pipeline
- **Step 1 (`Frame 0` Instant Window Render):** `AgenticFactoryApp` -> `AppEnvironmentContainer` mounts `WorkbenchRootView` immediately on `@MainActor` using cached `UserDefaults` theme/locale tokens with zero synchronous disk, Git, or Keychain blocking.
- **Step 2 (Two-Phase `@concurrent` Hydration):** Phase A loads lightweight project/settings catalogs and restores `lastActiveSessionID` off-main-thread; Phase B streams heavy `.context/` AST scans, Git status/unpushed commits, and `JSONL` history/telemetry snapshots asynchronously.
- **Step 3 (Unidirectional Port -> Bus -> Store Loop):** `Feature*` views invoke `@MainActor` `*ActionPort` struct witnesses in `PresentationState`, `Live*Ports` execute work inside `@concurrent` helpers on `AgentKernel`, and `RuntimeEventStreamBinder` projects `AgentEventBus` streams back into the `8` `@Observable` stores and `ModalRouter`.
- **Step 4 (Terminal & App-Activation Sync):** Interactive `SwiftTerm` commands (`350ms` debounced on `Return`/tab switch) and app foregrounding trigger background `WorkspaceChangesScanner` and `.context/` re-syncs without UI stutter.
- **Step 5 (Atomic Checkpoint Undo):** Confirming `Undo` on a user turn truncates `events-*.jsonl`, rolls back `[THK]/[DEC]/[EXC]` branches and dual telemetry ledgers, invalidates KV/Read caches, restores the prompt/mentions to `PromptComposerStore`, and optionally reverts workspace files.

## 2. Behavioral & Failure Guarantees
- **G1 (Keystroke AttributeGraph Isolation):** Per-character typing, `/` and `@` palette state, and pending chips mutate solely inside `PromptComposerStore`, causing zero view invalidations in `ChatTimelineWidget`.
- **G2 (FIFO Non-Deadlocking Escalations):** Permission, domain-allowlist, MCP auth/elicitation, shadow dry-run, and `[SA-4]` browser takeover requests carry explicit `sessionID` attribution and queue deterministically through `ModalRouter` without blocking `@MainActor`.
- **G3 (Multi-Session Tab & Background Turn Isolation):** Switching `selectedSessionID` never switches or aborts in-flight turns in `AgentKernel.sessions`; background turns stream into their own per-session UI buffers (`liveStateBySessionID`, `liveActivityBySessionID`), composer drafts swap via `draftsBySessionID`, and every async store loader enforces `activeSessionID == sessionID` after `await`.
