---
id: "contract:inspector.artifacts-context"
entityType: "Contract"
title: "Inspector Artifacts & Quarantine"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-07"
superseded_by: null
tags: ["inspector-artifacts", "quarantine-store", "prompt-attachments", "symlink-defense", "sha256"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "DEPENDS_ON"
    target: "module:core.sandbox"
  - type: "DEPENDS_ON"
    target: "module:core.runtime"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-artifacts"
  - type: "DEPENDS_ON"
    target: "module:feature.prompt-composer"
  - type: "DEPENDS_ON"
    target: "module:feature.workspace"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Inspector Artifacts & Quarantine (`contract:inspector.artifacts-context`)

> Specifies real-time session artifact tracking in Inspector, zero-trust file quarantine with symlink and secret guards, and prompt context attachment chips.

## 1. Scope & Architectural Invariants
- Unifies input attachments (`Images`, `Attached Files`) and agent output documents (`Plans`, `Walkthroughs`) inside `Inspector -> Artifacts` and `PromptComposerView`.
- Quarantines every ingested artifact under `~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/` with `0o700` directory permissions, `0o600` non-executable file permissions, `lstat` symlink rejection, and a `10 MB` cap.
- Synchronizes `Domain` artifact models (`AgentArtifactItem`) across `Core` quarantine storage (`SessionArtifactStore`), JSONL event streams, and `Features` view models without cross-feature imports.

## 2. Acceptance Criteria
- **`AC-1` (Honest Runtime & Deterministic Ordering):** Starts `AgentArtifactsViewModel` with an empty runtime list (`[]`), ordering categories as `Plans -> Walkthroughs -> Images -> Attached Files` and items alphabetically (`A -> Z`).
- **`AC-2` (Enriched Artifact Model & Context Menu):** Extends `AgentArtifactItem` with `actorTag`, `artifactFilePath`, `byteCount`, and `sha256Hex`, conforming to `InspectorRuntimeSyncableItem` with Finder reveal and path copy actions.
- **`AC-3` (Zero-Trust Quarantine Store):** Stores per-session artifacts in `0o700` directories and `0o600` files (stripping `+x`), deleting the entire quarantine folder when the session is removed.
- **`AC-4` (Multi-Layer Security Gate):** Rejects symbolic links (`lstat`), blocked secret files (`ProtectedPathPolicy`), invalid file types, and payloads exceeding `10 MB`, logging `.warning` entries to `Inspector -> Logs`.
- **`AC-5` (`+ Add Context` Composer Menu):** Hosts `PromptAddContextMenuButton` (`Files` / `Images`) in `PromptAccessoryBarView`, invoking `WorkspaceSystemIntegrating.pickContextFiles(mode:)`.
- **`AC-6` (Composer Attachment Chips Lifecycle):** Ingests selected files into `SessionArtifactStore` as removable chips (`pendingAttachments`), deleting pre-submit removals from quarantine or injecting bounded UTF-8 text (`<= 64 KB`) on submit.
- **`AC-7` (Hybrid Output Artifact Discovery):** Automatically classifies agent markdown responses (`# Implementation Plan`, `# Walkthrough`) and canonical workspace plan/walkthrough files, recording `.artifactProduced` events.
- **`AC-8` (JSONL Replay & Session Switching):** Replays `.artifactProduced` and `.artifactRemoved` events from `events-<agentCode>.jsonl` on session bootstrap or switch and reconciles them with `SessionArtifactStore`.
- **`AC-9` (Zero Magic Tokens & Clean Boundaries):** Centralizes all security limits, symbols, localized strings, and accessibility identifiers across `Domain` and `Core` token registries.

## 3. Key Protocols & Domain Types
- **`AgentArtifactItem`** — Identifiable domain value type representing a quarantined input attachment or generated plan/walkthrough with `sha256Hex` and `byteCount`.
- **`SessionArtifactStoring`** — Core runtime protocol managing `0o700`/`0o600` quarantine ingestion, output discovery, removal, and security validation.
- **`AgentArtifactSecurityWarning`** — Typed security rejection reason (`symlinkRejected`, `protectedOrSecretFileBlocked`, `fileTooLarge`, `invalidFileType`).
- **`InspectorRuntimeSyncableItem`** — Shared protocol unifying UUID-preserving runtime synchronization across `AgentArtifactItem` and `AgentChangedFileItem`.
- **`PromptContextAttachmentMode`** — Enumerates `.files` and `.images` picker modes for the `+ Add Context` menu in `PromptComposerView`.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-feature-agent-artifacts]], [[mod-feature-prompt-composer]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
