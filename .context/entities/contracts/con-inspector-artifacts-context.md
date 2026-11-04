---
id: "contract:runtime.inspector-artifacts-context"
entityType: "Contract"
title: "Real-Time & Event-Sourced Inspector Artifacts, Zero-Trust Session Artifact Quarantine (0o700/0o600), and Prompt Composer + Add Context Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "swiftui", "inspector", "artifacts", "prompt-composer", "context", "sandbox", "security", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/InspectorDomainModels.swift"
  - "agentic-factory/Domain/Models/AgentArtifactModels.swift"
  - "agentic-factory/Domain/Models/Runtime/WorkspaceAuthorityModels.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Persistence/SessionStore/SessionArtifactStore.swift"
  - "agentic-factory/Core/System/WorkspaceSystemService.swift"
  - "agentic-factory/Core/Runtime/Catalog/SessionCatalogService.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Core/Components/AppInspectorScaffoldPrimitives.swift"
  - "agentic-factory/Features/AgentArtifacts/ViewModels/AgentArtifactsViewModel.swift"
  - "agentic-factory/Features/AgentArtifacts/Views/AgentArtifactsView.swift"
  - "agentic-factory/Features/AgentArtifacts/Components/AgentArtifactRowView.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel.swift"
  - "agentic-factory/Features/PromptComposer/Views/PromptComposerView.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptAccessoryBarView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
  - "agentic-factory/ContentView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "DEPENDS_ON"
    target: "contract:runtime.inspector-changes-worktree"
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

# Contract: `Inspector -> Artifacts`, Zero-Trust `SessionArtifactStore` & `+ Add Context` (`contract:runtime.inspector-artifacts-context`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-9`) for replacing runtime mocks in `Inspector -> Artifacts` with a unified Input/Output session artifact registry (`Plans`, `Walkthroughs`, `Images`, `Attached Files`), introducing the Zero-Trust `SessionArtifactStore` quarantine inside `~/.mcp-coop/sessions/<sessionID>/artifacts/` (`0o700` directories, `0o600` files without `+x`, `lstat` symlink blocking, secret denylist, `10 MB` cap), and wiring the `+ Add Context` (`Files` / `Images`) menu and removable attachment chips (`×`) in `PromptComposerView`.

## Specification Acceptance Criteria (`AC-1 .. AC-9`)
* **`AC-1` (Honest `Inspector -> Artifacts` Without Runtime Mocks & Deterministic `A -> Z` Ordering)**:
  - `AgentArtifactsViewModel.makeDefaultSampleItems()` returns `[]` in runtime (`AgentArtifactSampleCatalog` is reserved for `#Preview` and explicit test injection via `defaultSampleItems()`).
  - Categories (`filteredGroups`) render in canonical order (`Plans -> Walkthroughs -> Images -> Attached Files`), and artifact items within each category (`group.items`) are sorted alphabetically (`localizedStandardCompare`, `A -> Z`).
* **`AC-2` (Enriched `AgentArtifactItem` & `Artifact Preview Popover` Readiness)**:
  - `AgentArtifactItem` carries `actorTag: AgentActorTag`, `artifactFilePath: String?`, `byteCount: Int`, and `sha256Hex: String?`, and conforms to `InspectorRuntimeSyncableItem` (shared with `AgentChangedFileItem` for `100% DRY` UUID-preserving runtime synchronization).
  - `AgentArtifactsViewModel` and `AgentArtifactRowView` expose `selectedArtifactID: UUID?`, `selectArtifact(_:)`, and `onArtifactSelected: ((AgentArtifactItem) -> Void)?` for the upcoming Artifact Preview Popover, plus a right-click context menu (`Reveal in Finder` and `Copy Path` via `WorkspaceSystemIntegrating`).
* **`AC-3` (Zero-Trust Quarantine `SessionArtifactStore` in `~/.mcp-coop/sessions/<sessionID>/artifacts/`)**:
  - Each session stores its artifacts under `~/.mcp-coop/sessions/<sessionID>/artifacts/<kind>/` (`plan`, `walkthrough`, `image`, `attachment`) with strict POSIX permissions: **`0o700` on directories** (`rwx------`) and **`0o600` on files** (`rw-------`, stripping any `+x` executable bit).
  - Deleting a session (`deleteSessionFromDisk`) atomically removes its `artifacts/` directory along with the session folder.
