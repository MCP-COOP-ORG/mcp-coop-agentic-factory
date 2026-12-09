---
id: "flow:app.hexagonal-bootstrap-and-projection"
entityType: "Workflow"
title: "Two-Phase Cold Bootstrap, Live Port Dispatch & Event-Bus UI Projection"
summary: "0ms main-actor startup, @concurrent *ActionPort execution, AgentEventBus -> @Observable store projection, PTY terminal sync, and atomic Undo rollback."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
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
- **Step 1 (`Frame 0` Instant Window Render):** `AgenticFactoryApp` -> `AppEnvironmentContainer` mounts `WorkbenchRootView` immediately on `@MainActor` using cached `UserDefaults` theme/locale tokens with zero synchronous disk, Git, or Keychain IPC (`ZeroSecretGatewayService` bindings warm up asynchronously in Step 2).
- **Step 2 (Two-Phase `@concurrent` Hydration):** Phase A loads project/settings catalogs and Zero-Secret bindings off-main-thread while keeping the welcome screen (`selectedSessionID == nil`) and hydrating global orchestration/autocomplete catalogs; Phase B runs upon selecting a session (or materializing a new conversation session on first prompt submission) to stream `.context/` AST scans, Git status/unpushed commits, `securityAuditEvents`, and `JSONL` history/telemetry snapshots asynchronously.
- **Step 3 (Unidirectional UDF Action -> `@concurrent` Port -> Bus -> Store Loop):** `Feature*` views dispatch cross-store intents via `WorkbenchEventDispatcher` (`AppWorkspaceContext` SSOT) and `*ActionPort` struct witnesses, `Live*Ports` execute I/O inside `@concurrent` helpers, and `RuntimeEventStreamBinder` reduces `RuntimeDomainEvent` streams back onto `@MainActor` stores.
- **Step 4 (Terminal, App-Activation & Termination Lifecycle):** Interactive `SwiftTerm` commands (`350ms` debounced) trigger background Git/`.context/` re-syncs; `NSApplication.willTerminateNotification` invokes `AppEnvironmentContainer.shutdown()` to cleanly stop PTYs, `WKWebView`s, MCP servers, egress proxies, and Micro-VMs.
- **Step 5 (Atomic Checkpoint Undo):** Confirming `Undo` truncates `events-*.jsonl`, rolls back `Thinking`/`Decision`/`Execution` branches and dual telemetry ledgers, invalidates KV/Read caches, restores the prompt/mentions to `PromptComposerStore`, and optionally reverts workspace files.

## 2. Behavioral & Failure Guarantees
- **G1 (Keystroke AttributeGraph Isolation):** Per-character typing, `/` and `@` palette state, and pending chips mutate solely inside `PromptComposerStore`, causing zero view invalidations in `ChatTimelineWidget`.
- **G2 (Cancellation-Safe FIFO Escalations):** Escalation continuations wrap `withTaskCancellationHandler`, coalesce duplicate `request.id` callbacks, and auto-cancel with `.deny` on `cancelTurn`/`stopMainAgentCascade`/session deletion so background tasks never hang.
- **G3 (Hydration-Buffered Multi-Session Isolation):** Switching `S1 -> S2` synchronously clears stale `S1` timeline state (`prepareForSessionSwitch`), buffers incoming `S2` events in `pendingHydrationEvents` until `loadTimeline` replays them, routes `.submitCurrentPrompt(sessionID:)` strictly to `S2`, and guards overlapping spinners via reference-counted `activeLoadCount`/`activeBusyCount`.
