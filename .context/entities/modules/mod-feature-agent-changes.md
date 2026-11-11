---
id: "module:feature.agent-changes"
entityType: "Module"
title: "Inspector Changes & Diff Viewer"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-11"
superseded_by: null
tags: ["inspector-changes", "diff-viewer", "sttextview", "unpushed-commits", "hunk-revert"]
source_files:
  - "agentic-factory/Features/AgentChanges/Models/AgentChangesSortCriteria.swift"
  - "agentic-factory/Features/AgentChanges/ViewModels/AgentChangesViewModel.swift"
  - "agentic-factory/Features/AgentChanges/Views/AgentChangesView.swift"
  - "agentic-factory/Features/AgentChanges/Components/AgentChangedFileRowView.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Models/AgentDiffTextViewThemeAdapter.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Components/AgentDiffCodeTextView.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/ViewModels/AgentDiffViewerViewModel.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Views/AgentDiffFileCardView.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Views/AgentDiffViewerModalView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:inspector.changes-worktree"
  - type: "IMPLEMENTS"
    target: "contract:inspector.diff-viewer-ide"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Inspector Changes & Diff Viewer (`module:feature.agent-changes`)

> Powers the Inspector `Changes` stream, unpushed commits panel, and native `STTextView` modal diff viewer with selective hunk revert and external IDE integration.

## 1. Architectural Responsibility
- Implements the isolated `Features` module for the second Inspector tab (`Changes`) and the 80%-scaled modal code diff viewer (`DiffViewer/`).
- Organizes live workspace file modifications into a compact hierarchical prefix tree (`Compact Folders`) sorted alphabetically (`A -> Z`), displaying `A`/`M`/`D` badges, `+N/-M` line counters, and unpushed Git commits without surfacing empty directories.
- Starts with `0` mock items in production runtime and bridges AppKit `STTextView` (TextKit 2) to render non-editable, selectable unified diffs with per-hunk revert.

## 2. Key Subsystems & Types
- **`AgentChangesViewModel` & `AgentChangesSortCriteria`** — `@MainActor @Observable` view model building `filteredDirectoryTree` (`AgentChangeDirectoryTreeNode`) and sorting branches and files alphabetically (`A -> Z`), paired with `A`/`M`/`D` sort criteria.
- **`AgentChangesView`, `AgentChangeDirectoryTreeNodeView` & `AgentChangedFileRowView`** — Recursively renders collapsible compact directory subtrees, file rows with Xcode source-control badges and `+N/-M` stats, and the bottom `Unpushed Commits (N)` list.
- **`AgentDiffViewerModalView` & `AgentDiffFileCardView`** — Modal sheet displaying collapsible per-file diff cards, scroll-to-selected-file targeting, hunk/file revert buttons, and external IDE launch controls.
- **`AgentDiffViewerViewModel`** — Coordinates unified diff loading (`WorkspaceFileDiffProviding`), hunk/file revert execution (`WorkspaceChangesReverting`), and external IDE opening.
- **`AgentDiffCodeTextView` & `AgentDiffTextViewThemeAdapter`** — `NSViewRepresentable` wrapper around `STTextView` with gutter line numbers, added/removed line background highlights, and live `ThemePalette` adaptation.

## 3. Graph Relations
- **Implements / Exposes:** [[con-inspector-changes-worktree]], [[con-inspector-diff-viewer-ide]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-components]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]
