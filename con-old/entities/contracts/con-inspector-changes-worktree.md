---
id: "contract:inspector.changes-worktree"
entityType: "Contract"
title: "Inspector Changes & Worktree"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-04"
updated_at: "2026-11-11"
superseded_by: null
tags: ["inspector-changes", "worktree", "git-diff", "unpushed-commits", "checkout-selector"]
source_files: []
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

# Contract: Inspector Changes & Worktree (`contract:inspector.changes-worktree`)

> Governs real-time working-tree change scanning, unpushed Git commit tracking, sterile Git subprocess execution, and per-session worktree or APFS snapshot isolation.

## 1. Scope & Architectural Invariants
- Connects live workspace file modifications and unpushed Git commits to `Inspector -> Changes` and the checkout isolation selector pill above the prompt composer.
- Executes `/usr/bin/git` exclusively through `SafeGitCommandRunner` without shell interpolation, using a sterile `CleanEnvironmentBuilder` environment and disabled external diff/hook helpers.
- Validates every candidate path through `PathCanonicalizer` (`CVE-2026-48124`) before surfacing changes or mutating checkout isolation state across `Domain`, `Core`, and `Features`.

## 2. Acceptance Criteria
- **`AC-1` (Honest Runtime, Compact Directory Tree & Deterministic `A -> Z` Ordering):** Initializes `AgentChangesViewModel` with `[]` in runtime and organizes modified paths into a compact hierarchical prefix tree (`AgentChangeDirectoryTreeNode`) containing exclusively directories with changed files, sorted alphabetically (`localizedStandardCompare`).
- **`AC-2` (Branch & Worktree Selector Pill):** Renders `WorkspaceCheckoutSelectorView` above the bottom input card, adapting its popover to Git repositories (`Direct` vs `New Worktree`), non-Git folders (`APFS Snapshot`), and `Scratch` sandboxes (`Move to Project`).
- **`AC-3` (Session-Scoped Worktree & APFS Lifecycle):** Provisions isolated `git worktree --detach` or APFS Copy-on-Write clones inside `~/.mcp-coop/sandbox/worktrees/` via `WorkspaceSnapshotService` and persists `checkoutContext` in `manifest.json`.
- **`AC-4` (Security-Hardened Git Runner & Scanner):** Runs `git status --porcelain=v1 -z -uall` and `git diff HEAD --numstat -z` with `--no-optional-locks` and `GIT_CONFIG_NOSYSTEM=1`, falling back to bounded (`1 MB`) snapshot comparison for non-Git workspaces.
- **`AC-5` (Zero-Trust Boundary & Protected Path Warnings):** Rejects symlink escapes outside `authority.rootDirectoryURL` and logs `.warning` entries to `Inspector -> Logs` whenever `.git/hooks`, `.git/config`, `.agents`, or `.env*` are touched.
- **`AC-6` (Hybrid JSONL & Live Scanner Sync):** Reconciles `.fileChanged` events from `events-<agentCode>.jsonl` with live `WorkspaceChangesScanner` results on session bootstrap, switch, prompt completion, checkout mode toggle, Inspector tab selection (`onTabSelected`), and macOS application activation (`NSApplication.didBecomeActiveNotification`).
- **`AC-7` (Diff Viewer Selection Readiness):** Enriches `AgentChangedFileItem` with `actorTag` and `workspaceRootPath` and exposes `onFileSelected` on `AgentChangesViewModel` to open the diff viewer modal.
- **`AC-8` (Zero Magic Tokens & Clean Architecture):** Centralizes all Git flags, byte caps, symbols, strings, and accessibility IDs across `SandboxTokens` and `Core` design tokens.
- **`AC-9` (Unpushed Git Commits Scanner & Safe Push):** Scans unpushed commits (`@{u}..HEAD`, `HEAD --not --remotes`, or local `HEAD`) with `+N / -M` line stats and executes fast-forward `git push --porcelain` with batch SSH options.
- **`AC-10` (Bottom `160pt` Unpushed Commits Section):** Displays a collapsible `160pt` bottom section in `AgentChangesView` with a warning-accented `Push` button whenever `unpushedCommits` is non-empty.

## 3. Key Protocols & Domain Types
- **`AgentChangedFileItem`** — Domain model representing an added, modified, or deleted workspace file with `+N / -M` line stats and actor attribution.
- **`AgentUnpushedCommitItem`** — Domain model describing an unpushed local Git commit (`shortHash`, `subject`, `addedLines`, `deletedLines`).
- **`WorkspaceCheckoutContext`** — Value type capturing repository kind, branch label, and `WorkspaceCheckoutIsolationMode` (`.directCheckout` vs `.isolatedSnapshot`).
- **`WorkspaceChangesScanning`** — Core service protocol scanning working-tree file diffs, unpushed commits, and security boundary warnings.
- **`SafeGitCommandRunning`** — Security-hardened Git process runner enforcing sterile environment variables and non-interactive flags.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-feature-agent-changes]], [[mod-feature-inspector]], [[mod-feature-workspace]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
