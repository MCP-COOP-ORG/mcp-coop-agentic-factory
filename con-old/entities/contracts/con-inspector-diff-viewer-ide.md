---
id: "contract:inspector.diff-viewer-ide"
entityType: "Contract"
title: "Multi-File Diff Viewer & IDE"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-06"
updated_at: "2026-11-07"
superseded_by: null
tags: ["diff-viewer", "sttextview", "hunk-revert", "external-ide", "unified-diff"]
source_files: []
relations:
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.sandbox"
  - type: "DEPENDS_ON"
    target: "module:core.runtime"
  - type: "DEPENDS_ON"
    target: "module:feature.agent-changes"
  - type: "DEPENDS_ON"
    target: "module:feature.detail-settings"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Multi-File Diff Viewer & IDE (`contract:inspector.diff-viewer-ide`)

> Defines the centered multi-file diff viewer modal with TextKit 2 hunk rendering, expandable context ranges, selective or bulk file revert, and external IDE integration.

## 1. Scope & Architectural Invariants
- Coordinates the centered `AgentDiffViewerModalView` launched from `Inspector -> Changes`, rendering unified diff hunks and revert controls across all uncommitted working-tree files.
- Enforces `PathCanonicalizer` boundary checks on all single-file and bulk revert operations, using `git diff --unified=0` line numbers in Git workspaces and Anchored Myers Diff in non-Git snapshots.
- Persists user IDE preferences (`ExternalIDESelection`) in `AppProfileStore` and abstracts macOS app detection and launch behind `WorkspaceSystemIntegrating`.

## 2. Acceptance Criteria
- **`AC-1` (Centered Multi-File Diff Modal & Auto-Focus):** Clicking any working-tree row in `AgentChangesView` opens `AgentDiffViewerModalView` (`0.84` window scale) listing all uncommitted files (`A -> Z`), expanding and scrolling to `initialFocusedFileID` while loading other files on demand.
- **`AC-2` (Per-File Card Header & Actions):** Renders each `AgentDiffFileCardView` with a collapse chevron, status badge (`A`/`M`/`D`), middle-truncated path, `+N / -M` stats, `Open File in IDE` icon button, and `Revert File` button.
- **`AC-3` (`STTextView` Diff Hunk Viewport & Expandable Context):** Displays unified hunks (`±3` context lines) with a monospaced `old | new` line-number gutter, TextKit 2 `STTextView` code viewport, semantic green/red line highlights, and interactive `Expand N lines` bars (`AgentDiffCollapsedRange`).
- **`AC-4` (Global Modal Footer Actions):** Places `+ Add IDE` (routing to `Settings -> Appearance` when `externalIDE == nil`) or `Open in <IDE Name>` on the left, and destructive `Revert All Changes` on the right.
- **`AC-5` (Selective & Bulk Revert with Auto-Close):** Restores modified/deleted files and removes untracked added files within the workspace boundary, refreshing `Inspector -> Changes` and auto-closing the modal when no uncommitted files remain.
- **`AC-6` (External IDE Picker in `Settings -> Appearance`):** Adds an `External IDE` row in `AppearanceSettingsView` listing `None`, auto-detected installed IDEs (`KnownExternalIDE.allCases`), and `Choose Application…`, persisted in `AppProfileStore.externalIDE`.

## 3. Key Protocols & Domain Types
- **`AgentFileDiffDocument`** — Domain value type holding `AgentChangedFileItem`, unified `AgentDiffSegment` hunks/collapsed ranges, and in-place context expansion (`expandingCollapsedRange`).
- **`AgentDiffSegment` & `AgentDiffLine`** — Value types modeling `.hunk` line arrays (`.context`, `.added`, `.deleted` with old/new line numbers) and `.collapsed` line ranges.
- **`KnownExternalIDE` & `ExternalIDESelection`** — Domain catalog of supported macOS IDEs (*Xcode, Cursor, VS Code, Windsurf, Zed, Antigravity*) and persisted user selection.
- **`WorkspaceDiffProviding`** — Core runtime protocol loading per-file diff documents and executing boundary-validated single-file or full working-tree reverts.
- **`AgentDiffViewerViewModel`** — Main-actor state coordinator managing on-demand diff loading, hunk context expansion, file reverts, and IDE launch callbacks.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-feature-agent-changes]], [[mod-feature-detail-settings]], [[mod-app-shell]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
