//
//  AppStrings.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Единый реестр локализуемых строк, подсказок (Tooltips) и отображаемых заголовков (Zero Magic Strings)
//

import Foundation

/// Строго типизированные локализуемые строки и подсказки (Tooltips) интерфейса.
/// По умолчанию разрешает строки согласно системному языку macOS (`LanguageManager.shared.currentLanguage = .system`),
/// а при переключении языка в настройках реактивно обновляет весь интерфейс без перезапуска приложения.
@MainActor
public enum AppStrings {
    /// Непереводимое название бренда и заголовка окна приложения.
    nonisolated public static let appTitle = "MCP Coop: Agentic Factory"

    /// Универсальный плейсхолдер пустой группы/секции («…»).
    nonisolated public static let emptyGroupPlaceholder = "…"

    // MARK: Основная рабочая сцена (Workspace & Inspector)
    public static var workspaceTitle: String {
        LanguageManager.shared.localized(
            "workspace.title",
            defaultValue: "Workspace",
            comment: "Persistent title for the central Workspace column"
        )
    }

    public static var workspaceAgentsTitle: String {
        LanguageManager.shared.localized(
            "workspace.agents.title",
            defaultValue: "Agents",
            comment: "Compact header title for the Agents left panel in the top Workspace area"
        )
    }

    public static var workspaceOutputEmptyPlaceholder: String {
        LanguageManager.shared.localized(
            "workspace.output.emptyPlaceholder",
            defaultValue: "Agent output and conversation stream will appear here",
            comment: "Subtle placeholder shown in the borderless Workspace output area before any messages are sent"
        )
    }

    public static var workspacePromptPlaceholder: String {
        LanguageManager.shared.localized(
            "workspace.prompt.placeholder",
            defaultValue: "Ask anything, @ to mention, / for actions",
            comment: "Placeholder text inside the agent prompt composer in the bottom Workspace area"
        )
    }

