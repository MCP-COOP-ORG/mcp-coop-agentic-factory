---
id: "contract:runtime.sandbox"
entityType: "Contract"
title: "Agent Runtime Kernel, Seatbelt/Micro-VM Sandbox, Workspace Boundary, Dual-Contour Hooks & Event-Sourced Session Store Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-02"
superseded_by: null
tags: ["macos", "swift", "runtime", "sandbox", "seatbelt", "hooks", "jsonl", "event-sourcing", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/WorkspaceAuthorityModels.swift"
  - "agentic-factory/Domain/Models/Runtime/SandboxExecutionModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentHookModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: `Runtime & Sandbox Kernel` (`contract:runtime.sandbox`)

## Purpose
Defines the formal Spec-Driven Development (SDD) boundaries, security invariants, and executable Swift 6 contracts for the offline Agent Runtime Kernel (`AgentKernel`), two-tier process sandboxing (`Seatbelt` + `Micro-VM` adapter), filesystem boundary protection (`Scratch 0o700` + `Project Folder` + `Worktree/APFS CoW`), dual-contour hook execution (`Built-in Swift` + `SHA-256 Verified External Script`), and per-agent append-only `JSONL` event persistence.

## Specification Acceptance Criteria (`AC-1 .. AC-10`)
* **`AC-1` (Zero-Trust Scratch Mode `0o700`)**: Standalone conversations outside project folders are isolated inside `~/.mcp-coop/sandbox/scratch/<SessionUUID>` (alongside `~/.mcp-coop/config/projects`, `~/.mcp-coop/sandbox/worktrees`, and `~/.mcp-coop/sessions`) with `0o700` POSIX permissions and support promotion to a project folder.
* **`AC-2` (Canonical Path & Symlink Escape Guard)**: Every path is resolved via `resolvingSymlinksInPath().standardizedFileURL` and validated against the canonical `workspaceRootURL`; traversal (`../../`) or symlink escapes throw `.pathOutsideBoundary` / `.symlinkEscapeDetected`.
* **`AC-3` (Trust Handoff Protection — `CVE-2026-48124`)**: Write operations (`AccessIntent.write`) targeting protected paths inside a workspace (`.git/hooks`, `.git/config`, `.agents`, `.env*`) are unconditionally rejected at both `PathCanonicalizer` and `Seatbelt` levels with `.protectedPathMutationAttempt`.
* **`AC-4` (Subagent File Isolation)**: Parallel subagents (`[SA-1..3]`) operate in isolated snapshots (`git worktree` for Git repositories or `Darwin.clonefile` APFS Copy-on-Write clones for non-Git directories).
* **`AC-5` (Deny-Default Seatbelt & Offline Lockdown)**: Generated `sandbox-exec` profiles enforce `(version 1) (deny default) (import "bsd.sb")`, `(deny network*)`, `(allow file-map-executable)`, literal escaped `(subpath ...)` rules resolved via `Darwin.realpath` without glob expansion, and explicit write denials on protected subdirectories.
* **`AC-6` (Sterile Subprocess Environment — `Clean ENV`)**: Child processes never inherit `ProcessInfo.processInfo.environment` secrets (`SSH_AUTH_SOCK`, `AWS_*`, `GITHUB_TOKEN`, `*_API_KEY`); only sanitized `PATH`, sandboxed `HOME`, `LANG`, and `MCP_COOP_*` variables are passed.
* **`AC-7` (Per-Agent Append-Only JSONL & Blob Offloading)**: Events for each agent (`[MA]`, `[SA-1..3]`) are persisted in separate `events-<agentCode>.jsonl` files inside `~/.mcp-coop/sessions/<SessionUUID>/`, while payloads exceeding `64 KB` are offloaded to `blobs/<sha256>.blob`.
* **`AC-8` (Subagent Context Encapsulation & CQRS Hook)**: Subagents receive only a bounded `SubagentContextSlice` (never parent chat history), and `AgentEventBus` exposes `KnowledgeBaseIndexingSink` for future personal knowledge base indexing.
* **`AC-9` (Dual-Contour Hooks & `SHA-256` Gate)**: Built-in system hooks (`BuiltInSessionStartHook`) run natively in Swift, whereas external script hooks must match a trusted `SHA-256` digest in `AppProfileStore.trustedHookDigests` before running inside the Seatbelt sandbox.
* **`AC-10` (Actor State Machine, Session Restoration & Live Inspector Telemetry)**: `AgentKernel` transitions deterministically (`uninitialized -> bootstrappingSession -> ready`), restores `lastActiveSessionID` or bootstraps a new `Scratch` session (cleaning up empty abandoned `Scratch` directories when `autoCleanEmptyScratchSessions` is enabled), executes `SessionStart`, and streams live log entries into `Inspector -> AgentLogsViewModel`.

## Exposed Protocols (`RuntimeContracts.swift`)
* [`ScratchWorkspaceProviding`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L12-L28) — `Scratch` `0o700` provisioning, `Scratch -> Project` promotion, and empty `Scratch` directory cleanup.
* [`ProjectConfigStoring`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L32-L42) — Persistence for `~/.mcp-coop/config/projects/<id>.json` (`ProjectResourceConfig`).
* [`WorkspaceBoundaryValidating`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L46-L52) — Symlink resolution, boundary containment, and `ProtectedPathPolicy` write enforcement.
* [`WorkspaceSnapshotting`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L56-L62) — Isolated `git worktree` and APFS Copy-on-Write (`Darwin.clonefile`) snapshots for subagents.
* [`SandboxExecuting`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L66-L70) — Pluggable child process sandboxing (`Seatbelt` + `Micro-VM`).
* [`AgentHookDispatching`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L74-L81) — Dual-contour hook pipeline execution.
* [`SessionEventStoring`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L85-L102) & [`KnowledgeBaseIndexingSink`](file:///Users/vitali_shpakowski/MCP-COOP-DAO/agentic-factory/agentic-factory/Domain/Contracts/RuntimeContracts.swift#L106-L108) — Per-agent append-only `JSONL` event store and CQRS indexing sink.
