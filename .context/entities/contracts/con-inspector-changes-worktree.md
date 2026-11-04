---
id: "contract:runtime.inspector-changes-worktree"
entityType: "Contract"
title: "Real-Time & Event-Sourced Inspector Changes, 2026 Safe Diff Scanner, and Branch / New Worktree Isolation Selector Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "swiftui", "inspector", "changes", "worktree", "git", "sandbox", "security", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/AgentChangeModels.swift"
  - "agentic-factory/Domain/Models/Runtime/WorkspaceAuthorityModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SandboxTokens.swift"
  - "agentic-factory/Core/Sandbox/Boundary/SafeGitCommandRunner.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceSnapshotService.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesScanner.swift"
  - "agentic-factory/Core/Runtime/Catalog/SessionCatalogService.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Features/AgentChanges/ViewModels/AgentChangesViewModel.swift"
  - "agentic-factory/Features/AgentChanges/Views/AgentChangesView.swift"
  - "agentic-factory/Features/AgentChanges/Components/AgentChangedFileRowView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceCheckoutSelectorView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
  - "agentic-factory/ContentView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.session-workspace-inspector-persistence"
  - type: "DEPENDS_ON"
    target: "module:core.sandbox"
  - type: "DEPENDS_ON"
    target: "module:core.runtime"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-changes"
  - type: "DEPENDS_ON"
    target: "module:feature.workspace"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Inspector -> Changes`, 2026 Safe Diff Scanner & `Branch / New Worktree` Selector (`contract:runtime.inspector-changes-worktree`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-10`) for replacing mock fixtures in `Inspector -> Changes` with real session-scoped file change tracking (`A -> Z` directory and file ordering), introducing the `Branch / Work in a New Worktree` selector pill and popover above `PromptComposerView`, enforcing 2026 security controls in `SafeGitCommandRunner` and `WorkspaceChangesScanner`, displaying the `160pt` scrollable `Unpushed Commits (N)` section at the bottom of `Inspector -> Changes`, and preparing the domain contract for the upcoming Diff Viewer Popover.

## Specification Acceptance Criteria (`AC-1 .. AC-10`)
* **`AC-1` (Honest `Inspector -> Changes` Without Runtime Mocks & Deterministic `A -> Z` Ordering)**:
  - `AgentChangesViewModel.makeDefaultSampleItems()` returns `[]` in runtime (`AgentChangeSampleCatalog` is reserved for `#Preview` and explicit test injection).
  - Directory groups (`filteredGroups`) are sorted alphabetically (`localizedStandardCompare`, `A -> Z`), and files within each directory group (`group.files`) are sorted alphabetically (`localizedStandardCompare`, `A -> Z`).
* **`AC-2` (`Branch / Work in a New Worktree` Selector Left Above `PromptComposerView`)**:
  - A compact selector pill (`WorkspaceCheckoutSelectorView`) is aligned `.leading` directly above `PromptComposerView`:
    - **Git Project**: displays branch icon + branch label (`main` or `worktree · main`) and opens a popover containing the project folder header, the direct checkout branch option (`✓`), `AppDivider`, and `Work in a New Worktree (Keeps your checkout untouched)` (`✓`).
    - **Non-Git Project Folder**: displays folder icon + folder name and opens a popover switching between `Direct Project Folder` and `Work in an Isolated Snapshot (Keeps your project folder untouched (APFS CoW))`.
    - **Scratch Session (`0o700`)**: displays `Scratch` badge and opens a popover with `Scratch Sandbox (0o700)` header and `Move to Project` quick promotion list.
* **`AC-3` (Session-Scoped `Work in a New Worktree` / `APFS Snapshot` Lifecycle)**:
  - Selecting `Work in a New Worktree` provisions an isolated `git worktree --detach` (or APFS `clonefile` snapshot for non-Git folders) inside `~/.mcp-coop/sandbox/worktrees/` via `WorkspaceSnapshotService`, updates `WorkspaceAuthority.checkoutContext` (`isolationMode: .isolatedSnapshot`) and `rootDirectoryPath` in `manifest.json`, and keeps the user's primary project checkout untouched.
  - Switching back to direct checkout restores `authority.rootDirectoryPath` to `projectRootDirectoryPath` and persists the updated `manifest.json`.
