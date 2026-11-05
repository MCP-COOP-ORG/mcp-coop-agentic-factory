---
id: "contract:workspace.agent-output-timeline"
entityType: "Contract"
title: "Interactive Event-Sourced Agent Output Timeline (50%↔80% User Turn Bubble, Hover Actions, Confirm Undo Checkpoint Rollback, Process Visual Map, Tool Accordions, Markdown Code Blocks, Prompt Anchor Rail & Lossless JSONL Replay) Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-05"
updated_at: "2026-11-05"
superseded_by: null
tags: ["macos", "swift", "swiftui", "agent-output", "chat", "timeline", "accordions", "undo", "checkpoint", "visual-map", "jsonl", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/ConversationMessageModels.swift"
  - "agentic-factory/Domain/Models/ConversationContentParser.swift"
  - "agentic-factory/Domain/Models/Runtime/AgentSessionEventModels.swift"
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Theme/Models/AppDesignTokens.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift"
  - "agentic-factory/Core/Components/AppRelativeTimeFormatter.swift"
  - "agentic-factory/Core/Components/AppAttachmentChipView.swift"
  - "agentic-factory/Core/Components/AgentProcessVisualMap.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentReActLoopRunner.swift"
  - "agentic-factory/Core/Runtime/Catalog/SessionCatalogService.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Features/AgentOutput/ViewModels/AgentOutputViewModel.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputUserTurnBubbleView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputConfirmUndoModalView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputProcessAccordionRowView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputTurnTimelineView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputPromptAnchorRailView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.coding-tools-react"
  - type: "DEPENDS_ON"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Interactive Event-Sourced Agent Output Timeline` (`contract:workspace.agent-output-timeline`)

> **MANDATORY SUBAGENT ORIENTATION**: Every subagent (`SA-1 .. SA-6`) working on this feature MUST read this entire SDD contract before editing any file so all layers (`Domain`, `Core`, `Features`, `Runtime`) adhere to the exact same type signatures, token names, and architectural invariants.

## 1. Purpose & Product Vision (2026 Agentic Chat Standard)
Transforms `Features.AgentOutput` from a flat text stream into an interactive, event-sourced 2026 agentic conversation timeline (modeled after Google Antigravity, Claude Code, Codex, and Cursor) while fixing two bugs (vertical scrollbar overlap and `> 256` character history truncation on app restart).

---

## 2. Acceptance Criteria (`AC-1 .. AC-10`)

* **`AC-1` (Right-Aligned Adaptive User Turn Bubble `50% ↔ 80%` & Attachment Chips)**:
  - User messages (`.user`) align to `.trailing` and size adaptively to content up to `outputUserBubbleCompactWidthRatio = 0.50` of the available output width.
  - Short prompts (`<= 4` lines) render without artificial stretching; long prompts (`> 4` lines or containing `>= 4` newlines / `> 220` chars) clamp to `outputUserBubbleCollapsedMaxLines = 4` lines in compact mode with a subtle bottom fade (`outputUserBubbleCollapsedFadeHeight = 28pt`).
  - Clicking a long user bubble toggles expansion smoothly (`AppAnimations.sidebarTransition`) to `outputUserBubbleExpandedWidthRatio = 0.80` width and full vertical height.
  - Any attached context files/images (`message.attachments: [AgentArtifactItem]`) render in a compact horizontal strip at the top of the user bubble using the shared `AppAttachmentChipView(item:onRemove: nil)`.

* **`AC-2` (Zero-Jump Hover Action Bar Below User Bubble)**:
  - Beneath each user bubble, a fixed-height slot (`outputUserHoverBarHeight = 20pt`) is aligned to the **bottom-trailing edge directly underneath the bubble** (`alignment: .trailing` within the bubble's column). It fades in on hover (`opacity` transition via `AppAnimations.hoverTransition`) so hovering never shifts messages vertically.
  - Contains 3 items left-to-right:
    1. Relative timestamp formatted via `AppRelativeTimeFormatter.format(from: message.timestamp)` (`just now`, `5m`, `2h`).
    2. Copy button (`AppSymbols.copy` -> switches to `AppSymbols.checkmark` when `viewModel.copiedMessageID == message.id`).
    3. Undo / Revert to Snapshot button (`AppSymbols.chatUndo` = `"arrow.uturn.backward"`).

* **`AC-3` (`Confirm Undo` Modal & Turn Checkpoint Rollback)**:
  - Clicking the Undo button on a user message opens `AgentOutputConfirmUndoModalView` bound to `viewModel.activeUndoConfirmation: ConversationUndoConfirmationState?`.
  - Modal displays:
    - Header `AppStrings.workspaceOutputUndoModalTitle` (`"Confirm Undo"`) + top-right close `×` button (`AppSymbols.close`).
    - Subtitle: if no files were modified from that turn onward (`!state.hasFileChangesFromTurnOnward`), shows `AppStrings.workspaceOutputUndoNoCodeChangesSubtitle` (*"This undo action will not make any code changes."*); otherwise shows `AppStrings.workspaceOutputUndoWithCodeChangesSubtitle` and enables the checkbox `[✓] Revert file changes` (`AppStrings.workspaceOutputUndoRevertFilesCheckbox`).
    - Bottom-right buttons: `Cancel` (`AppStrings.workspaceOutputUndoCancelButton`) and accent pill `Confirm ↵` (`AppStrings.workspaceOutputUndoConfirmButton`, `.keyboardShortcut(.defaultAction)`).
  - Confirming Undo:
    1. Truncates `AgentOutputViewModel.messages` from the selected user message onward (inclusive) and truncates `events-<agentCode>.jsonl` via `AgentKernel.rollbackToUserPrompt(eventID:actorTag:revertFileChanges:)`.
    2. Restores the undone user message's `text` and `attachments` into `PromptComposerViewModel` (`promptText` + `pendingAttachments`) so the user can edit and resend immediately.
    3. When `revertFileChanges == true`, restores files modified from that turn onward using per-turn file backups recorded in the session directory and refreshes `Inspector -> Changes / Artifacts / Logs`.

* **`AC-4` (Two-Level Agent Turn Timeline: External Hooks & `Working...` $\rightarrow$ `Worked for Xs ⌄`)**:
  - Only **external** `Global` / `Local` harness hooks (`.externalScript` in `AgentHookDescriptor` / `isExternalHook == true`) are surfaced in the chat timeline as compact expandable rows (`Hook SessionStart ›`, `Hook UserPromptSubmit ›`). Internal `builtInSwift` hooks (`builtin.hook.*`) are never shown in chat.
  - Each agent turn renders a parent collapsible execution group (`Working...` while `message.isStreaming && message.text.isEmpty` or steps are `.running`, transitioning to `Worked for Xs ⌄` upon completion).
  - The `Worked for Xs ⌄` group is **expanded by default** (`!viewModel.isWorkedGroupCollapsed(for: message.id)`), showing the compact 1-line rows of all steps inside the turn (`Thought for Xs`, tool calls). Clicking the `Worked for Xs` header toggles collapsing/expanding the step list.

* **`AC-5` (Icon-Driven Process Visual Map `AgentProcessVisualMap` & Default Fallback — `OCP`)**:
  - Instead of text tags, every process (`thinking`, `read_file`, `search_codebase`, `write_file`, `edit_file`, `run_command`, `externalHook`, `subagentSpawn`, and `.custom(String)`) is styled graphically via `AgentProcessVisualMap.descriptor(for: ConversationProcessKind) -> AgentProcessVisualDescriptor` in `Core/Components/AgentProcessVisualMap.swift`:
    - **Left icon (`leadingSymbol`)**: semantic SF Symbol of the tool/entity (`sparkles` for thinking, `doc.text.magnifyingglass` for `read_file`, `magnifyingglass` for `search_codebase`, `doc.badge.plus` for `write_file`, `pencil.line` for `edit_file`, `terminal` for `run_command`, `bolt.horizontal.fill` for external hook, `person.2.wave.2` for subagent, `gearshape.2` for fallback).
    - **Right process icon (`activitySymbol`)**: graphical icon of the operation (`magnifyingglass` for analysis/search/read, `pencil.and.outline` for file writes/edits, `terminal.fill` for command execution, `brain` for thinking, `bolt.shield` for hook, `bolt.horizontal.circle` for fallback) + live timer / duration (`AppRelativeTimeFormatter.formatDuration(milliseconds:)`).
    - **Default Fallback (`AgentProcessVisualMap.defaultFallback`)**: automatically styles any unknown/future tool or MCP command without changing any `View` code.

* **`AC-6` (Expandable Tool Accordions & `Inspector` Design-System Reuse)**:
  - Each step row (`AgentOutputProcessAccordionRowView`) inside `Worked for Xs` is collapsed to a single line by default (`height: 26pt`) and expands/collapses on click (`viewModel.toggleStepExpansion(step.id)`) to reveal `step.detailContent` inside a scrollable monospaced box (`maxHeight: 220pt`).
  - For file-mutation tools (`write_file`, `edit_file`), the right side displays `+N / -M` line stats using `step.diffStat: AgentDiffLineStat` (`theme.statusSuccess` / `theme.statusError`), and file rows attach `.inspectorFileRowContextMenu(filePath:onRevealInFinder:onCopyPath:)`.

* **`AC-7` (Structured Agent Markdown & Code Block Cards with Copy Button)**:
  - `ConversationContentParser.parseMarkdownBlocks(from:)` splits the agent's final text into `.textParagraph(id:text:)` and `.codeBlock(id:language:code:)`.
  - Code blocks render inside a styled card (`theme.surfaceSidebar`, `borderSubtle`) with a top bar showing the language name (`swift`, `bash`, `json`, or `code`) and a `Copy` icon button (`doc.on.doc` -> `checkmark`).

* **`AC-8` (Lossless Full-History Persistence & Incremental Turn Checkpointing — `0` Truncation Bug Fix)**:
  - `AgentKernel.submitUserPrompt` and `AgentKernel.recordAgentResponse` always store 100% of message text (`prompt` and `responseText`) inline in `events-<agentCode>.jsonl` (`blobReference: nil`, zero `256`-character preview truncation for messages). `SessionBlobStore` (`blobs/<sha256>.blob`) is used strictly for oversized tool outputs (`step.detailContent > 64 KB`).
  - `AgentReActLoopRunner` accumulates `stepText` across all `ReAct` iterations (including tool-calling steps) and incrementally checkpoints turn progress via `SessionEventStoring.upsertEvent(_:)` after every step, after every tool call, and every `512` characters during SSE streaming so app restarts at any moment restore the complete conversation without loss.
  - `AgentSessionEventPayload` persists turn steps (`.agentTurnTraceRecorded(steps:totalDurationMilliseconds:)`) and prompt attachments, while `ConversationContentParser.extractLegacyInlineSteps(from:)` also parses legacy `▸ [TOOL]` lines so both new and existing sessions replay 100% of their history and tool accordions without truncation.

* **`AC-9` (Left Dynamic Prompt Anchor Dot-Rail & Vertical Scrollbar Clearance — `0` Overlap Bug Fix)**:
  - `AgentOutputPromptAnchorRailView` renders along the **leading (left)** edge of `AgentOutputView` (away from the right-hand macOS scrollbar): one dot per user prompt in `viewModel.userPromptAnchors`, dynamically updating `viewModel.activeVisibleUserMessageID` as the user scrolls via `.onGeometryChange`, showing the prompt preview in `.help(...)` on hover, and scrolling smoothly to that prompt on click.
  - `ScrollView` content applies trailing padding `dimensions.workspace.outputScrollerClearance` (`28pt`) so the macOS vertical scrollbar never overlaps right-aligned user bubbles or accordion chevrons.

* **`AC-10` (Clean Architecture, `SRP` Zero God-Files & Zero Magic Tokens)**:
  - `Domain` imports only `Foundation`.
  - Every new file has a single responsibility (`< 240` lines).
  - 100% of metrics, symbols, localized strings (`en` & `ru`), and accessibility IDs live in centralized token catalogs.

---

## 3. Canonical Cross-Layer Type Signatures (Exact Contracts for `SA-1 .. SA-6`)

### 3.1. `Domain/Models/ConversationMessageModels.swift` & `ConversationContentParser.swift` (`SA-2`)
```swift
nonisolated public enum ConversationProcessKind: Sendable, Equatable, Hashable, Codable {
    case thinking
    case tool(AgentToolKind)
    case externalHook(AgentHookEventKind)
    case subagentSpawn
    case custom(String)
}

nonisolated public enum ConversationStepExecutionStatus: String, Sendable, Equatable, Hashable, Codable {
    case running
    case succeeded
    case warning
    case failed
}

nonisolated public struct ConversationAgentStepItem: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    public var kind: ConversationProcessKind
    public var title: String
    public var targetLabel: String?
    public var filePath: String?
    public var diffStat: AgentDiffLineStat?
    public var durationMilliseconds: Int?
    public var status: ConversationStepExecutionStatus
    public var detailContent: String?
    public var blobReference: SessionBlobReference?
}

