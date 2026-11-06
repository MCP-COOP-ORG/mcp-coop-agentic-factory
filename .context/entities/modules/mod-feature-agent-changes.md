---
id: "module:feature.agent-changes"
entityType: "Module"
title: "AgentChanges Inspector Diff Stream Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swiftui", "inspector", "changes", "agent-changes", "diff"]
source_files:
  - "agentic-factory/Domain/Models/AgentChangeModels.swift"
  - "agentic-factory/Domain/Models/AgentFileDiffModels.swift"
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
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.AgentChanges` (`module:feature.agent-changes`)

## Summary
Isolated feature powering the second Inspector tab (`Changes`). Displays live workspace file changes (`JSONL .fileChanged` + `WorkspaceChangesScanner`) grouped into collapsible borderless directory sections (`InspectorCollapsibleGroupView`, expanded by default, sorted alphabetically `A -> Z`) containing indented rows of changed files (`AgentChangedFileRowView`, also sorted alphabetically `A -> Z`) with `18pt` Xcode Source Control status badges (`A` / `M` / `D`), `.ext` warning-color suffix highlighting, conditional truncation tooltips (`AppTruncatedTextView`), isolated `Equatable` green (`+N`) / red (`-M`) line diff counters separated by `/`, and row selection readiness (`selectedFileID`, `onFileSelected`) for the upcoming center Diff Viewer popover.

## Architecture & Responsibilities
- **`AgentChangeModels` (`Domain/Models/AgentChangeModels.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`, `Codable`) domain models:
    - `AgentChangeKind` (`.added`, `.modified`, `.deleted`)
    - `AgentDiffLineStat` (`kind: .added | .deleted`, `count: Int`, `formattedText: "+N" | "-M"`)
    - `AgentDiffLineMetricsItem` (shared protocol providing `addedStat`, `deletedStat`, `showsDiffSeparator`, `formattedDiffSummary`)
    - `AgentChangedFileItem` (enforces invariants: `.added` has `deletedLines == 0`, `.deleted` has `addedLines == 0`, `.modified` has `+N/-M`; carries `actorTag: AgentActorTag` and `workspaceRootPath: String?` for Diff Viewer readiness)
    - `AgentChangeDirectoryGroup` (groups changed files under normalized workspace-relative `directoryPath`)
    - `AgentUnpushedCommitItem` (immutable unpushed Git commit record with `id`/`commitHash`, 7-char `shortHash`, `subject`, `addedLines`, `deletedLines`, `timestamp` — `AC-9`, `AC-10`)
- **`AgentChangesSortCriteria` (`Features/AgentChanges/Models/AgentChangesSortCriteria.swift`)**:
  - Adapts `AgentChangeKind` to `InspectorSortCriterion` (`All`, `New Files`, `Modified Files`, `Deleted Files`) using Xcode Source Control badges (`a.square.fill`, `m.square`, `d.square.fill`) and `AppPaletteSymbolView`.
- **`AgentChangesViewModel` (`Features/AgentChanges/ViewModels/AgentChangesViewModel.swift`)**:
  - `@Observable @MainActor` ViewModel delegating sort and scroll-fade state to `InspectorTabFeatureViewModel<AgentChangeKind>` via `InspectorTabViewModelDelegating`, and directory expansion state to `InspectorGroupExpansionState<String>`.
  - Starts with an honest empty runtime list (`makeDefaultSampleItems() -> []`), keeping `defaultSampleFiles()` strictly for `#Preview` and explicit unit test injection.
  - Deterministically sorts both directory groups and files within each group alphabetically (`localizedStandardCompare`, `A -> Z`), and exposes `selectedFileID: UUID?`, `onFileSelected: ((AgentChangedFileItem) -> Void)?`, `unpushedCommits: [AgentUnpushedCommitItem]`, `setUnpushedCommits(_:)`, and `replaceWithRuntimeChanges(_:unpushedCommits:)`.
- **`AgentChangesView`, `AgentChangedFileRowView`, `AgentDiffLineStatsPairView` & `AgentUnpushedCommitRowView` (`Features/AgentChanges/Views/` & `Components/`)**:
  - Reuses `InspectorTabScaffoldView` and `InspectorCollapsibleGroupView` (`systemImage: AppSymbols.folder`, `.truncationMode(.middle)`).
  - File rows render with `settingsSidebarGroupItemsLeadingIndent` (`8pt`), interactive selection highlight (`selectedFileID`), `18pt` Xcode `A` / `M` / `D` status badge, single-line filename with `.truncationMode(.tail)` and `.ext` highlighted in `theme.statusWarning`, and shared `AgentDiffLineStatsPairView` (`+N/-M`).
  - When `!viewModel.unpushedCommits.isEmpty`, renders a bottom `160pt` (`unpushedCommitsSectionHeight`) scrollable section under `AppDivider(.horizontal)` with subtitle `Unpushed Commits (N)` / `Незапушенные коммиты (N)` and `AgentUnpushedCommitRowView` rows (`AC-10`).
