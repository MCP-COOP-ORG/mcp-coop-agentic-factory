---
id: "sys:engine"
entityType: "System"
title: "Engine System"
summary: "Headless nonisolated backend layer executing AgentKernel turns, cognitive state graphs, MCP sessions, AST/context indexing, and multi-tier sandboxes."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
tags: ["headless-engine", "agent-runtime", "zero-trust-sandbox"]
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-context]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox]]"
  - type: "CONTAINS"
    target: "[[mod-platform-services]]"
  - type: "CONTAINS"
    target: "[[mod-system-harness]]"
  - type: "CONTAINS"
    target: "[[flow-command-permission-shadow-and-sandbox]]"
  - type: "CONTAINS"
    target: "[[flow-cognitive-turn-and-subagent-execution]]"
  - type: "CONTAINS"
    target: "[[dec-2026-11-17-runtime-sandbox-security]]"
  - type: "USES"
    target: "[[sys-foundation]]"
---
# Engine System

Headless nonisolated backend layer executing AgentKernel turns, cognitive state graphs, MCP sessions, AST/context indexing, and multi-tier sandboxes.

## 1. Architectural Role
- Drives autonomous multi-agent execution, 5-contour KV-cache coordination, bundled system harness compilation, .context/ graph scanning, and OS adapter bridges.
- Enforces zero-trust filesystem confinement, Seatbelt SBPL / Linux Micro-VM process isolation, Split-Horizon browser sandboxing, and anti-SSRF egress filtering.

## 2. Hard Invariants & Boundaries
- Zero UI framework or DesignSystem imports across engine modules; only BrowserSandbox isolates main-thread WebKit controllers behind domain contracts.
- External MCP SDK symbols remain encapsulated via internal import inside EngineRuntime and never leak into package signatures.

## 3. State & Data Rules
- Persists append-only JSONL session ledgers, SHA-256 content-addressed blobs, token telemetry, and 0o600 quarantined artifacts under ~/.mcp-coop/.
