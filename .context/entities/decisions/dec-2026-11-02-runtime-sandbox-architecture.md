---
id: "decision:2026-11-02.runtime-sandbox-architecture"
entityType: "DecisionLog"
title: "Runtime & Sandbox Architecture"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-08"
superseded_by: null
tags: ["agent-kernel", "seatbelt", "worktree-isolation", "hook-sha256", "jsonl-event-store", "cve-2026-48124", "mcp-stdio-sandbox"]
source_files: []
relations:
  - type: "EXPOSES"
    target: "contract:runtime.sandbox"
  - type: "EXPOSES"
    target: "contract:runtime.mcp-connectors"
---

# Decision Log: Runtime & Sandbox Architecture (`decision:2026-11-02.runtime-sandbox-architecture`)

> Architectural decisions governing the actor-isolated offline runtime kernel, two-tier process sandboxing, zero-trust filesystem boundaries, SHA-256 hook verification, and append-only JSONL event sourcing.

## 1. Active Decisions (`status: active`)

### `DEC-2026-11-02-01`: Host Hardened Runtime & Child Process Sandboxing
- **Context:** Nested macOS App Sandbox entitlements block an IDE from spawning `sandbox-exec` child sandboxes and developer toolchains.
- **Decision:** Distribute the host app with `ENABLE_APP_SANDBOX = NO` and `ENABLE_HARDENED_RUNTIME = YES`, isolating all agent tool and hook child processes via `Seatbelt` (`sandbox-exec`) in [[mod-core-sandbox]].

### `DEC-2026-11-02-02`: Two-Tier Pluggable Process Sandbox (`Seatbelt` + `Micro-VM`)
- **Context:** Agent command execution requires strict deny-by-default filesystem and network isolation with sterile environment variables.
- **Decision:** Implement `SeatbeltProfileBuilder`, `CleanEnvironmentBuilder`, and `SandboxProcessRunner` alongside `MicroVMSandboxBackend` under [[con-runtime-sandbox]].

### `DEC-2026-11-02-03`: Zero-Trust Filesystem Boundary & Worktree Isolation (`CVE-2026-48124`)
- **Context:** Autonomous coding agents must be prevented from escaping the project root or tampering with `.git/hooks`, `.git/config`, `.agents`, or `.env*`.
- **Decision:** Enforce symlink-resolved path validation in `PathCanonicalizer`, provision `0o700` `Scratch` directories in `~/.mcp-coop/sandbox/scratch/`, and isolate parallel work via `git worktree` / APFS Copy-on-Write snapshots (`WorkspaceSnapshotService`).

### `DEC-2026-11-02-04`: Dual-Contour Hook Pipeline with `SHA-256` Gate
- **Context:** External lifecycle hooks found in repositories pose a supply-chain execution risk if run without explicit user trust.
- **Decision:** Execute built-in hooks natively in [[mod-core-runtime]] (`BuiltInSessionStartHook`) and require a matching `SHA-256` digest in `AppProfileStore.trustedHookDigests` before running external scripts inside `SandboxProcessRunner`.

### `DEC-2026-11-02-05`: Per-Agent Append-Only `JSONL` Event Sourcing & Blob Offloading
- **Context:** Multi-agent sessions require crash-safe conversation, tool, log, and diff replay without bloating event streams with large payloads.
- **Decision:** Persist each agent's timeline in `events-<agentCode>.jsonl` (`JSONLSessionEventStore`), offload payloads `> 64 KB` to `blobs/<sha256>.blob` (`SessionBlobStore`), and broadcast updates through `AgentEventBus` ([[mod-core-sandbox]], [[mod-core-runtime]]).

### `DEC-2026-11-08-06`: Scoped MCP Server Seatbelt Policy & Official `swift-sdk` Streaming Transport
- **Context:** Official `modelcontextprotocol/swift-sdk` clients require long-lived bidirectional `stdin/stdout` streams and outbound network connectivity for API-backed connectors, whereas one-shot bash commands in `SandboxProcessRunner` enforce `(deny network*)` and strip all secret keys in `CleanEnvironmentBuilder`.
- **Decision:** Introduce `SandboxStreamingProcessChannel` and `.mcpStdioServer(allowedRoots:)` in `SeatbeltProfileBuilder` + `CleanEnvironmentBuilder` under [[con-runtime-mcp-connectors]], allowing outbound network, `MCP Roots`-scoped file access, and Keychain-backed per-server secret injection while maintaining hard denials on `~/.ssh`, `~/.aws`, `.git/hooks`, `.git/config`, `.agents`, and `.env*`.
