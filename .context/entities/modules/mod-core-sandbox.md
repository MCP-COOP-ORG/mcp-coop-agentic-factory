---
id: "module:core.sandbox"
entityType: "Module"
title: "Core Filesystem Boundary, Two-Tier Process Sandbox & Event-Sourced Session Store"
layer: "Core"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "sandbox", "seatbelt", "worktree", "apfs", "git", "changes-scanner", "jsonl", "event-sourcing", "keychain", "models"]
source_files:
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Sandbox/Boundary/PathCanonicalizer.swift"
  - "agentic-factory/Core/Sandbox/Boundary/ScratchWorkspaceProvider.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SafeGitCommandRunner.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceSnapshotService.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesScanner.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceFileDiffProvider.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesRevertService.swift"
  - "agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/CleanEnvironmentBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/SandboxProcessRunner.swift"
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/Persistence/AgentStore/AgentCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/ModelCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/MacOSKeychainService.swift"
  - "agentic-factory/Core/Persistence/SessionStore/AgentEventBus.swift"
  - "agentic-factory/Core/Persistence/SessionStore/SessionBlobStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/SessionArtifactStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/JSONLSessionEventStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/ProjectConfigStore.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox"
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: `Core.Sandbox & SessionStore` (`module:core.sandbox`)

## Responsibility
Implements the zero-trust filesystem boundary (`PathCanonicalizer`, `ScratchWorkspaceProvider` with `0o700` POSIX permissions and empty directory cleanup, `SafeGitCommandRunner`, `WorkspaceSnapshotService` using `git worktree` or `Darwin.clonefile` APFS Copy-on-Write, and `WorkspaceChangesScanner` for `Inspector -> Changes`), two-tier child process isolation (`SeatbeltProfileBuilder`, `CleanEnvironmentBuilder`, `SandboxProcessRunner` + `MicroVMSandboxBackend`), hidden `~/.mcp-coop/` profile & project persistence (`AppProfileStore`, `ProjectConfigStore`), and append-only per-agent `JSONL` persistence (`JSONLSessionEventStore`, `SessionBlobStore` `> 64 KB` SHA-256 offloading, and `Synchronization.Mutex`-backed `AgentEventBus`).

## Key Types
* [`SandboxTokens`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift#L12-L315) — Single Source of Truth for the hidden `~/.mcp-coop/` profile hierarchy (`config/projects`, `config/plugins`, `logs`, `sandbox/profiles`, `sandbox/scratch`, `sandbox/worktrees`, `sessions`), `0o700` permissions, `64 KB` blob thresholds, `1 MB` diffable file limit, sterile Git flags/environment keys, `Clean ENV` keys, and `SHA-256` hex hashing.
* [`PathCanonicalizer`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/PathCanonicalizer.swift#L13-L131) — Resolves symlinks and blocks path traversal (`../../`), symlink escapes, and write attempts targeting `.git/hooks`, `.git/config`, `.agents`, and `.env*` (`AC-2`, `AC-3`).
* [`SafeGitCommandRunner`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/SafeGitCommandRunner.swift#L14-L115) & [`WorkspaceChangesScanner`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesScanner.swift#L14-L639) — Executes `/usr/bin/git` with `GIT_TERMINAL_PROMPT=0`, `GIT_CONFIG_NOSYSTEM=1`, `--no-optional-locks`, `-c core.fsmonitor=false`, `-c diff.external=`, `-c core.pager=cat`, scans Git/APFS/Scratch changes (`Added / Modified / Deleted`, `+N / -M`), validates paths through `PathCanonicalizer`, and reports `WorkspaceChangeSecurityWarning` for `ProtectedPathPolicy` or symlink escapes.
* [`ScratchWorkspaceProvider`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/ScratchWorkspaceProvider.swift#L12-L95) & [`WorkspaceSnapshotService`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Boundary/WorkspaceSnapshotService.swift#L14-L143) — Conforms to `ScratchWorkspaceProviding` & `WorkspaceSnapshotting`; provisions `0o700` `Scratch` sessions inside `~/.mcp-coop/sandbox/scratch/<sessionID>`, detects Git checkout metadata (`detectCheckoutMetadata`), and creates isolated session/subagent worktrees/APFS clones inside `~/.mcp-coop/sandbox/worktrees/` (`AC-3`, `AC-4`).
* [`SeatbeltProfileBuilder`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift#L16-L130), [`CleanEnvironmentBuilder`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Execution/CleanEnvironmentBuilder.swift#L13-L89), & [`SandboxProcessRunner`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Sandbox/Execution/SandboxProcessRunner.swift#L13-L150) — Generates `(version 1) (deny default) (import "bsd.sb") (deny network*) (allow file-map-executable)` profiles with POSIX `realpath` resolution, strips host environment secrets, and runs child processes inside `sandbox-exec` (`AC-5`, `AC-6`).
* [`AgentEventBus`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/AgentEventBus.swift#L14-L98), [`SessionBlobStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/SessionBlobStore.swift#L25-L103), [`SessionArtifactStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/SessionArtifactStore.swift#L32-L512), [`JSONLSessionEventStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/JSONLSessionEventStore.swift#L13-L135), & [`ProjectConfigStore`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Core/Persistence/SessionStore/ProjectConfigStore.swift#L12-L67) — Per-agent append-only `events-<agentCode>.jsonl` event store inside `~/.mcp-coop/sessions/<sessionID>/`, Zero-Trust `artifacts/<kind>/` quarantine store (`0o700` directories, `0o600` non-executable files, symlink `lstat` & secret path blocking, `<= 10 MB` cap), content-addressable `blobs/<sha256>.blob` store, `~/.mcp-coop/config/projects/<id>.json` project config store (`ProjectConfigStoring`), and CQRS `KnowledgeBaseIndexingSink` event bus (`AC-3`, `AC-4`, `AC-7`, `AC-8`).
