---
id: "contract:runtime.sandbox"
entityType: "Contract"
title: "Two-Tier Sandbox & Event Store"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-07"
superseded_by: null
tags: ["seatbelt", "micro-vm", "scratch-workspace", "protected-paths", "jsonl-events", "hook-sha256"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Contract: Two-Tier Sandbox & Event Store (`contract:runtime.sandbox`)

> Establishes the `AgentKernel` state machine, Seatbelt and Micro-VM process sandboxing, `PathCanonicalizer` boundary enforcement, SHA-256 hook verification, and append-only JSONL event storage.

## 1. Scope & Architectural Invariants
- Defines the security and persistence foundation for all autonomous agent operations inside `~/.mcp-coop/` (`sandbox/scratch`, `sandbox/worktrees`, `config/projects`, and `sessions`).
- Enforces zero-trust filesystem containment (`PathCanonicalizer` symlink resolution + `ProtectedPathPolicy` write denials) and deny-default `sandbox-exec` Seatbelt profiles with sterile environment variables.
- Persists per-agent execution history in append-only `events-<agentCode>.jsonl` files with content-addressed `blobs/<sha256>.blob` offloading for payloads over `64 KB`.

## 2. Acceptance Criteria
- **`AC-1` (Zero-Trust Scratch Mode `0o700`):** Isolates standalone conversations inside `~/.mcp-coop/sandbox/scratch/<SessionUUID>` with `0o700` POSIX permissions and supports promotion to a project folder.
- **`AC-2` (Canonical Path & Symlink Escape Guard):** Resolves every candidate URL via `resolvingSymlinksInPath().standardizedFileURL` against `workspaceRootURL`, throwing `.pathOutsideBoundary` or `.symlinkEscapeDetected` on escapes.
- **`AC-3` (Trust Handoff Protection — `CVE-2026-48124`):** Rejects write operations targeting `.git/hooks`, `.git/config`, `.agents`, or `.env*` at both `PathCanonicalizer` and Seatbelt levels with `.protectedPathMutationAttempt`.
- **`AC-4` (Subagent File Isolation):** Provisions isolated `git worktree` checkouts or `Darwin.clonefile` APFS Copy-on-Write snapshots so parallel subagents never race on working-tree files.
- **`AC-5` (Deny-Default Seatbelt & Offline Lockdown):** Compiles literal `(subpath ...)` `sandbox-exec` profiles (`(deny default)`, `(deny network*)`) using `Darwin.realpath` without glob expansion and explicit protected-path write denials.
- **`AC-6` (Sterile Subprocess Environment):** Strips host secrets (`SSH_AUTH_SOCK`, `AWS_*`, `GITHUB_TOKEN`, `*_API_KEY`) via `CleanEnvironmentBuilder`, passing only sanitized `PATH`, `HOME`, `LANG`, and `MCP_COOP_*` variables.
- **`AC-7` (Per-Agent Append-Only JSONL & Blob Store):** Writes agent events to `events-<agentCode>.jsonl` inside `~/.mcp-coop/sessions/<SessionUUID>/` and offloads payloads exceeding `64 KB` to `blobs/<sha256>.blob`.
- **`AC-8` (Subagent Context Encapsulation & CQRS Sink):** Passes only a bounded `SubagentContextSlice` to subagents and exposes `KnowledgeBaseIndexingSink` on `AgentEventBus`.
- **`AC-9` (Dual-Contour Hooks & SHA-256 Gate):** Executes built-in hooks natively in Swift while requiring external script hooks to match a trusted `SHA-256` digest before running inside Seatbelt.
- **`AC-10` (Actor State Machine & Session Bootstrap):** Transitions `AgentKernel` deterministically (`uninitialized -> bootstrappingSession -> ready`), restoring `lastActiveSessionID` or provisioning a fresh `Scratch` session.

## 3. Key Protocols & Domain Types
- **`WorkspaceBoundaryValidating` (`PathCanonicalizer`)** — Validates canonical path containment and blocks writes to `ProtectedPathPolicy` targets.
- **`SandboxExecuting` (`SandboxProcessRunner`)** — Executes child processes inside compiled `SeatbeltProfileCompiler` profiles or Micro-VM adapters with sterile environments.
- **`ScratchWorkspaceProviding` & `WorkspaceSnapshotting`** — Manage `0o700` scratch directories, project promotions, `git worktree` checkouts, and APFS CoW clones.
- **`AgentHookDispatching` (`HookPipelineDispatcher`)** — Runs built-in Swift hooks and `SHA-256`-verified external script hooks across session and tool lifecycle events.
- **`SessionEventStoring` (`SessionJSONLEventStore`)** — Append-only per-agent JSONL event store paired with `SessionBlobStore` for content-addressed large payload storage.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-feature-agent-logs]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