    public static var workspacePromptVoiceTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.voiceTooltip",
            defaultValue: "Voice Input",
            comment: "Tooltip for the microphone voice input button in the Workspace prompt composer"
        )
    }

    public static var workspacePromptVoiceStopTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.voiceStopTooltip",
            defaultValue: "Stop Voice Input",
            comment: "Tooltip for stopping active voice recording in the Workspace prompt composer"
        )
    }

    public static var workspacePromptVoicePermissionDeniedTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.voicePermissionDeniedTooltip",
            defaultValue: "Microphone access denied — Click to open System Settings",
            comment: "Tooltip shown when microphone permission is denied, guiding user to open macOS System Settings"
        )
    }

    public static var workspacePromptSendTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.sendTooltip",
            defaultValue: "Send Message",
            comment: "Tooltip for the send prompt button in the Workspace prompt composer"
        )
    }

    public static var workspacePromptAddContextTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.addContext.tooltip",
            defaultValue: "Add Context",
            comment: "Tooltip and header for the + Add Context menu button in the Workspace prompt composer"
        )
    }

    public static var workspacePromptAddContextFilesTitle: String {
        LanguageManager.shared.localized(
            "workspace.prompt.addContext.files",
            defaultValue: "Files",
            comment: "Menu item in + Add Context to attach files to the prompt"
        )
    }

    public static var workspacePromptAddContextImagesTitle: String {
        LanguageManager.shared.localized(
            "workspace.prompt.addContext.images",
            defaultValue: "Images",
            comment: "Menu item in + Add Context to attach images to the prompt"
        )
    }

    public static var workspacePromptRemoveAttachmentTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.attachment.removeTooltip",
            defaultValue: "Remove Attachment",
            comment: "Tooltip for the x button on an attached file chip in the Workspace prompt composer"
        )
    }

    // MARK: - Workspace Bottom Input Mode Strings (Prompt ↔ Terminal Switcher)
    public static var workspaceInputModePromptTitle: String {
        LanguageManager.shared.localized(
            "workspace.inputMode.prompt.title",
            defaultValue: "Prompt",
            comment: "Title for the prompt input mode in the workspace bottom control bar"
        )
    }

    public static var workspaceInputModePromptTooltip: String {
        LanguageManager.shared.localized(
            "workspace.inputMode.prompt.tooltip",
            defaultValue: "Prompt Mode ⌘J",
            comment: "Tooltip for the prompt input mode tab"
        )
    }

    public static var workspaceInputModeTerminalTitle: String {
        LanguageManager.shared.localized(
            "workspace.inputMode.terminal.title",
            defaultValue: "Terminal",
            comment: "Title for the terminal input mode in the workspace bottom control bar"
        )
    }

    public static var workspaceInputModeTerminalTooltip: String {
        LanguageManager.shared.localized(
            "workspace.inputMode.terminal.tooltip",
            defaultValue: "Terminal Mode ⌘J",
            comment: "Tooltip for the terminal input mode tab"
        )
    }

    public static var workspaceInputModeToggleMenuTitle: String {
        LanguageManager.shared.localized(
            "workspace.inputMode.toggleMenu",
            defaultValue: "Toggle Prompt / Terminal",
            comment: "Menu item title to toggle between prompt and terminal bottom input modes"
        )
    }

    // MARK: - AgentOutput & Process Visual Map Strings
    nonisolated public static let durationMillisecondsSuffix = "ms"
    nonisolated public static let durationSecondsSuffix = "s"
    nonisolated public static let durationMinutesSuffix = "m"

    public static var workspaceOutputCopyTooltip: String {
        LanguageManager.shared.localized(
            "workspace.output.copyTooltip",
            defaultValue: "Copy message",
            comment: "Tooltip for copying user or agent message in Workspace output"
        )
    }

    public static var workspaceOutputCopiedTooltip: String {
        LanguageManager.shared.localized(
            "workspace.output.copiedTooltip",
            defaultValue: "Copied",
            comment: "Tooltip indicating message has been successfully copied"
        )
    }

    public static var workspaceOutputUndoTooltip: String {
        LanguageManager.shared.localized(
            "workspace.output.undoTooltip",
            defaultValue: "Undo to this point",
            comment: "Tooltip for the checkpoint rollback undo button on a prompt turn"
        )
    }

    public static var workspaceOutputExpandPromptTooltip: String {
        LanguageManager.shared.localized(
            "workspace.output.expandPromptTooltip",
            defaultValue: "Click to expand or collapse prompt",
            comment: "Tooltip for expanding or collapsing a long user prompt bubble"
        )
    }

    public static var workspaceOutputUndoModalTitle: String {
        LanguageManager.shared.localized(
            "workspace.output.undo.title",
            defaultValue: "Confirm Undo",
            comment: "Title of the undo checkpoint rollback confirmation modal"
        )
    }

    public static var workspaceOutputUndoNoCodeChangesSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.output.undo.noCodeChanges",
            defaultValue: "This undo action will not make any code changes.",
            comment: "Subtitle of undo modal when no file changes were made"
        )
    }

    public static var workspaceOutputUndoWithCodeChangesSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.output.undo.withCodeChanges",
            defaultValue: "This undo action will roll back the conversation from this prompt onward.",
            comment: "Subtitle of undo modal when file changes or conversation turns are rolled back"
        )
    }

    public static var workspaceOutputUndoRevertFilesCheckbox: String {
        LanguageManager.shared.localized(
            "workspace.output.undo.revertFiles",
            defaultValue: "Revert file changes",
            comment: "Checkbox title to revert file changes during undo rollback"
        )
    }

    public static var workspaceOutputUndoCancelButton: String {
        LanguageManager.shared.localized(
            "workspace.output.undo.cancel",
            defaultValue: "Cancel",
            comment: "Cancel button title in undo confirmation modal"
        )
    }

    public static var workspaceOutputUndoConfirmButton: String {
        LanguageManager.shared.localized(
            "workspace.output.undo.confirm",
            defaultValue: "Confirm",
            comment: "Confirm button title in undo confirmation modal"
        )
    }

    public static var workspaceOutputWorkingStatus: String {
        LanguageManager.shared.localized(
            "workspace.output.workingStatus",
            defaultValue: "Working...",
            comment: "Status indicator when agent is actively working"
        )
    }

    public static func workspaceOutputWorkedFor(_ duration: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.output.workedFor",
            defaultValue: "Worked for %@",
            comment: "Duration status showing total work time"
        )
        return String(format: format, duration)
    }

    public static func workspaceOutputThoughtFor(_ duration: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.output.thoughtFor",
            defaultValue: "Thought for %@",
            comment: "Duration status showing thinking time"
        )
        return String(format: format, duration)
    }

    public static func workspaceOutputHookTitle(_ name: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.output.hookTitle",
            defaultValue: "Hook %@",
            comment: "Title for external or builtin hook step"
        )
        return String(format: format, name)
    }

    public static var workspaceOutputToolReadVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.read",
            defaultValue: "Read",
            comment: "Tool execution verb for file reading"
        )
    }

    public static var workspaceOutputToolSearchVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.search",
            defaultValue: "Explored files",
            comment: "Tool execution verb for codebase search"
        )
    }

    public static var workspaceOutputToolWriteVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.write",
            defaultValue: "Wrote",
            comment: "Tool execution verb for file creation"
        )
    }

    public static var workspaceOutputToolEditVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.edit",
            defaultValue: "Edited",
            comment: "Tool execution verb for file editing"
        )
    }

    public static var workspaceOutputToolRunCommandVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.runCommand",
            defaultValue: "Ran command",
            comment: "Tool execution verb for command execution"
        )
    }

    public static var workspaceOutputToolSubagentVerb: String {
        LanguageManager.shared.localized(
            "workspace.output.tool.subagent",
            defaultValue: "Delegated to subagent",
            comment: "Tool execution verb for subagent delegation"
        )
    }

    public static func workspaceOutputToolFallbackVerb(_ name: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.output.tool.fallback",
            defaultValue: "Executed %@",
            comment: "Fallback tool execution verb"
        )
        return String(format: format, name)
    }

    public static var workspaceOutputCognitiveDecisionTitle: String {
        LanguageManager.shared.localized(
            "workspace.output.cognitive.decision",
            defaultValue: "Decision Arbitrator [DEC]",
            comment: "Display title for the cognitive decision arbitrator node"
        )
    }

    public static var workspaceOutputCognitiveExecutionTitle: String {
        LanguageManager.shared.localized(
            "workspace.output.cognitive.execution",
            defaultValue: "Code Executor [EXC]",
            comment: "Display title for the cognitive code execution node"
        )
    }

    public static var workspaceOutputCodeDefaultLanguage: String {
        LanguageManager.shared.localized(
            "workspace.output.code.defaultLanguage",
            defaultValue: "code",
            comment: "Default language label for code block header"
        )
    }

    public static var workspaceOutputCopyCodeTooltip: String {
        LanguageManager.shared.localized(
            "workspace.output.code.copyTooltip",
            defaultValue: "Copy code",
            comment: "Tooltip for copying code block content"
        )
    }

    // MARK: Универсальная информационная плитка (Info Tile Control Tooltips)
    public static var tilePinTooltip: String {
        LanguageManager.shared.localized(
            "tile.pin.tooltip",
            defaultValue: "Pin to Top",
            comment: "Tooltip for pinning a configurable info tile to the top of its list"
        )
    }

    public static var tileUnpinTooltip: String {
        LanguageManager.shared.localized(
            "tile.unpin.tooltip",
            defaultValue: "Unpin",
            comment: "Tooltip for unpinning a configurable info tile"
        )
    }

    public static var tilePinnedLockedTooltip: String {
        LanguageManager.shared.localized(
            "tile.pinnedLocked.tooltip",
            defaultValue: "Pinned (Always on Top)",
            comment: "Tooltip for a locked pinned tile such as the Main Agent [MA]"
        )
    }

    public static var tileAddTooltip: String {
        LanguageManager.shared.localized(
            "tile.add.tooltip",
            defaultValue: "Add",
            comment: "Tooltip for the top-right add (+) button on an info tile"
        )
    }

    public static var tileRemoveTooltip: String {
        LanguageManager.shared.localized(
            "tile.remove.tooltip",
            defaultValue: "Remove",
            comment: "Tooltip for the top-right checkmark button on an enabled harness info tile"
        )
    }

    public static var tileInfoTooltip: String {
        LanguageManager.shared.localized(
            "tile.info.tooltip",
            defaultValue: "Details",
            comment: "Tooltip for the bottom-right info (i) button on an info tile"
        )
    }

    public static var logsTitle: String {
        LanguageManager.shared.localized(
            "inspector.logs.title",
            defaultValue: "Logs",
            comment: "Title for the Logs tab in the Inspector column"
        )
    }

    public static var changesTitle: String {
        LanguageManager.shared.localized(
            "inspector.changes.title",
            defaultValue: "Changes",
            comment: "Title for the Changes tab in the Inspector column"
        )
    }

    public static var artifactsTitle: String {
        LanguageManager.shared.localized(
            "inspector.artifacts.title",
            defaultValue: "Artifacts",
            comment: "Title for the Artifacts tab in the Inspector column"
        )
    }

    // MARK: Сортировка и фильтрация вкладок Инспектора (Inspector Sort & Scope Bar)
    public static var inspectorSortAllTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.all.title",
            defaultValue: "All",
            comment: "Title for the leading All / Reset sort option in the Inspector sort bar"
        )
    }

    public static var inspectorSortAllTooltip: String {
        LanguageManager.shared.localized(
            "inspector.sort.all.tooltip",
            defaultValue: "Show All (Reset Sort)",
            comment: "Tooltip for the leading All / Reset button in the Inspector sort bar"
        )
    }

    public static var inspectorLogsSortSuccessTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.logs.success",
            defaultValue: "Success",
            comment: "Sort/filter criterion title for Success logs in the Logs inspector tab"
        )
    }

    public static var inspectorLogsSortInfoTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.logs.info",
            defaultValue: "Info",
            comment: "Sort/filter criterion title for Info logs in the Logs inspector tab"
        )
    }

    public static var inspectorLogsSortWarningTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.logs.warning",
            defaultValue: "Warnings",
            comment: "Sort/filter criterion title for Warning logs in the Logs inspector tab"
        )
    }

    public static var inspectorLogsSortErrorTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.logs.error",
            defaultValue: "Errors",
            comment: "Sort/filter criterion title for Error logs in the Logs inspector tab"
        )
    }

    // MARK: - Демонстрационные записи потока логов агента (AgentLogs Sample Stream)
    public static var agentLogsSampleSuccess: String {
        LanguageManager.shared.localized(
            "inspector.logs.sample.success",
            defaultValue: "Pipeline step verified: Clean Architecture boundaries and unit tests passed without issues",
            comment: "Sample success log message displayed in the AgentLogs inspector feature"
        )
    }

    public static var agentLogsSampleInfo: String {
        LanguageManager.shared.localized(
            "inspector.logs.sample.info",
            defaultValue: "Indexing project context graph and resolving active MCP server tool schemas",
            comment: "Sample info log message displayed in the AgentLogs inspector feature"
        )
    }

    public static var agentLogsSampleWarning: String {
        LanguageManager.shared.localized(
            "inspector.logs.sample.warning",
            defaultValue: "Token budget approaching threshold (82%) — compacting intermediate subagent context",
            comment: "Sample warning log message displayed in the AgentLogs inspector feature"
        )
    }

    public static var agentLogsSampleError: String {
        LanguageManager.shared.localized(
            "inspector.logs.sample.error",
            defaultValue: "API response stream timed out while awaiting tool execution acknowledgement from worker",
            comment: "Sample error log message displayed in the AgentLogs inspector feature"
        )
    }

    public static var inspectorChangesSortAddedTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.changes.added",
            defaultValue: "New Files",
            comment: "Sort/filter criterion title for Added/New files in the Changes inspector tab"
        )
    }

    public static var inspectorChangesSortModifiedTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.changes.modified",
            defaultValue: "Modified Files",
            comment: "Sort/filter criterion title for Modified files in the Changes inspector tab"
        )
    }

    public static var inspectorChangesSortDeletedTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.changes.deleted",
            defaultValue: "Deleted Files",
            comment: "Sort/filter criterion title for Deleted files in the Changes inspector tab"
        )
    }

    public static func inspectorChangesUnpushedCommitsHeader(count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "inspector.changes.unpushedCommits.header",
            defaultValue: "Unpushed Commits (%lld)",
            comment: "Section subtitle for the 160pt Unpushed Commits area at the bottom of the Changes inspector tab"
        )
        return String(format: format, Int64(count))
    }

    public static var inspectorChangesWorkingTreeClean: String {
        LanguageManager.shared.localized(
            "inspector.changes.workingTreeClean",
            defaultValue: "Working tree clean",
            comment: "Placeholder shown in the top area of Changes inspector tab when all changes are committed and unpushed commits are listed below"
        )
    }

    public static var inspectorChangesPushButtonTitle: String {
        LanguageManager.shared.localized(
            "inspector.changes.unpushed.pushButton.title",
            defaultValue: "Push",
            comment: "Title for the yellow Push button in the Unpushed Commits header of the Changes inspector tab"
        )
    }

    public static var inspectorChangesPushButtonTooltip: String {
        LanguageManager.shared.localized(
            "inspector.changes.unpushed.pushButton.tooltip",
            defaultValue: "Push commits to remote repository",
            comment: "Tooltip for the Push button in the Unpushed Commits section of the Changes inspector tab"
        )
    }

    // MARK: Модальный просмотрщик изменений диффа (Diff Viewer Modal & Cards — AC-1..6)
    public static func diffViewerModalTitle(count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "diffViewer.modal.title",
            defaultValue: "Review Changes (%lld)",
            comment: "Header title for the multi-file Diff Viewer modal showing count of changed files"
        )
        return String(format: format, Int64(count))
    }

    public static var diffViewerCloseTooltip: String {
        LanguageManager.shared.localized(
            "diffViewer.close.tooltip",
            defaultValue: "Close Diff Viewer",
            comment: "Tooltip for the close button in Diff Viewer modal"
        )
    }

    public static var diffViewerAddIDEButton: String {
        LanguageManager.shared.localized(
            "diffViewer.footer.addIDEButton",
            defaultValue: "Add IDE",
            comment: "Button title in Diff Viewer footer when no external IDE is configured"
        )
    }

    public static var diffViewerAddIDETooltip: String {
        LanguageManager.shared.localized(
            "diffViewer.footer.addIDETooltip",
            defaultValue: "Configure an external IDE in Appearance Settings",
            comment: "Tooltip for Add IDE button in Diff Viewer footer"
        )
    }

    public static func diffViewerOpenInIDEButton(ideName: String) -> String {
        let format = LanguageManager.shared.localized(
            "diffViewer.footer.openInIDEButton",
            defaultValue: "Open in %@",
            comment: "Button title in Diff Viewer footer to open workspace in configured IDE"
        )
        return String(format: format, ideName)
    }

    public static func diffViewerOpenProjectInIDETooltip(ideName: String) -> String {
        let format = LanguageManager.shared.localized(
            "diffViewer.footer.openInIDETooltip",
            defaultValue: "Open workspace in %@",
            comment: "Tooltip for open in IDE button in Diff Viewer footer"
        )
        return String(format: format, ideName)
    }

    public static func diffViewerOpenFileInIDETooltip(ideName: String) -> String {
        let format = LanguageManager.shared.localized(
            "diffViewer.card.openFileInIDETooltip",
            defaultValue: "Open file in %@",
            comment: "Tooltip for Open File in IDE button in diff file card header"
        )
        return String(format: format, ideName)
    }

    public static var diffViewerRevertFileButton: String {
        LanguageManager.shared.localized(
            "diffViewer.card.revertButton",
            defaultValue: "Revert",
            comment: "Title for revert button in diff file card header"
        )
    }

    public static var diffViewerRevertFileTooltip: String {
        LanguageManager.shared.localized(
            "diffViewer.card.revertTooltip",
            defaultValue: "Revert changes in this file",
            comment: "Tooltip for revert button in diff file card header"
        )
    }

    public static var diffViewerRevertAllButton: String {
        LanguageManager.shared.localized(
            "diffViewer.footer.revertAllButton",
            defaultValue: "Revert All Changes",
            comment: "Title for destructive revert all changes button in Diff Viewer footer"
        )
    }

    public static var diffViewerRevertAllTooltip: String {
        LanguageManager.shared.localized(
            "diffViewer.footer.revertAllTooltip",
            defaultValue: "Revert all uncommitted changes in the workspace",
            comment: "Tooltip for revert all changes button in Diff Viewer footer"
        )
    }

    public static func diffViewerExpandLinesButton(count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "diffViewer.card.expandLinesButton",
            defaultValue: "Expand %lld hidden lines",
            comment: "Title for the expand hidden lines button in diff card hunk gap"
        )
        return String(format: format, Int64(count))
    }

    public static var diffViewerBinaryFilePlaceholder: String {
        LanguageManager.shared.localized(
            "diffViewer.card.binaryPlaceholder",
            defaultValue: "Binary file changed",
            comment: "Placeholder message in diff card when a changed file is binary"
        )
    }

    public static var diffViewerEmptyFilePlaceholder: String {
        LanguageManager.shared.localized(
            "diffViewer.card.emptyPlaceholder",
            defaultValue: "Empty file",
            comment: "Placeholder message in diff card when a changed file is empty"
        )
    }

    public static var inspectorArtifactsSortPlanTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.artifacts.plan",
            defaultValue: "Plans",
            comment: "Sort/filter criterion title for Implementation Plans in the Artifacts inspector tab"
        )
    }

    public static var inspectorArtifactsSortWalkthroughTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.artifacts.walkthrough",
            defaultValue: "Walkthroughs",
            comment: "Sort/filter criterion title for Walkthrough verification reports in the Artifacts inspector tab"
        )
    }

    public static var inspectorArtifactsSortImageTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.artifacts.image",
            defaultValue: "Images",
            comment: "Sort/filter criterion title for Images and screenshots in the Artifacts inspector tab"
        )
    }

    public static var inspectorArtifactsSortAttachmentTitle: String {
        LanguageManager.shared.localized(
            "inspector.sort.artifacts.attachment",
            defaultValue: "Attached Files",
            comment: "Sort/filter criterion title for Attached files in the Artifacts inspector tab"
        )
    }

    // MARK: Вкладки и колонки верхней секции рабочей области (Workspace Top Tabs & Columns)
    /// Технические названия вкладок верхней секции рабочей области (единые на всех языках).
    nonisolated public static let workspaceTabPipeline = "Pipeline"
    nonisolated public static let workspaceTabHarness = "Harness"
    nonisolated public static let workspaceTabContext = "Context"
    nonisolated public static let workspaceTabTelemetry = "Telemetry"

    /// Непереводимые технические названия подзаголовков колонок в `Pipeline`, `Harness`, `Context` и `Telemetry` (единые на всех языках).
    nonisolated public static let workspaceColumnHooks = "Hooks"
    nonisolated public static let workspaceColumnMCP = "MCP"
    nonisolated public static let workspaceColumnModels = "Models"
    nonisolated public static let workspaceColumnRulesAndSkills = "Rules / Skills"
    nonisolated public static let workspaceColumnContext = "Context"
    nonisolated public static let workspaceColumnTelemetry = "Telemetry"

    // MARK: Телеметрия расхода токенов и плашки сессии (Token Telemetry & Summary Tiles)
    nonisolated public static let telemetrySessionSummaryTitle = "Session Summary"
    nonisolated public static let telemetryTagInputLabel = "In"
    nonisolated public static let telemetryTagCachedLabel = "Cached"
    nonisolated public static let telemetryTagOutputLabel = "Out"
    nonisolated public static let telemetryTagTurnsLabel = "Turns"
    nonisolated public static let telemetryTagStepsLabel = "Steps"
    nonisolated public static let telemetryTagModelLabel = "Model"
    nonisolated public static let telemetrySavedLocallyPrefixEN = "Saved Locally (Contours #2–#5): "
    nonisolated public static let telemetrySavedLocallyPrefixRU = "Локально сэкономлено (Контуры #2–#5): "

    public static var telemetrySavedLocallyPrefix: String {
        LanguageManager.shared.localized(
            "telemetry.savedLocally.prefix",
            defaultValue: telemetrySavedLocallyPrefixEN,
            comment: "Prefix for the single summary line of locally saved tokens across Contours #2–#5 in the Telemetry tile passport and Cached chip details"
        )
    }

    nonisolated public static func resolvedTelemetrySavedLocallyPrefix() -> String {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                telemetrySavedLocallyPrefix
            }
        }
        return telemetrySavedLocallyPrefixEN
    }

    // MARK: Модули моделей пайплайна и поповер выбора ([THK] / [DEC] / [EXC] — AC-1, AC-4)
    public static var workspaceModelNotConnectedTitle: String {
        LanguageManager.shared.localized(
            "workspace.models.notConnected",
            defaultValue: "Not Connected",
            comment: "Display title on a model module tile when no active model is assigned"
        )
    }

    public static var workspaceModelModuleThinkingTitle: String {
        LanguageManager.shared.localized(
            "workspace.models.module.thinking",
            defaultValue: "Thinking",
            comment: "Title for the [THK] Thinking module"
        )
    }

    public static var workspaceModelModuleDecisionTitle: String {
        LanguageManager.shared.localized(
            "workspace.models.module.decision",
            defaultValue: "Decision",
            comment: "Title for the [DEC] Decision module"
        )
    }

    public static var workspaceModelModuleExecutionTitle: String {
        LanguageManager.shared.localized(
            "workspace.models.module.execution",
            defaultValue: "Execution",
            comment: "Title for the [EXC] Execution module"
        )
    }

    public static var workspaceModelPopoverSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.models.popover.subtitle",
            defaultValue: "Select active models for this module (top model is primary, others act as fallback).",
            comment: "Subtitle in the model module selection popover explaining primary and fallback logic"
        )
    }

    public static var workspaceModelPopoverAddModelButton: String {
        LanguageManager.shared.localized(
            "workspace.models.popover.addModelButton",
            defaultValue: "Add Model in Settings…",
            comment: "Button in the model module selection popover to open Settings -> Models"
        )
    }

    public static var workspaceModelTagLabel: String {
        LanguageManager.shared.localized(
            "workspace.models.tagLabel",
            defaultValue: "Models",
            comment: "Label for the models tag chip on a model module tile"
        )
    }

    public static var workspaceModelPrimarySuffix: String {
        LanguageManager.shared.localized(
            "workspace.models.primarySuffix",
            defaultValue: "Primary",
            comment: "Suffix badge or tooltip for the primary model in a module chain"
        )
    }

    public static var workspaceModelFallbackSuffix: String {
        LanguageManager.shared.localized(
            "workspace.models.fallbackSuffix",
            defaultValue: "Fallback",
            comment: "Suffix badge or tooltip for fallback models in a module chain"
        )
    }

    // MARK: Верхняя панель действий сайдбара (Sidebar Actions)
    public static var newConversationTitle: String {
        LanguageManager.shared.localized(
            "sidebar.newConversation.title",
            defaultValue: "New Conversation",
            comment: "Title for the New Conversation primary action button in the sidebar"
        )
    }

    public static var newConversationTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.newConversation.tooltip",
            defaultValue: "New Conversation ⌘N",
            comment: "Tooltip for creating a new conversation with keyboard shortcut"
        )
    }

    public static var searchPlaceholder: String {
        LanguageManager.shared.localized(
            "sidebar.search.placeholder",
            defaultValue: "Search",
            comment: "Placeholder text inside the sidebar search text field"
        )
    }

    public static var searchTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.search.tooltip",
            defaultValue: "Search Conversations ⌘F",
            comment: "Tooltip for focusing the search bar in the sidebar"
        )
    }

    public static var clearSearchTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.search.clearTooltip",
            defaultValue: "Clear Search",
            comment: "Tooltip for the clear search text button inside the sidebar search bar"
        )
    }

    // MARK: Управление боковой панелью в тулбаре (Toolbar Tooltips)
    public static var expandSidebarTooltip: String {
        LanguageManager.shared.localized(
            "toolbar.expandSidebar.tooltip",
            defaultValue: "Expand Sidebar ⌘⌃S",
            comment: "Tooltip for expanding the sidebar from compact mini-rail mode"
        )
    }

    public static var collapseSidebarTooltip: String {
        LanguageManager.shared.localized(
            "toolbar.collapseSidebar.tooltip",
            defaultValue: "Collapse Sidebar ⌘⌃S",
            comment: "Tooltip for collapsing the sidebar into compact mini-rail mode"
        )
    }

    public static var moveSidebarToLeftTooltip: String {
        LanguageManager.shared.localized(
            "toolbar.moveSidebarLeft.tooltip",
            defaultValue: "Move Sidebar to Left ⌘⇧S",
            comment: "Tooltip for moving the sidebar to the leading (left) edge of the window"
        )
    }

    public static var moveSidebarToRightTooltip: String {
        LanguageManager.shared.localized(
            "toolbar.moveSidebarRight.tooltip",
            defaultValue: "Move Sidebar to Right ⌘⇧S",
            comment: "Tooltip for moving the sidebar to the trailing (right) edge of the window"
        )
    }

    // MARK: Секции сайдбара (Sections)
    public static var projectsSectionTitle: String {
        LanguageManager.shared.localized(
            "sidebar.section.projects.title",
            defaultValue: "Projects",
            comment: "Title of the Projects section in the sidebar and settings"
        )
    }

    public static var conversationsSectionTitle: String {
        LanguageManager.shared.localized(
            "sidebar.section.conversations.title",
            defaultValue: "Conversations",
            comment: "Title of the Conversations section in the sidebar and settings"
        )
    }

    public static var filterProjectsTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.projects.filterTooltip",
            defaultValue: "Filter Projects ⌘⇧F",
            comment: "Tooltip for the Filter Projects button in the Projects section header"
        )
    }

    public static var newProjectTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.projects.newTooltip",
            defaultValue: "New Project ⌘⇧N",
            comment: "Tooltip for the New Project button in the Projects section header"
        )
    }

    public static var sidebarProjectEmptyConversations: String {
        LanguageManager.shared.localized(
            "sidebar.projects.emptyConversations",
            defaultValue: "No conversations yet",
            comment: "Muted placeholder shown inside an expanded project folder when it has no conversations"
        )
    }

    public static var sidebarFilterSortByRecent: String {
        LanguageManager.shared.localized(
            "sidebar.filter.sortByRecent",
            defaultValue: "Sort by Recent",
            comment: "Menu option in the Projects filter menu to sort projects by recent activity"
        )
    }

    public static var sidebarFilterSortByName: String {
        LanguageManager.shared.localized(
            "sidebar.filter.sortByName",
            defaultValue: "Sort by Name",
            comment: "Menu option in the Projects filter menu to sort projects alphabetically by name"
        )
    }

    public static var sidebarFilterShowArchived: String {
        LanguageManager.shared.localized(
            "sidebar.filter.showArchived",
            defaultValue: "Show Archived",
            comment: "Toggle option in the Projects filter menu to show or hide archived conversations"
        )
    }

    public static var sidebarArchivedFolderBaseTitle: String {
        LanguageManager.shared.localized(
            "sidebar.archived.folderTitle",
            defaultValue: "Archived",
            comment: "Title of the collapsible Archived conversations folder in the sidebar"
        )
    }

    public static func sidebarArchivedFolderTitle(count: Int) -> String {
        "\(sidebarArchivedFolderBaseTitle) (\(count))"
    }

    // MARK: Контекстное меню и быстрые действия папки проекта (Sidebar Project Actions)
    public static var sidebarProjectNewConversationTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.project.newConversationTooltip",
            defaultValue: "New Conversation in Project",
            comment: "Tooltip for the + button on a hovered project row in the sidebar"
        )
    }

    public static var sidebarProjectMoreActionsTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.project.moreActionsTooltip",
            defaultValue: "Project Actions",
            comment: "Tooltip for the more actions (...) button on a hovered project row"
        )
    }

    public static var sidebarProjectCopyName: String {
        LanguageManager.shared.localized(
            "sidebar.project.copyName",
            defaultValue: "Copy Project Name",
            comment: "Context menu action to copy the project folder name"
        )
    }

    public static var sidebarProjectCopyPath: String {
        LanguageManager.shared.localized(
            "sidebar.project.copyPath",
            defaultValue: "Copy Project Path",
            comment: "Context menu action to copy the full canonical project folder path"
        )
    }

    public static var sidebarProjectSettings: String {
        LanguageManager.shared.localized(
            "sidebar.project.settings",
            defaultValue: "Project Settings",
            comment: "Context menu action to open Settings for the selected project"
        )
    }

    public static var sidebarProjectRevealInFinder: String {
        LanguageManager.shared.localized(
            "sidebar.project.revealInFinder",
            defaultValue: "Reveal in Finder",
            comment: "Context menu action to reveal the project folder in macOS Finder"
        )
    }

    public static var sidebarProjectDelete: String {
        LanguageManager.shared.localized(
            "sidebar.project.delete",
            defaultValue: "Delete Project",
            comment: "Context menu action to remove the project from the sidebar list"
        )
    }

    // MARK: Контекстное меню и быстрые действия разговора (Sidebar Conversation Actions)
    public static var sidebarConversationMoreActionsTooltip: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.moreActionsTooltip",
            defaultValue: "Conversation Actions",
            comment: "Tooltip for the more actions (...) button on a hovered conversation row"
        )
    }

    public static var sidebarConversationRename: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.rename",
            defaultValue: "Rename",
            comment: "Context menu action to rename a conversation"
        )
    }

    public static var sidebarConversationPin: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.pin",
            defaultValue: "Pin",
            comment: "Context menu action and tooltip to pin a conversation"
        )
    }

    public static var sidebarConversationUnpin: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.unpin",
            defaultValue: "Unpin",
            comment: "Context menu action and tooltip to unpin a conversation"
        )
    }

    public static var sidebarConversationMarkUnread: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.markUnread",
            defaultValue: "Mark Unread",
            comment: "Context menu action to mark a conversation as unread"
        )
    }

    public static var sidebarConversationMarkRead: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.markRead",
            defaultValue: "Mark Read",
            comment: "Context menu action to mark an unread conversation as read"
        )
    }

    public static var sidebarConversationCopyMenu: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.copyMenu",
            defaultValue: "Copy",
            comment: "Submenu title for copying conversation attributes"
        )
    }

    public static var sidebarConversationCopyName: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.copyName",
            defaultValue: "Conversation Name",
            comment: "Submenu action to copy the conversation title"
        )
    }

    public static var sidebarConversationCopyID: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.copyID",
            defaultValue: "Conversation ID",
            comment: "Submenu action to copy the conversation UUID"
        )
    }

    public static var sidebarConversationCopyProjectName: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.copyProjectName",
            defaultValue: "Project Name",
            comment: "Submenu action to copy the associated project name"
        )
    }

    public static var sidebarConversationMoveToProjectMenu: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.moveToProjectMenu",
            defaultValue: "Move to Project",
            comment: "Submenu title to promote a standalone Scratch conversation into a connected project folder"
        )
    }

    public static var sidebarConversationArchive: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.archive",
            defaultValue: "Archive",
            comment: "Context menu action and tooltip to archive a conversation"
        )
    }

    public static var sidebarConversationUnarchive: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.unarchive",
            defaultValue: "Unarchive",
            comment: "Context menu action and tooltip to unarchive a conversation"
        )
    }

    public static var sidebarConversationDelete: String {
        LanguageManager.shared.localized(
            "sidebar.conversation.delete",
            defaultValue: "Delete",
            comment: "Context menu action to permanently delete a conversation"
        )
    }

    // MARK: Компактные метки относительного времени (Sidebar Relative Time)
    public static var sidebarTimeJustNow: String {
        LanguageManager.shared.localized(
            "sidebar.time.now",
            defaultValue: "now",
            comment: "Compact relative time label for less than 1 minute ago"
        )
    }

    nonisolated public static let sidebarTimeMinutesSuffix = "m"
    nonisolated public static let sidebarTimeHoursSuffix = "h"
    nonisolated public static let sidebarTimeDaysSuffix = "d"
    nonisolated public static let sidebarTimeWeeksSuffix = "w"

    // MARK: Настройки (Settings)
    public static var settingsTitle: String {
        LanguageManager.shared.localized(
            "settings.title",
            defaultValue: "Settings",
            comment: "Title of the settings button and settings modal window"
        )
    }

    public static var settingsTooltip: String {
        LanguageManager.shared.localized(
            "settings.tooltip",
            defaultValue: "Settings ⌘,",
            comment: "Tooltip for the settings button in the sidebar footer"
        )
    }

    public static var closeModalTooltip: String {
        LanguageManager.shared.localized(
            "settings.closeTooltip",
            defaultValue: "Close Esc",
            comment: "Tooltip for the button that closes the settings modal window"
        )
    }

    public static var settingsNotInProjectGroupTitle: String {
        LanguageManager.shared.localized(
            "settings.group.notInProject.title",
            defaultValue: "Not in Project",
            comment: "Header title for the Not in Project subgroup in the settings sidebar"
        )
    }

    // MARK: Раздел настроек «General» (Settings -> General)
    public static var settingsGeneralTitle: String {
        LanguageManager.shared.localized(
            "settings.general.title",
            defaultValue: "General",
            comment: "Title for the General settings section in sidebar and page header"
        )
    }

    public static var settingsGeneralSubtitle: String {
        LanguageManager.shared.localized(
            "settings.general.subtitle",
            defaultValue: "Configure agent execution, queued message delivery, and permissions.",
            comment: "Subtitle description on the General settings page"
        )
    }

    // MARK: Раздел настроек «Appearance» (Settings -> Appearance)
    public static var settingsAppearanceTitle: String {
        LanguageManager.shared.localized(
            "settings.appearance.title",
            defaultValue: "Appearance",
            comment: "Title for the Appearance settings section in sidebar and page header"
        )
    }

    public static var settingsAppearanceSubtitle: String {
        LanguageManager.shared.localized(
            "settings.appearance.subtitle",
            defaultValue: "Configure the agent's visual theme and display preferences.",
            comment: "Subtitle description on the Appearance settings page"
        )
    }

    public static var settingsThemeLabel: String {
        LanguageManager.shared.localized(
            "settings.appearance.themeLabel",
            defaultValue: "Theme",
            comment: "Label for the visual theme row in Appearance settings"
        )
    }

    public static var settingsLanguageLabel: String {
        LanguageManager.shared.localized(
            "settings.appearance.languageLabel",
            defaultValue: "Language",
            comment: "Label for the interface language dropdown row in Appearance settings"
        )
    }

    public static var settingsExternalIDELabel: String {
        LanguageManager.shared.localized(
            "settings.appearance.externalIDE.label",
            defaultValue: "External IDE",
            comment: "Label for the External IDE dropdown row in Appearance settings"
        )
    }

    public static var settingsExternalIDENone: String {
        LanguageManager.shared.localized(
            "settings.appearance.externalIDE.none",
            defaultValue: "None",
            comment: "Option when no external IDE is selected in Appearance settings"
        )
    }

    public static var settingsExternalIDEChooseApp: String {
        LanguageManager.shared.localized(
            "settings.appearance.externalIDE.chooseApp",
            defaultValue: "Choose Application…",
            comment: "Menu item to pick custom application from disk in Appearance settings"
        )
    }

    // MARK: Раздел настроек «Conversations» (Settings -> Not in Project -> Conversations)
    public static var settingsConversationsSubtitle: String {
        LanguageManager.shared.localized(
            "settings.conversations.subtitle",
            defaultValue: "Configure standalone conversation defaults and history retention.",
            comment: "Subtitle description on the standalone Conversations settings page"
        )
    }

    public static var settingsProjectSubtitle: String {
        LanguageManager.shared.localized(
            "settings.project.subtitle",
            defaultValue: "Configure workspace capabilities, sandbox boundaries, and project rules.",
            comment: "Subtitle description on a connected project's settings page"
        )
    }

    // MARK: Названия тем оформления (Localized Theme Titles)
    public static var themeSystemTitle: String {
        LanguageManager.shared.localized(
            "theme.system.title",
            defaultValue: "System Auto",
            comment: "Display name for the System Auto theme mode"
        )
    }

    public static var themeWarmGraphiteTitle: String {
        LanguageManager.shared.localized(
            "theme.warmGraphite.title",
            defaultValue: "Warm Graphite (Dark)",
            comment: "Full display name for the Warm Graphite (Dark) theme option"
        )
    }

    public static var themeWarmGraphiteDisplayName: String {
        LanguageManager.shared.localized(
            "theme.warmGraphite.displayName",
            defaultValue: "Warm Graphite",
            comment: "Short display name for the Warm Graphite theme palette"
        )
    }

    public static var themeLightTitle: String {
        LanguageManager.shared.localized(
            "theme.light.title",
            defaultValue: "Light Minimal",
            comment: "Display name for the Light Minimal theme"
        )
    }

    // MARK: Раздел настроек «Models» (Settings -> Models — AC-3)
    public static var settingsModelsTitle: String {
        LanguageManager.shared.localized(
            "settings.models.title",
            defaultValue: "Models",
            comment: "Title for the Models settings section in sidebar and page header"
        )
    }

    public static var settingsModelsSubtitle: String {
        LanguageManager.shared.localized(
            "settings.models.subtitle",
            defaultValue: "Manage LLM providers, API keys, default model, and module recommendations.",
            comment: "Subtitle for the Models settings section"
        )
    }

    public static var settingsModelsEngineeringModeSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.models.engineeringMode.sectionTitle",
            defaultValue: "Engineering Mode",
            comment: "Section header for runtime engineering mode switcher in Models settings"
        )
    }

    public static var settingsModelsEngineeringModeFieldLabel: String {
        LanguageManager.shared.localized(
            "settings.models.engineeringMode.fieldLabel",
            defaultValue: "Runtime Architecture",
            comment: "Field label for runtime architecture picker in Models settings"
        )
    }

    public static var settingsModelsEngineeringModeLoop: String {
        LanguageManager.shared.localized(
            "settings.models.engineeringMode.loop",
            defaultValue: "Loop Engineering",
            comment: "Option for ReAct loop engineering mode"
        )
    }

    public static var settingsModelsEngineeringModeGraph: String {
        LanguageManager.shared.localized(
            "settings.models.engineeringMode.graph",
            defaultValue: "Graph Engineering",
            comment: "Option for state-graph engineering mode"
        )
    }

    public static var settingsModelsContextGraphModeFieldLabel: String {
        LanguageManager.shared.localized(
            "settings.models.contextGraphMode.fieldLabel",
            defaultValue: "Context Graph (.context/)",
            comment: "Field label for Context Graph runtime mode picker in Models settings"
        )
    }

    public static var settingsModelsContextGraphModeEnabled: String {
        LanguageManager.shared.localized(
            "settings.models.contextGraphMode.enabled",
            defaultValue: "Enabled",
            comment: "Option to enable Context Graph index and query_context tool for agents"
        )
    }

    public static var settingsModelsContextGraphModeDisabled: String {
        LanguageManager.shared.localized(
            "settings.models.contextGraphMode.disabled",
            defaultValue: "Disabled",
            comment: "Option to disable Context Graph index and query_context tool for A/B testing"
        )
    }

    public static var settingsModelsCatalogSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.models.section.catalog",
            defaultValue: "Connected Models",
            comment: "Section header for the connected models catalog table in Settings"
        )
    }

    public static var settingsModelsEmptyPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.models.emptyPlaceholder",
            defaultValue: "No models added yet. Add a model below to connect live chat.",
            comment: "Placeholder shown when no models have been added to the catalog"
        )
    }

    public static var settingsModelsAddSectionTitle: String {
        LanguageManager.shared.localized(
            "settings.models.section.add",
            defaultValue: "Add New Model",
            comment: "Section header for adding a new LLM model"
        )
    }

    public static var settingsModelsFieldTitleLabel: String {
        LanguageManager.shared.localized(
            "settings.models.field.title",
            defaultValue: "Title",
            comment: "Label for the Title field in the add model form"
        )
    }

    public static var settingsModelsFieldTitlePlaceholder: String {
        LanguageManager.shared.localized(
            "settings.models.field.titlePlaceholder",
            defaultValue: "e.g. Claude Sonnet 4.5",
            comment: "Placeholder for the Title field in the add model form"
        )
    }

    public static var settingsModelsFieldProviderLabel: String {
        LanguageManager.shared.localized(
            "settings.models.field.provider",
            defaultValue: "Provider",
            comment: "Label for the Provider field in the add model form"
        )
    }

    public static var settingsModelsFieldProviderPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.models.field.providerPlaceholder",
            defaultValue: "OpenRouter, OpenAI, Anthropic, Google Gemini, DeepSeek or URL",
            comment: "Placeholder for the Provider field in the add model form"
        )
    }

    public static var settingsModelsFieldModelIDLabel: String {
        LanguageManager.shared.localized(
            "settings.models.field.modelID",
            defaultValue: "Model",
            comment: "Label for the Model ID field in the add model form"
        )
    }

    public static var settingsModelsFieldModelIDPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.models.field.modelIDPlaceholder",
            defaultValue: "e.g. anthropic/claude-sonnet-4.5 or gpt-4o",
            comment: "Placeholder for the Model ID field in the add model form"
        )
    }

    public static var settingsModelsFieldAPIKeyLabel: String {
        LanguageManager.shared.localized(
            "settings.models.field.apiKey",
            defaultValue: "API Key",
            comment: "Label for the API Key field in the add model form"
        )
    }

    public static var settingsModelsFieldAPIKeyPlaceholder: String {
        LanguageManager.shared.localized(
            "settings.models.field.apiKeyPlaceholder",
            defaultValue: "sk-...",
            comment: "Placeholder for the API Key field in the add model form"
        )
    }

    public static var settingsModelsFieldTagLabel: String {
        LanguageManager.shared.localized(
            "settings.models.field.tag",
            defaultValue: "Recommended Module Tag",
            comment: "Label for the recommended module tag picker in the add model form"
        )
    }

    public static var settingsModelsFieldDefaultLabel: String {
        LanguageManager.shared.localized(
            "settings.models.field.default",
            defaultValue: "Set as Default Model",
            comment: "Label for the set as default model toggle in the add model form"
        )
    }

    public static var settingsModelsSaveButton: String {
        LanguageManager.shared.localized(
            "settings.models.saveButton",
            defaultValue: "Save Model",
            comment: "Button label to save a new or updated model"
        )
    }

    public static var settingsModelsDefaultBadge: String {
        LanguageManager.shared.localized(
            "settings.models.defaultBadge",
            defaultValue: "Default",
            comment: "Badge showing that a model is marked as default"
        )
    }

    public static var settingsModelsSetDefaultTooltip: String {
        LanguageManager.shared.localized(
            "settings.models.setDefaultTooltip",
            defaultValue: "Set as Default Model",
            comment: "Tooltip for setting a model as default"
        )
    }

    public static var settingsModelsDeleteTooltip: String {
        LanguageManager.shared.localized(
            "settings.models.deleteTooltip",
            defaultValue: "Delete Model",
            comment: "Tooltip for deleting a model from the catalog"
        )
    }

    // MARK: Названия языков интерфейса (Localized Language Titles)
    public static var languageSystemTitle: String {
        LanguageManager.shared.localized(
            "language.system.title",
            defaultValue: "System Default",
            comment: "Display name for the system default language option in settings"
        )
    }

    public static var languageEnglishTitle: String {
        LanguageManager.shared.localized(
            "language.english.title",
            defaultValue: "English",
            comment: "Display name for the English language option in settings"
        )
    }

    public static var languageRussianTitle: String {
        LanguageManager.shared.localized(
            "language.russian.title",
            defaultValue: "Russian (Русский)",
            comment: "Display name for the Russian language option in settings"
        )
    }

    // MARK: Ядро рантайма, песочница и хук SessionStart (Runtime Kernel & Sandbox Telemetry)
    public static var runtimeSessionStartScratchVerified: String {
        LanguageManager.shared.localized(
            "runtime.sessionStart.scratchVerified",
            defaultValue: "SessionStart hook verified isolated Scratch sandbox (0700) and Seatbelt deny-default policy",
            comment: "Log message emitted when BuiltInSessionStartHook verifies a standalone Scratch session"
        )
    }

    public static var runtimeSessionStartProjectVerified: String {
        LanguageManager.shared.localized(
            "runtime.sessionStart.projectVerified",
            defaultValue: "SessionStart hook verified project workspace boundary and protected path locks (.git/hooks, .agents, .env)",
            comment: "Log message emitted when BuiltInSessionStartHook verifies a project folder session"
        )
    }

    public static var runtimeHookExternalBlockedDigest: String {
        LanguageManager.shared.localized(
            "runtime.hook.externalBlockedDigest",
            defaultValue: "Blocked untrusted external hook script: SHA-256 digest is not approved in profile security manifest",
            comment: "Error/warning log emitted when an external hook script fails SHA-256 verification"
        )
    }

    public static var runtimeOfflinePromptAcknowledged: String {
        LanguageManager.shared.localized(
            "runtime.prompt.offlineProcessed",
            defaultValue: "Offline AgentKernel recorded prompt in append-only JSONL store inside sandboxed boundary",
            comment: "Info log emitted when AgentKernel processes a user prompt in offline mode"
        )
    }

    // MARK: Телеметрия и логирование LLM рантайма (LLM Runtime Telemetry — AC-6, AC-8)
    public static var runtimeLLMNoModelConfigured: String {
        LanguageManager.shared.localized(
            "runtime.llm.noModelConfigured",
            defaultValue: "No model connected to [THK] module. Click + on the [THK] tile or open Settings -> Models to add a model.",
            comment: "Warning log when an agent prompt is sent but no model is connected to the [THK] module"
        )
    }

    public static func runtimeLLMRequestStarted(modelTitle: String, provider: String, modelID: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.requestStarted",
            defaultValue: "Starting streaming request for model \"%@\" (%@ / %@)…",
            comment: "Log message when an LLM streaming request starts"
        )
        return String(format: format, modelTitle, provider, modelID)
    }

    public static func runtimeLLMFallbackTriggered(failedModel: String, nextModel: String, reason: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.fallbackTriggered",
            defaultValue: "Model \"%@\" failed: %@. Falling back to \"%@\"…",
            comment: "Warning log message when an LLM request fails and fallback to next model is triggered"
        )
        return String(format: format, failedModel, reason, nextModel)
    }

    public static func runtimeLLMRequestSucceeded(modelTitle: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.requestSucceeded",
            defaultValue: "Model \"%@\" successfully completed streaming response",
            comment: "Success log message when an LLM streaming response finishes"
        )
        return String(format: format, modelTitle)
    }

    public static func runtimeLLMRequestFailed(modelTitle: String, reason: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.llm.requestFailed",
            defaultValue: "LLM request failed for model \"%@\": %@",
            comment: "Error log message when all LLM models fail"
        )
        return String(format: format, modelTitle, reason)
    }

    // MARK: Селектор ветки, Worktree и режима изоляции над PromptComposerView (AC-2, AC-3, AC-5)
    public static var workspaceCheckoutSelectorTooltip: String {
        LanguageManager.shared.localized(
            "workspace.checkout.selector.tooltip",
            defaultValue: "Workspace Branch & Isolation Mode",
            comment: "Tooltip for the branch and worktree isolation selector button above the prompt composer"
        )
    }

    public static var workspaceCheckoutNewWorktreeTitle: String {
        LanguageManager.shared.localized(
            "workspace.checkout.newWorktree.title",
            defaultValue: "Work in a New Worktree",
            comment: "Option title in the branch selector popover to isolate changes in a new Git worktree"
        )
    }

    public static var workspaceCheckoutNewWorktreeSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.checkout.newWorktree.subtitle",
            defaultValue: "Keeps your checkout untouched",
            comment: "Subtitle explaining that working in a new Git worktree leaves the main checkout untouched"
        )
    }

    public static var workspaceCheckoutIsolatedSnapshotTitle: String {
        LanguageManager.shared.localized(
            "workspace.checkout.isolatedSnapshot.title",
            defaultValue: "Work in an Isolated Snapshot",
            comment: "Option title in the folder selector popover to isolate changes in an APFS Copy-on-Write snapshot"
        )
    }

    public static var workspaceCheckoutIsolatedSnapshotSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.checkout.isolatedSnapshot.subtitle",
            defaultValue: "Keeps your project folder untouched (APFS CoW)",
            comment: "Subtitle explaining that working in an isolated APFS snapshot leaves the project folder untouched"
        )
    }

    public static var workspaceCheckoutDirectFolderTitle: String {
        LanguageManager.shared.localized(
            "workspace.checkout.directFolder.title",
            defaultValue: "Direct Project Folder",
            comment: "Option title in the folder selector popover when working directly in a non-Git project folder"
        )
    }

    public static var workspaceCheckoutScratchBadge: String {
        LanguageManager.shared.localized(
            "workspace.checkout.scratch.badge",
            defaultValue: "Scratch",
            comment: "Compact pill title shown above the prompt composer when the session runs in an isolated Scratch directory"
        )
    }

    public static var workspaceCheckoutScratchHeader: String {
        LanguageManager.shared.localized(
            "workspace.checkout.scratch.header",
            defaultValue: "Scratch Sandbox (0o700)",
            comment: "Header title inside the checkout popover when the session is in Scratch mode"
        )
    }

    public static var workspaceCheckoutScratchSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.checkout.scratch.subtitle",
            defaultValue: "Isolated temporary workspace outside project folders",
            comment: "Subtitle inside the checkout popover explaining Scratch sandbox mode"
        )
    }

    nonisolated public static let workspaceCheckoutWorktreeBadgePrefix = "worktree · "

    public static func runtimeChangesProtectedPathWarning(relativePath: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.changes.securityWarning.protectedPath",
            defaultValue: "Security policy alert (CVE-2026-48124): detected modification in write-protected path \"%@\"",
            comment: "Warning log emitted when WorkspaceChangesScanner detects a modification in a protected path"
        )
        return String(format: format, relativePath)
    }

    public static func runtimeChangesSymlinkEscapeWarning(relativePath: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.changes.securityWarning.symlinkEscape",
            defaultValue: "Security boundary alert: ignored symlink escape outside workspace root at \"%@\"",
            comment: "Warning log emitted when WorkspaceChangesScanner blocks a symlink escaping the workspace root"
        )
        return String(format: format, relativePath)
    }

    public static func runtimeWorktreeIsolationActivated(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.checkout.worktreeActivated",
            defaultValue: "Switched session to isolated worktree snapshot at \"%@\" (primary checkout untouched)",
            comment: "Info/success log emitted when session switches to Work in a New Worktree mode"
        )
        return String(format: format, path)
    }

    public static func runtimeDirectCheckoutRestored(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.checkout.directRestored",
            defaultValue: "Switched session back to direct project checkout at \"%@\"",
            comment: "Info log emitted when session switches back to direct project checkout"
        )
        return String(format: format, path)
    }

    public static func runtimeGitPushSucceeded(branch: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.changes.gitPush.succeeded",
            defaultValue: "Successfully pushed commits on branch \"%@\" to remote repository",
            comment: "Success log emitted when unpushed Git commits are pushed to remote"
        )
        return String(format: format, branch)
    }

    public static func runtimeGitPushFailed(reason: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.changes.gitPush.failed",
            defaultValue: "Git push failed: %@",
            comment: "Error log emitted when pushing unpushed Git commits fails"
        )
        return String(format: format, reason)
    }

    public static func runtimeChangesFileReverted(relativePath: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.changes.fileReverted",
            defaultValue: "Reverted changes in \"%@\"",
            comment: "Telemetry log emitted when changes in a specific file are reverted"
        )
        return String(format: format, relativePath)
    }

    public static func runtimeChangesAllFilesReverted(count: Int) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.changes.allFilesReverted",
            defaultValue: "Reverted all uncommitted changes (%lld files)",
            comment: "Telemetry log emitted when all uncommitted workspace changes are reverted"
        )
        return String(format: format, Int64(count))
    }

    // MARK: Карантин артефактов сессии и логи безопасности вложений (Session Artifacts Security — AC-3, AC-4, AC-6, AC-7)

    public static func runtimeArtifactSymlinkBlockedWarning(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.artifacts.securityWarning.symlink",
            defaultValue: "Security quarantine alert: rejected symbolic link attachment \"%@\"",
            comment: "Warning log emitted when SessionArtifactStore blocks a symbolic link attachment"
        )
        return String(format: format, path)
    }

    public static func runtimeArtifactSecretBlockedWarning(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.artifacts.securityWarning.secret",
            defaultValue: "Security policy alert (CVE-2026-48124): blocked protected or secret file attachment \"%@\"",
            comment: "Warning log emitted when SessionArtifactStore blocks a secret or protected path (.env, .ssh, .pem, .git/config)"
        )
        return String(format: format, path)
    }

    public static func runtimeArtifactSizeExceededWarning(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.artifacts.securityWarning.tooLarge",
            defaultValue: "Security resource limit: rejected oversized attachment \"%@\" (exceeds 10 MB limit)",
            comment: "Warning log emitted when an attached file exceeds the 10 MB quarantine limit"
        )
        return String(format: format, path)
    }

    public static func runtimeArtifactInvalidTypeWarning(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.artifacts.securityWarning.invalidType",
            defaultValue: "Security quarantine alert: skipped unsupported or non-regular file \"%@\"",
            comment: "Warning log emitted when an attached item is not a regular file"
        )
        return String(format: format, path)
    }

    // MARK: Оркестрация субагентов, жизненный цикл и карточка управления (Subagent Orchestration — AC-2, AC-3, AC-5, AC-7, AC-10)

    public static var workspacePromptStopTooltip: String {
        LanguageManager.shared.localized(
            "workspace.prompt.stopTooltip",
            defaultValue: "Stop Generation",
            comment: "Tooltip for the active Stop button in PromptComposerView when [MA] is streaming"
        )
    }

    public static var subagentStateSleepingTitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.state.sleeping",
            defaultValue: "Sleep",
            comment: "Short lifecycle status title when a subagent is sleeping with 0 allocated tokens"
        )
    }

    public static var subagentStateWorkingTitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.state.working",
            defaultValue: "Working",
            comment: "Short lifecycle status title when a subagent is actively executing its ReAct loop"
        )
    }

    public static var subagentStateStandbyTitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.state.standby",
            defaultValue: "Standby",
            comment: "Short lifecycle status title when a subagent finished its task and holds warm session memory"
        )
    }

    public static var subagentStateStoppedTitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.state.stopped",
            defaultValue: "Stopped",
            comment: "Short lifecycle status title when a subagent was cancelled by the user or [MA]"
        )
    }

    public static func subagentLifecycleStateTitle(_ state: SubagentLifecycleState) -> String {
        switch state {
        case .sleeping:
            subagentStateSleepingTitle
        case .working:
            subagentStateWorkingTitle
        case .standby:
            subagentStateStandbyTitle
        case .stopped:
            subagentStateStoppedTitle
        }
    }

    public static func workspaceSubagentControlCardTitle(
        badge: String,
        roleTitle: String,
        state: SubagentLifecycleState
    ) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.subagent.controlCard.titleFormat",
            defaultValue: "%@ %@ · %@",
            comment: "Header title in WorkspaceSubagentControlCardView combining badge, role name, and lifecycle state"
        )
        return String(format: format, badge, roleTitle, subagentLifecycleStateTitle(state))
    }

    public static var workspaceSubagentControlCardSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.controlCard.subtitle",
            defaultValue: "Subagents are orchestrated by [MA] via delegate_subagent. Inspect this specialist's live trace and scoped context, or manage its session lifecycle.",
            comment: "Explanation subtitle in WorkspaceSubagentControlCardView when a subagent is selected"
        )
    }

    public static var workspaceSubagentControlStopButton: String {
        LanguageManager.shared.localized(
            "workspace.subagent.controlCard.stopButton",
            defaultValue: "Stop",
            comment: "Action button in WorkspaceSubagentControlCardView to immediately cancel a working subagent"
        )
    }

    public static var workspaceSubagentControlSleepResetButton: String {
        LanguageManager.shared.localized(
            "workspace.subagent.controlCard.sleepResetButton",
            defaultValue: "Sleep (Reset Memory)",
            comment: "Action button in WorkspaceSubagentControlCardView to clear subagent warm memory and put it to sleep"
        )
    }

    public static var workspaceSubagentControlSwitchToMainButton: String {
        LanguageManager.shared.localized(
            "workspace.subagent.controlCard.switchToMainButton",
            defaultValue: "Switch to [MA]",
            comment: "Primary action button in WorkspaceSubagentControlCardView to return selection to [MA] Orchestrator"
        )
    }

    public static var workspaceSubagentBriefDefaultTitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.context.briefTitle",
            defaultValue: "Delegated Task Brief",
            comment: "Default title for the root [BRIEF] tile in a subagent's Context column"
        )
    }

    public static var workspaceSubagentBriefSubtitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.context.briefSubtitle",
            defaultValue: "Scoped task brief from [MA] Orchestrator",
            comment: "Subtitle and tooltip header for the [BRIEF] tile in a subagent's Context column"
        )
    }

    public static var workspaceSubagentContextRecommendedTag: String {
        LanguageManager.shared.localized(
            "workspace.subagent.context.recommendedTag",
            defaultValue: "Recommended",
            comment: "Tag on a .context/ node tile in subagent Context when recommended by [MA]"
        )
    }

    public static var workspaceSubagentContextQueriedTag: String {
        LanguageManager.shared.localized(
            "workspace.subagent.context.queriedTag",
            defaultValue: "Queried",
            comment: "Tag on a .context/ node tile in subagent Context when queried via query_context"
        )
    }

    public static var workspaceSubagentFileReadTag: String {
        LanguageManager.shared.localized(
            "workspace.subagent.context.fileReadTag",
            defaultValue: "Read",
            comment: "Tag on a [FILE] tile in subagent Context when the file was read during the task"
        )
    }

    public static var workspaceSubagentFileModifiedTag: String {
        LanguageManager.shared.localized(
            "workspace.subagent.context.fileModifiedTag",
            defaultValue: "Modified",
            comment: "Tag on a [FILE] tile in subagent Context when the file was modified during the task"
        )
    }

    public static var workspaceSubagentLoopModelTitle: String {
        LanguageManager.shared.localized(
            "workspace.subagent.models.loopTitle",
            defaultValue: "Loop",
            comment: "Title for the single autonomous ReAct loop model card in Pipeline -> Models for a subagent"
        )
    }

    public static var workspaceSubagentLoopModelDescription: String {
        LanguageManager.shared.localized(
            "workspace.subagent.models.loopDescription",
            defaultValue: "Single autonomous ReAct loop model chain for delegated subagent execution.",
            comment: "Description for the single Loop model card in Pipeline -> Models for a subagent"
        )
    }
}