* **`AC-4` (2026 Security-Hardened `SafeGitCommandRunner` & `WorkspaceChangesScanner`)**:
  - `SafeGitCommandRunner` executes `/usr/bin/git` without shell interpolation using a sterile `CleanEnvironmentBuilder` environment (`GIT_TERMINAL_PROMPT=0`, `GIT_CONFIG_NOSYSTEM=1`) and explicit safety flags (`--no-optional-locks`, `-c core.fsmonitor=false`, `-c diff.external=`, `-c core.pager=cat`).
  - `WorkspaceChangesScanner` computes accurate `Added (A)`, `Modified (M)`, and `Deleted (D)` statuses and `+N / -M` line stats via `git status --porcelain=v1 -z -uall` + `git diff HEAD --numstat -z` (with unborn `HEAD` fallback) for Git workspaces, and bounded filesystem comparison (`maxDiffableFileBytes = 1 MB`, `NUL`-byte binary detection) for `Scratch` / APFS snapshots.
* **`AC-5` (Zero-Trust Boundary & `CVE-2026-48124` Trust Handoff Detection)**:
  - Every candidate file path is validated through `PathCanonicalizer`: symlink escapes outside `authority.rootDirectoryURL` are rejected and reported in `securityWarnings`.
  - Any mutation targeting `ProtectedPathPolicy` (`.git/hooks`, `.git/config`, `.agents`, `.env*`) emits a `.warning` runtime log record into `Inspector -> Logs`.
* **`AC-6` (Hybrid `JSONL + Live Scanner` Synchronization Across Sessions)**:
  - Session bootstrap, conversation switching, prompt completion, and isolation mode toggling synchronize `.fileChanged` events from `events-<agentCode>.jsonl` with live `WorkspaceChangesScanner` results and update `AgentChangesViewModel`.
* **`AC-7` (Diff Viewer Popover Readiness)**:
  - `AgentChangedFileItem` carries `actorTag` and `workspaceRootPath: String?`, and `AgentChangesViewModel` / `AgentChangedFileRowView` expose `selectedFileID: UUID?` and `onFileSelected: ((AgentChangedFileItem) -> Void)?` for the next task.
* **`AC-8` (Clean Code, Zero Magic Tokens & Verification)**:
  - 100% centralized tokens (`SandboxTokens`, `AppSymbols`, `ThemeDimensions`, `AppStrings`, `Localizable.xcstrings`, `AppAccessibilityIDs`, `UITestTokens`), strict `Domain <- Core <- Features` boundaries, `0 errors, 0 warnings` in `BuildProject(buildForTesting: true)`, and full Unit + UI test coverage.
* **`AC-9` (Safe Unpushed Git Commits Scanner & Controlled `git push` with `+N / -M` Line Stats)**:
  - `WorkspaceChangesScanner` populates `WorkspaceChangesScanResult.unpushedCommits: [AgentUnpushedCommitItem]` ordered newest-first (`HEAD` at top) using `SafeGitCommandRunner`.
  - Supports three Git repository states: branch with upstream (`@{u}..HEAD`), branch/worktree in a repository with remotes but no upstream (`HEAD --not --remotes`), and local-only Git repository without remotes (`HEAD`, up to `50` commits).
  - Aggregates total `addedLines` (`+N`) and `deletedLines` (`-M`) per commit from `--numstat` and shares diff-stat formatting with `AgentChangedFileItem` via `AgentDiffLineMetricsItem` (`100% DRY`).
  - `SafeGitCommandRunner.pushUnpushedCommits(in:userHomeDirectoryURL:)` executes a fast-forward-only `git push --porcelain` via `Process` (zero shell interpolation, `-c protocol.allow=user`, `-c core.sshCommand=/usr/bin/ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new`, whitelisted `SSH_AUTH_SOCK`).
* **`AC-10` (Bottom `160pt` Scrollable `Unpushed Commits (N)` Section & Yellow `Push` Button in `Inspector -> Changes`)**:
  - When `!viewModel.unpushedCommits.isEmpty`, `AgentChangesView` renders a bottom section of fixed height `160pt` (`unpushedCommitsSectionHeight`) separated by `AppDivider(.horizontal)` with the subtitle `Unpushed Commits (N)` / `Незапушенные коммиты (N)` on the left, a compact yellow (`statusWarning`) `Push` button (`AppSymbols.gitPush`) on the right, and a vertical `ScrollView`.
  - When `unpushedCommits.isEmpty`, the bottom section is hidden so no vertical space is wasted. When `filteredGroups.isEmpty` and `!unpushedCommits.isEmpty`, the bottom `160pt` section remains visible below the working-tree area.
  - Each commit row (`AgentUnpushedCommitRowView`) displays the commit icon (`AppSymbols.gitCommit`), 7-char monospaced `shortHash`, single-line truncated `subject` with full tooltip, and the shared `AgentDiffLineStatsPairView` (`+N / -M`).
