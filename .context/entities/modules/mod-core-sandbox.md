---
id: "module:core.sandbox"
entityType: "Module"
title: "Core Filesystem Boundary, Two-Tier Process Sandbox & Event-Sourced Session Store"
layer: "Core"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-03"
superseded_by: null
tags: ["macos", "swift", "sandbox", "seatbelt", "worktree", "apfs", "jsonl", "event-sourcing", "keychain", "models"]
source_files:
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Sandbox/Boundary/PathCanonicalizer.swift"
  - "agentic-factory/Core/Sandbox/Boundary/ScratchWorkspaceProvider.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceSnapshotService.swift"
  - "agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/CleanEnvironmentBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/SandboxProcessRunner.swift"
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/Persistence/AgentStore/AgentCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/ModelCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/MacOSKeychainService.swift"
  - "agentic-factory/Core/Persistence/SessionStore/AgentEventBus.swift"
  - "agentic-factory/Core/Persistence/SessionStore/SessionBlobStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/JSONLSessionEventStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/ProjectConfigStore.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: `Core.Sandbox & SessionStore` (`module:core.sandbox`)

## Responsibility
Implements the zero-trust filesystem boundary (`PathCanonicalizer`, `ScratchWorkspaceProvider` with `0o700` POSIX permissions and empty directory cleanup, and `WorkspaceSnapshotService` using `git worktree` or `Darwin.clonefile` APFS Copy-on-Write), two-tier child process isolation (`SeatbeltProfileBuilder`, `CleanEnvironmentBuilder`, `SandboxProcessRunner` + `MicroVMSandboxBackend`), hidden `~/.mcp-coop/` profile & project persistence (`AppProfileStore`, `ProjectConfigStore`), and append-only per-agent `JSONL` persistence (`JSONLSessionEventStore`, `SessionBlobStore` `> 64 KB` SHA-256 offloading, and `Synchronization.Mutex`-backed `AgentEventBus`).

## Key Types
* [`SandboxTokens`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift#L12-L260) — Single Source of Truth for the hidden `~/.mcp-coop/` profile hierarchy (`config/projects`, `config/plugins`, `logs`, `sandbox/profiles`, `sandbox/scratch`, `sandbox/worktrees`, `sessions`), `0o700` permissions, `64 KB` blob thresholds, `Clean ENV` keys, and `SHA-256` hex hashing.
* [`PathCanonicalizer`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/PathCanonicalizer.swift#L13-L131) — Resolves symlinks and blocks path traversal (`../../`), symlink escapes, and write attempts targeting `.git/hooks`, `.git/config`, `.agents`, and `.env*` (`AC-2`, `AC-3`).
* [`ScratchWorkspaceProvider`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/ScratchWorkspaceProvider.swift#L12-L95) & [`WorkspaceSnapshotService`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/WorkspaceSnapshotService.swift#L14-L140) — Conforms to `ScratchWorkspaceProviding` & `WorkspaceSnapshotting`; provisions `0o700` `Scratch` sessions inside `~/.mcp-coop/sandbox/scratch/<sessionID>`, cleans up unused empty `Scratch` folders (`AC-1`), and creates isolated subagent worktrees/APFS clones inside `~/.mcp-coop/sandbox/worktrees/` (`AC-4`).
* [`SeatbeltProfileBuilder`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift#L16-L130), [`CleanEnvironmentBuilder`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Execution/CleanEnvironmentBuilder.swift#L13-L89), & [`SandboxProcessRunner`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Execution/SandboxProcessRunner.swift#L13-L150) — Generates `(version 1) (deny default) (import "bsd.sb") (deny network*) (allow file-map-executable)` profiles with POSIX `realpath` resolution, strips host environment secrets, and runs child processes inside `sandbox-exec` (`AC-5`, `AC-6`).
* [`AgentEventBus`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/AgentEventBus.swift#L14-L98), [`SessionBlobStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/SessionBlobStore.swift#L25-L103), [`JSONLSessionEventStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/JSONLSessionEventStore.swift#L13-L135), & [`ProjectConfigStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/ProjectConfigStore.swift#L12-L67) — Per-agent append-only `events-<agentCode>.jsonl` event store inside `~/.mcp-coop/sessions/<sessionID>/`, content-addressable `blobs/<sha256>.blob` store, `~/.mcp-coop/config/projects/<id>.json` project config store (`ProjectConfigStoring`), and CQRS `KnowledgeBaseIndexingSink` event bus (`AC-7`, `AC-8`).
