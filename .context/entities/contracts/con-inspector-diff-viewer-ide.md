---
id: "contract:inspector.diff-viewer-ide"
entityType: "Contract"
title: "Centered Multi-File Diff Viewer Modal (Xcode 26 AI Style), STTextView Code Hunks, Selective/Bulk Revert & External IDE Integration Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-06"
updated_at: "2026-11-06"
superseded_by: null
tags: ["macos", "swift", "swiftui", "appkit", "sttextview", "inspector", "changes", "diff-viewer", "revert", "ide", "settings", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/ExternalIDEModels.swift"
  - "agentic-factory/Domain/Models/AgentFileDiffModels.swift"
  - "agentic-factory/Core/Persistence/AppProfileStore.swift"
  - "agentic-factory/Core/System/WorkspaceSystemService.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceFileDiffProvider.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceChangesRevertService.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Features/Settings/Views/AppearanceSettingsView.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Models/AgentDiffTextViewThemeAdapter.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Components/AgentDiffCodeTextView.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/ViewModels/AgentDiffViewerViewModel.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Views/AgentDiffFileCardView.swift"
  - "agentic-factory/Features/AgentChanges/DiffViewer/Views/AgentDiffViewerModalView.swift"
  - "agentic-factory/ContentView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.inspector-changes-worktree"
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

# Contract: Centered Multi-File Diff Viewer Modal, `STTextView` Hunks, Revert & External IDE (`contract:inspector.diff-viewer-ide`)

## 1. Purpose & Product Context
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-6`) and exact cross-module interfaces for the **Xcode 26 AI Assistant-style Multi-File Diff Viewer Modal** (`AgentDiffViewerModalView`), `STTextView`-backed code diff rendering with expandable context ranges, selective/global file revert (`Revert File` & `Revert All Changes`), and External IDE configuration in `Settings -> Appearance`.

Every agent working on any slice of this feature MUST read this specification to understand how `Domain`, `Core`, `Settings`, `AgentChanges`, and `ContentView` connect.

---

## 2. Acceptance Criteria (`AC-1 .. AC-6`)

### `AC-1` (Centered Multi-File Diff Modal & Unfiltered `A -> Z` Stream with Auto-Focus)
* Clicking any file row in the Working Tree section of `Inspector -> Changes` (`AgentChangesView`) opens a centered modal sheet/card (`AgentDiffViewerModalView`) scaled relative to the parent window (`diffViewerModalParentScale = 0.84`, min `720×520pt`), styled consistently with `SettingsModalView`.
* Inside the modal, a single vertical `ScrollView` + `ScrollViewReader` renders file diff cards (`AgentDiffFileCardView`) for **all** currently uncommitted working-tree files in alphabetical order (`A -> Z` by `relativePath`), **regardless** of which filter (`All / Added / Modified / Deleted`) is active in the `Inspector -> Changes` sort bar.
* The bottom `Unpushed Commits` section in `Inspector -> Changes` remains non-clickable and is never included in the modal.
* When the modal opens, **only the clicked file card (`initialFocusedFileID`) is expanded** and its diff document is loaded immediately (`loadDiffIfNeeded`), while all other file cards start collapsed as lightweight headers and load their diffs `on-demand` when expanded. `ScrollViewReader` automatically scrolls the clicked card to the top (`anchor: .top`).

### `AC-2` (Per-File Card Header, Collapse Disclosure & Per-File Actions)
* Each file card (`AgentDiffFileCardView`) in the stream has a header containing (from leading to trailing):
  1. Disclosure chevron button (`▼ / ▶`) toggling collapse/expansion of that file's diff body (managed via shared `InspectorGroupExpansionState<String>`, triggering on-demand diff loading when expanded).
  2. Xcode Source Control status badge (`A` / `M` / `D` via `fileItem.kind.styledStatusIcon`).
  3. Relative file path (`fileItem.relativePath`) rendered via `AppTruncatedTextView` with middle truncation and automatic tooltip.
  4. Shared `AgentDiffLineStatsPairView(item: fileItem)` (`+N / -M`).
  5. **Open File in IDE icon button** (`AppSymbols.openInExternalIDE`): visible/enabled when an External IDE is configured in `AppProfileStore.externalIDE`, opening this specific file URL (`workspaceRootURL.appendingPathComponent(fileItem.relativePath)`) in the configured IDE.
  6. **Revert File button** (`AppSymbols.revertChanges` + `AppStrings.diffViewerRevertFileButton`): reverts only this file's uncommitted modifications.

### `AC-3` (`STTextView` Diff Hunk Viewport, Line Numbers Left & Expandable Context)
* Inside each expanded file card, the diff body renders unified diff hunks (`±3` context lines around changes by default):
  * **Left side:** line numbers column (`old | new` monospaced gutter prefix) and **Right side:** code content with vertical/horizontal scrollability.
  * Code hunks are rendered via `AgentDiffCodeTextView` wrapping `STTextView` (TextKit 2) with selection enabled (`isSelectable = true`, `isEditable = false` in v1, ready for future inline comments/editing) and themed via `AgentDiffTextViewThemeAdapter`:
    * `.added` lines (`+`) have subtle green background tint (`statusSuccess.opacity(diffLineHighlightFillOpacity)`) and `statusSuccess` prefix/text accent.
    * `.deleted` lines (`-`) have subtle red background tint (`statusError.opacity(diffLineHighlightFillOpacity)`) and `statusError` prefix/text accent.
    * `.context` lines (` `) use `textSecondary`.
  * Unchanged code gaps between hunks (`> 3` lines) are represented by `AgentDiffCollapsedRange` and rendered as an interactive `Expand N lines` bar (`AppSymbols.expandDiffContext`). Clicking it expands the hidden lines in-place from `AgentFileDiffDocument` without re-running `git`.

### `AC-4` (Global Modal Footer: `Open in <IDE> / Add IDE` Left & `Revert All Changes` Right)
* The bottom bar of `AgentDiffViewerModalView` contains two global actions:
  * **Leading (Left):**
    * When `externalIDE == nil` in `AppProfileStore`: displays `+ Add IDE` (`AppStrings.diffViewerAddIDEButton`). Clicking it dismisses `AgentDiffViewerModalView` and immediately opens `SettingsModalView` on the `.appearance` section (`requestedSettingsSection = .appearance`, `showSettings = true`).
    * When `externalIDE != nil`: displays `Open in <IDE Name>` (`AppStrings.diffViewerOpenInIDEButton(ideName:)`). Clicking it opens the active workspace root directory in that IDE.
  * **Trailing (Right):**
    * Displays the destructive `Revert All Changes` button (`AppStrings.diffViewerRevertAllButton`), which reverts all uncommitted working-tree changes in the active workspace.

### `AC-5` (`Revert File` & `Revert All Changes` Execution & Auto-Close Behavior)
* **`Revert File`:**
  * Restores `.modified` and `.deleted` files to `HEAD` (or base snapshot/checkpoint in non-Git workspaces) and removes `.added` untracked files within the `PathCanonicalizer` boundary.
  * Immediately removes the file's card from `AgentDiffViewerViewModel.documents` and refreshes `Inspector -> Changes`.
  * If `documents` becomes empty after reverting the file, `AgentDiffViewerModalView` **automatically closes**.
* **`Revert All Changes`:**
  * Reverts all uncommitted working-tree files, refreshes `Inspector -> Changes` to clean state, and **immediately closes** `AgentDiffViewerModalView`.

### `AC-6` (External IDE Selection in `Settings -> Appearance`)
* `AppearanceSettingsView` adds a third `SettingsRowView(title: AppStrings.settingsExternalIDELabel)` below the Language picker (`AppDivider(.horizontal)`).
* The menu picker lists:
  * `None` (`AppStrings.settingsExternalIDENone`),
  * Auto-detected installed IDEs on macOS (`KnownExternalIDE.allCases`: *Xcode, Cursor, VS Code, Windsurf, Zed, Antigravity*) discovered via `WorkspaceSystemIntegrating.detectInstalledIDEs()`,
  * Any currently selected custom `.app` (if not in the preset list),
  * A `Divider()` and `Choose Application…` (`AppStrings.settingsExternalIDEChooseApp`) which opens `NSOpenPanel` (`UTType.application`) via `WorkspaceSystemIntegrating.pickExternalIDEApplication()`.
* The selection persists in `AppProfileStore.externalIDE` (`StorageKey.externalIDE = "app.profile.externalIDE"`).

---

## 3. Exact Shared Type & Token Signatures (Single Source of Truth for All Agents)

### 3.1. `Domain/Models/ExternalIDEModels.swift`
* `KnownExternalIDE: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable`
  * Cases: `.xcode`, `.cursor`, `.vsCode`, `.windsurf`, `.zed`, `.antigravity`
  * Properties: `id: String`, `bundleIdentifier: String`, `displayName: String`, `defaultApplicationPaths: [String]`
* `ExternalIDESelection: Sendable, Equatable, Hashable, Codable, Identifiable`
  * Properties: `public var id: String { applicationPath }`, `public let bundleIdentifier: String?`, `public let applicationPath: String`, `public let displayName: String`
  * `public init(bundleIdentifier: String? = nil, applicationPath: String, displayName: String)`

### 3.2. `Domain/Models/AgentFileDiffModels.swift`
* `AgentDiffLineKind: String, Sendable, Equatable, Hashable, Codable` (`.context`, `.added`, `.deleted`)
  * `prefixSymbol: String` (`" "`, `"+"`, `"-"`)
* `AgentDiffLine: Identifiable, Sendable, Equatable, Hashable, Codable`
  * `public let id: UUID`, `public let kind: AgentDiffLineKind`, `public let oldLineNumber: Int?`, `public let newLineNumber: Int?`, `public let text: String`
* `AgentDiffCollapsedRange: Identifiable, Sendable, Equatable, Hashable, Codable`
  * `public let id: UUID`, `public let startOldLine: Int`, `public let endOldLine: Int`, `public let startNewLine: Int`, `public let endNewLine: Int`
  * `public var hiddenLineCount: Int`
* `AgentDiffSegment: Identifiable, Sendable, Equatable, Hashable, Codable`
  * `case hunk(id: UUID, lines: [AgentDiffLine])`
  * `case collapsed(AgentDiffCollapsedRange)`
* `AgentFileDiffDocument: Identifiable, Sendable, Equatable, Hashable, Codable`
  * `public var id: UUID { fileItem.id }`
  * `public let fileItem: AgentChangedFileItem`
  * `public let segments: [AgentDiffSegment]`
  * `public let oldLines: [String]`
  * `public let newLines: [String]`
  * `public let isBinary: Bool`
  * `public static func computeLineDiffCounts(oldLines: [String], newLines: [String]) -> (added: Int, deleted: Int)`
  * `public static func build(for fileItem: AgentChangedFileItem, oldLines: [String], newLines: [String], knownRemovedOldLineNumbers: Set<Int>? = nil, knownInsertedNewLineNumbers: Set<Int>? = nil, isBinary: Bool = false, contextLines: Int = 3) -> AgentFileDiffDocument` (uses `git diff --unified=0` line numbers as Single Source of Truth in Git repositories, and `Anchored Myers Diff` for non-Git `Scratch`/`APFS` workspaces)
  * `public func expandingCollapsedRange(id rangeID: UUID, maxExpandLines: Int = 20) -> AgentFileDiffDocument`

### 3.3. `Core/Persistence/AppProfileStore.swift` & `Core/System/WorkspaceSystemService.swift`
* `AppProfileStoring`:
  * `var externalIDE: ExternalIDESelection? { get set }`
* `WorkspaceSystemIntegrating`:
  * `func detectInstalledIDEs() -> [ExternalIDESelection]`
  * `func pickExternalIDEApplication() -> ExternalIDESelection?`
  * `func openInExternalIDE(targetURL: URL, ide: ExternalIDESelection) -> Bool`
