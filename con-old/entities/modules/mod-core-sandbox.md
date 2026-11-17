---
id: "module:core.sandbox"
entityType: "Module"
title: "Process Sandbox & Session Store"
layer: "Core"
status: "active"
valid_from: "2026-11-02"
updated_at: "2026-11-11"
superseded_by: null
tags: ["seatbelt", "path-canonicalizer", "worktree-snapshot", "changes-scanner", "diff-provider", "jsonl-store", "keychain"]
source_files:
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Sandbox/Boundary/PathCanonicalizer.swift"
  - "agentic-factory/Core/Sandbox/Boundary/ScratchWorkspaceProvider.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SafeGitCommandRunner.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceSnapshotService.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesScanner.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceFileDiffProvider.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesRevertService.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceSafeFileWalker.swift"
  - "agentic-factory/Core/Sandbox/Boundary/ShadowWorkspaceDryRunService.swift"
  - "agentic-factory/Core/Sandbox/Execution/SeatbeltProfileBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/CleanEnvironmentBuilder.swift"
  - "agentic-factory/Core/Sandbox/Execution/SandboxProcessRunner.swift"
  - "agentic-factory/Core/Sandbox/Execution/SandboxStreamingProcessChannel.swift"
  - "agentic-factory/Core/Sandbox/Execution/SandboxTierRouter.swift"
  - "agentic-factory/Core/Sandbox/MicroVM/MicroVMImageStore.swift"
  - "agentic-factory/Core/Sandbox/MicroVM/MicroVMInstanceController.swift"
  - "agentic-factory/Core/Sandbox/MicroVM/MicroVMStandbyPool.swift"
  - "agentic-factory/Core/Sandbox/MicroVM/MicroVMSandboxBackend.swift"
  - "agentic-factory/Core/Sandbox/Browser/BrowserSplitHorizonPolicy.swift"
  - "agentic-factory/Core/Sandbox/Browser/IsolatedDOMSnapshotBridge.swift"
  - "agentic-factory/Core/Sandbox/Browser/QuarantinedWebDownloadHandler.swift"
  - "agentic-factory/Core/Sandbox/Browser/HardenedWebViewSessionController.swift"
  - "agentic-factory/Core/Sandbox/Browser/BrowserSessionRegistry.swift"
  - "agentic-factory/Core/Sandbox/Inspection/ShellCommandLexer.swift"
  - "agentic-factory/Core/Sandbox/Inspection/ShellCommandRiskAnalyzer.swift"
  - "agentic-factory/Core/Sandbox/Network/PrivateIPRangeGuard.swift"
  - "agentic-factory/Core/Sandbox/Network/SandboxEgressProxyService.swift"
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/Persistence/AgentStore/AgentCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/ModelCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/MacOSKeychainService.swift"
  - "agentic-factory/Core/Persistence/SessionStore/AgentEventBus.swift"
  - "agentic-factory/Core/Persistence/SessionStore/SessionBlobStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/SessionArtifactStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/JSONLSessionEventStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/JSONLTelemetryStore.swift"
  - "agentic-factory/Core/Persistence/SessionStore/ProjectConfigStore.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.hardened-browser"
  - type: "IMPLEMENTS"
    target: "contract:runtime.microvm-shadow"
  - type: "IMPLEMENTS"
    target: "contract:runtime.local-permissions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.context-graph"
  - type: "IMPLEMENTS"
    target: "contract:runtime.token-telemetry"
  - type: "IMPLEMENTS"
    target: "contract:runtime.mcp-connectors"
  - type: "IMPLEMENTS"
    target: "contract:runtime.sandbox"
  - type: "IMPLEMENTS"
    target: "contract:runtime.llm-models"
  - type: "IMPLEMENTS"
    target: "contract:runtime.agent-manifest"
  - type: "IMPLEMENTS"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.diff-viewer-ide"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
  - type: "TESTED_BY"
    target: "module:tests.suite"
---

# Module: Process Sandbox & Session Store (`module:core.sandbox`)

> Enforces the zero-trust filesystem boundary, Seatbelt child-process isolation, Git worktree and APFS snapshots, and append-only JSONL session persistence under `~/.mcp-coop/`.

## 1. Architectural Responsibility
- Implements the `Core` security boundary and persistence infrastructure for user profiles, agent catalogs, LLM credentials, and event-sourced sessions.
- Isolates subagent workspaces using Git worktrees or APFS Copy-on-Write clones (`clonefile`), scans file changes, and computes unified diff hunks.
- Blocks symlink escapes, path traversal (`../../`), secret file access (`.env*`), and host environment leakage via `PathCanonicalizer` and `sandbox-exec`.

## 2. Key Subsystems & Types
- **`PathCanonicalizer` & `SandboxTokens`** — Canonical `realpath` validator blocking symlink escapes and protected paths (`.git/hooks`, `.agents`, `.env*`), backed by `~/.mcp-coop/` path tokens.
- **`SeatbeltProfileBuilder`, `CleanEnvironmentBuilder` & `SandboxProcessRunner`** — Generates deny-by-default Seatbelt SBPL profiles, strips host secret env vars, and executes child processes with timeout and `96 KB` output caps.
- **`ScratchWorkspaceProvider` & `WorkspaceSnapshotService`** — Provisions `0o700` scratch directories and creates isolated Git worktrees or APFS clones for session and subagent checkouts.
- **`SafeGitCommandRunner`, `WorkspaceChangesScanner`, `WorkspaceFileDiffProvider` & `WorkspaceChangesRevertService`** — Runs sterile `/usr/bin/git` commands to scan dirty files, compute unified diffs (`±3` context lines), and revert hunks or files.
- **`JSONLSessionEventStore`, `SessionBlobStore` & `AgentEventBus`** — Per-agent append-only `events-<agentCode>.jsonl` log store, content-addressable `> 64 KB` SHA-256 blob offloading, and mutex-backed event bus.
- **`SessionArtifactStore`** — Quarantines session artifacts inside `0o700` folders with `0o600` non-executable permissions, `lstat` symlink checks, and `10 MB` size limits.
- **`AppProfileStore`, `ProjectConfigStore`, `AgentCatalogStore`, `ModelCatalogStore` & `MacOSKeychainService`** — Persists user preferences, project configs, AAIF agent manifests, LLM model catalogs, and Keychain API keys.
- **`SeatbeltProfileBuilder` (Subagent Isolation)** — Enforces role least-privilege Seatbelt sandbox profiles for resident subagents (`Explorer` read-only, `Implementer` read-write, `Reviewer` read-only project root with `/tmp` session scratch writes) conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-runtime-sandbox]], [[con-runtime-llm-models]], [[con-runtime-agent-manifest]], [[con-session-workspace-inspector-persistence]], [[con-inspector-changes-worktree]], [[con-inspector-diff-viewer-ide]], [[con-inspector-artifacts-context]], [[con-runtime-token-telemetry]], [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-domain]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
