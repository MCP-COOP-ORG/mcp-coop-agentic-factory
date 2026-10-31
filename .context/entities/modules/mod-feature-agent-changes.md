---
id: "module:feature.agent-changes"
entityType: "Module"
title: "AgentChanges Inspector Diff Stream Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-10-31"
superseded_by: null
tags: ["macos", "swiftui", "inspector", "changes", "agent-changes", "diff"]
source_files:
  - "agentic-factory/Domain/Models/AgentChangeModels.swift"
  - "agentic-factory/Features/AgentChanges/Models/AgentChangesSortCriteria.swift"
  - "agentic-factory/Features/AgentChanges/ViewModels/AgentChangesViewModel.swift"
  - "agentic-factory/Features/AgentChanges/Views/AgentChangesView.swift"
  - "agentic-factory/Features/AgentChanges/Components/AgentChangeDirectoryCardView.swift"
  - "agentic-factory/Features/AgentChanges/Components/AgentChangedFileRowView.swift"
relations:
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
Isolated feature powering the second Inspector tab (`Changes`). Displays agent-modified workspace files grouped into collapsible borderless directory sections (`AgentChangeDirectoryCardView`, expanded by default) containing indented rows of changed files (`AgentChangedFileRowView`) with `18pt` Xcode Source Control status badges (`A` / `M` / `D`), `.ext` warning-color suffix highlighting, conditional truncation tooltips (`AppTruncatedTextView`), and isolated `Equatable` green (`+N`) / red (`-M`) line diff counters separated by `/`.

## Architecture & Responsibilities
- **`AgentChangeModels` (`Domain/Models/AgentChangeModels.swift`)**:
  - Pure `Foundation` (`Sendable`, `Equatable`) domain models:
    - `AgentChangeKind` (`.added`, `.modified`, `.deleted`)
    - `AgentDiffLineStat` (`kind: .added | .deleted`, `count: Int`, `formattedText: "+N" | "-M"`)
    - `AgentChangedFileItem` (enforces invariants: `.added` has `deletedLines == 0`, `.deleted` has `addedLines == 0`, `.modified` has `+N/-M`)
    - `AgentChangeDirectoryGroup` (groups changed files under normalized workspace-relative `directoryPath`)
- **`AgentChangesSortCriteria` (`Features/AgentChanges/Models/AgentChangesSortCriteria.swift`)**:
  - Adapts `AgentChangeKind` to `InspectorSortCriterion` (`All`, `New Files`, `Modified Files`, `Deleted Files`) using Xcode Source Control badges (`a.square.fill`, `m.square`, `d.square.fill`) and `AppPaletteSymbolView`.
- **`AgentChangesViewModel` (`Features/AgentChanges/ViewModels/AgentChangesViewModel.swift`)**:
  - `@Observable @MainActor` ViewModel delegating sort and scroll-fade state to `InspectorTabFeatureViewModel<AgentChangeKind>` via `InspectorTabViewModelDelegating`.
  - Groups `filteredFiles` into `filteredGroups: [AgentChangeDirectoryGroup]`, keeps all directories expanded by default (`collapsedDirectoryPaths: Set<String> = []`), and seeds 10 realistic sample files across 4 workspace directories.
- **`AgentChangeDirectoryCardView` & `AgentChangedFileRowView` (`Features/AgentChanges/Components/`)**:
  - Directory header renders folder icon, workspace-relative path with `.truncationMode(.middle)` via `AppTruncatedTextView` (tooltip only when truncated), `textSecondary -> textPrimary` hover transition, and rotating chevron on the right.
  - File rows render with `settingsSidebarGroupItemsLeadingIndent` (`8pt`): `18pt` Xcode `A` / `M` / `D` status badge, single-line filename with `.truncationMode(.tail)` and `.ext` highlighted in `theme.statusWarning`, and two independent `EquatableView<AgentDiffLineStatView>` counters (`+N/-M`).