* **`AC-4` (Multi-Layer Security Gate — `CVE-2026-48124` & DoS Defense)**:
  - **Symlink Rejection (`lstat` / `isSymbolicLink`)**: Any symbolic link is rejected before reading bytes (`AgentArtifactSecurityWarning.symlinkRejected`).
  - **Secret & Protected Path Denylist**: Files matching `ProtectedPathPolicy.isSecretOrProtectedAttachment` (`.env*`, `.ssh/*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `id_rsa*`, `id_ed25519*`, `.git/config`, `.git/hooks/*`) are blocked (`AgentArtifactSecurityWarning.protectedOrSecretFileBlocked`).
  - **Filename Sanitization & Size Cap**: Filenames are sanitized via `InspectorFileSyntaxTokens.sanitizeArtifactFileName`, and files exceeding `SandboxTokens.maxArtifactAttachmentBytes` (`10 MB`) or non-regular files are rejected (`AgentArtifactSecurityWarning.fileTooLarge` / `.invalidFileType`). All security rejections emit a `.warning` log entry into `Inspector -> Logs`.
* **`AC-5` (`+ Add Context` Menu (`Files` / `Images`) in `PromptComposerView`)**:
  - `PromptAccessoryBarView.leadingContent` hosts a `26×26pt` circular `+` menu button (`PromptAddContextMenuButton`) driven by `PromptContextAttachmentMode` (`.files`, `.images`), invoking `WorkspaceSystemIntegrating.pickContextFiles(mode:)`.
* **`AC-6` (Composer Attachment Chips (`×`) Lifecycle & `Inspector -> Artifacts` Synchronization)**:
  - Selecting files via `+ Add Context` immediately ingests them into `SessionArtifactStore`, displays removable chips (`×`) at the top of `PromptComposerView` (`pendingAttachments`), and adds them to `Inspector -> Artifacts` (`Images` or `Attached Files`).
  - Clicking `×` on a chip **before** prompt submission removes the file from `pendingAttachments`, deletes the quarantined copy in `SessionArtifactStore`, appends `.artifactRemoved`, and removes it from `Inspector -> Artifacts`.
  - Submitting the prompt (`submitPrompt`) clears `pendingAttachments` from the composer input while keeping the artifacts permanently in `Inspector -> Artifacts` and injecting bounded UTF-8 text (`<= 64 KB`) / image metadata into the LLM prompt context.
* **`AC-7` (Hybrid Output Artifacts Discovery: `Plans` & `Walkthroughs`)**:
  - `SessionArtifactStore` and `WorkspaceRuntimeCoordinator` automatically classify and persist output artifacts from agent responses (structured `# Implementation Plan` / `# Walkthrough` markdown documents) and workspace files matching canonical plan (`implementation_plan.md`, `*_plan.md`, `*_spec.md`, `PLANS.md`) and walkthrough (`walkthrough.md`, `verification_report.md`, `*_walkthrough.md`, `*_report.md`) patterns, recording `.artifactProduced` in `events-<agentCode>.jsonl`.
* **`AC-8` (`JSONL` Replay & Session Switching Synchronization)**:
  - Session bootstrap, conversation switching, attachment mutation, and response completion replay `.artifactProduced` / `.artifactRemoved` events from `events-<agentCode>.jsonl`, reconcile with `SessionArtifactStore`, and update `AgentArtifactsViewModel`.
* **`AC-9` (Clean Code, Zero Magic Tokens & Verification)**:
  - 100% centralized tokens (`SandboxTokens`, `AppSymbols`, `ThemeDimensions`, `AppStrings`, `Localizable.xcstrings`, `AppAccessibilityIDs`, `UITestTokens`), `0 errors, 0 warnings` in `BuildProject(buildForTesting: true)`, and comprehensive Unit + UI test coverage.
