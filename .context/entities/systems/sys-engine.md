---
id: "sys:engine"
entityType: "System"
title: "Engine System"
summary: "Headless nonisolated backend layer executing AgentKernel turns, cognitive state graphs, MCP sessions, AST/context indexing, and multi-tier sandboxes."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-06"
tags: ["headless-engine", "agent-runtime", "zero-trust-sandbox"]
relations:
  - type: "CONTAINS"
    target: "[[mod-engine-context]]"
  - type: "CONTAINS"
    target: "[[mod-engine-runtime]]"
  - type: "CONTAINS"
    target: "[[mod-engine-sandbox]]"
  - type: "CONTAINS"
    target: "[[mod-eval-cli]]"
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
- Drives autonomous multi-agent execution, 5-contour LRU-bounded KV-cache coordination, bundled `SystemHarness` compilation, `.context/` v3.0 scanning, and OS adapter bridges (`MacOSKeychainService`, `SpeechAnalyzerService`, `WorkspaceSystemService`).
- Enforces zero-trust filesystem confinement, two-tier Seatbelt SBPL / embedded Apple `Containerization` OCI Micro-VM (`WarmMicroVMContainerPool`), `ZeroSecretGatewayService`, `OutputDLPScrubber`, Split-Horizon browser sandboxing, and anti-SSRF egress filtering.

## 2. Hard Invariants & Boundaries
- Zero UI framework or `DesignSystem` imports across engine modules; `mod-engine-sandbox-browser-sandbox` isolates `@MainActor` WebKit controllers behind domain contracts, while `MCP` and `Containerization` remain encapsulated via `internal import`.
- Single-flight actors (`MCPSessionPool`, `WarmMicroVMContainerPool`, `AgentKernel`) enforce strict RAM/LRU quotas and zero blocking I/O inside `MutexBox` or cooperative pools.

## 3. State & Data Rules
- Persists append-only JSONL session ledgers, SHA-256 content-addressed blobs, dual-write OTel telemetry, `<= 10 MB` rotated `0o600` security audits, and quarantined artifacts under `~/.mcp-coop/`, streaming events over dual-channel `AgentEventBus`.