nonisolated public enum ConversationMarkdownBlock: Identifiable, Sendable, Equatable, Hashable {
    case textParagraph(id: Int, text: String)
    case codeBlock(id: Int, language: String?, code: String)

    public var id: Int {
        switch self {
        case let .textParagraph(id, _), let .codeBlock(id, _, _):
            return id
        }
    }
}
```
And `ConversationMessage` preserves its existing `init(id:role:text:isStreaming:)` signature with default values for new properties:
```swift
public struct ConversationMessage: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let role: ConversationMessageRole
    public var text: String
    public var isStreaming: Bool
    public var timestamp: Date
    public var attachments: [AgentArtifactItem]
    public var externalHookSteps: [ConversationAgentStepItem]
    public var executionSteps: [ConversationAgentStepItem]
    public var totalWorkedDurationMilliseconds: Int?
    public var hasFileChangesInTurn: Bool
}
```

### 3.2. `Core/Components/` Shared Primitives (`SA-3`)
- `AppRelativeTimeFormatter`:
  - `@MainActor public static func format(from date: Date, relativeTo referenceDate: Date = Date()) -> String`
  - `nonisolated public static func formatDuration(milliseconds: Int) -> String`
- `AppAttachmentChipView`:
  - `public init(item: AgentArtifactItem, onRemove: (() -> Void)? = nil, onRevealInFinder: ((String) -> Void)? = nil, onCopyPath: ((String) -> Void)? = nil)`
- `AgentProcessVisualMap`:
  - `public struct AgentProcessVisualDescriptor: Sendable` (`leadingSymbol: String`, `activitySymbol: String`, `resolveAccentColor: @Sendable (any ThemePalette) -> Color`)
  - `public enum AgentProcessVisualMap` (`public static func descriptor(for kind: ConversationProcessKind) -> AgentProcessVisualDescriptor`, `public static let defaultFallback: AgentProcessVisualDescriptor`)
