// ABOUTME: UITests/Support/UITestAccessibilityIDs.swift
// ROLE: Канонические accessibility-идентификаторы для UI-автотестов, зеркалирующие DesignSystem/Accessibility.
// BOUNDARIES: Чистые типизированные строковые константы и хелперы без зависимости от AppKit/SwiftUI.
// CONTEXT: Предоставляет единый источник истины селекторов элементов интерфейса для XCUIElementQuery.

import Foundation

/// Канонический реестр идентификаторов доступности интерфейса для UI-тестов.
enum UITestAccessibilityIDs {
    private enum Tokens {
        static let rootPrefix = "af"
        static let dotSeparator = "."
        static let slugHyphen: Character = "-"
        static let fallbackComponent = "item"
        static let asciiLowerA: UInt32 = 0x61
        static let asciiLowerZ: UInt32 = 0x7A
        static let asciiZero: UInt32 = 0x30
        static let asciiNine: UInt32 = 0x39
    }

    static func sanitizedComponent(_ raw: String) -> String {
        var result = String()
        result.reserveCapacity(raw.utf8.count)
        var previousWasHyphen = false

        for scalar in raw.lowercased().unicodeScalars {
            let isASCIIAlphaNumeric =
                (scalar.value >= Tokens.asciiLowerA && scalar.value <= Tokens.asciiLowerZ) ||
                (scalar.value >= Tokens.asciiZero && scalar.value <= Tokens.asciiNine)
            if isASCIIAlphaNumeric {
                result.unicodeScalars.append(scalar)
                previousWasHyphen = false
            } else if !result.isEmpty, !previousWasHyphen {
                result.append(Tokens.slugHyphen)
                previousWasHyphen = true
            }
        }

        if result.last == Tokens.slugHyphen {
            result.removeLast()
        }
        return result.isEmpty ? Tokens.fallbackComponent : result
    }

    static func scopedID(_ scope: String, _ component: String, item: String? = nil) -> String {
        let base = [Tokens.rootPrefix, scope, component].joined(separator: Tokens.dotSeparator)
        guard let item else { return base }
        return base + Tokens.dotSeparator + sanitizedComponent(item)
    }

    // MARK: - Shell

    enum Shell {
        static let workbenchRoot = scopedID("shell", "workbenchRoot")
        static let toggleLeftSidebar = scopedID("shell", "toggleLeftSidebar")
        static let swapSidebarsLeading = scopedID("shell", "swapSidebarsLeading")
        static let search = scopedID("shell", "search")
        static let settings = scopedID("shell", "settings")
        static let swapSidebarsTrailing = scopedID("shell", "swapSidebarsTrailing")
        static let toggleRightSidebar = scopedID("shell", "toggleRightSidebar")

        static let headerGitBranchButton = scopedID("shell", "header.gitBranchButton")
        static let headerProjectButton = scopedID("shell", "header.projectButton")
        static let headerChatButton = scopedID("shell", "header.chatButton")
        static let headerGitBranchPopover = scopedID("shell", "header.gitBranchPopover")
        static let headerProjectPopover = scopedID("shell", "header.projectPopover")
        static let headerChatPopover = scopedID("shell", "header.chatPopover")
        static let headerProjectSearchField = scopedID("shell", "header.projectSearchField")
        static let headerNewProjectButton = scopedID("shell", "header.newProjectButton")
        static let headerSandboxContourBadge = scopedID("shell", "header.sandboxContourBadge")

        static func leadingSidebarTab(_ rawSlug: String) -> String {
            scopedID("shell", "leadingSidebar.tab", item: rawSlug)
        }

        static func trailingSidebarTab(_ rawSlug: String) -> String {
            scopedID("shell", "trailingSidebar.tab", item: rawSlug)
        }

        static func centerMainTab(_ rawSlug: String) -> String {
            scopedID("shell", "centerMain.tab", item: rawSlug)
        }

        static func centerBottomTab(_ rawSlug: String) -> String {
            scopedID("shell", "centerBottom.tab", item: rawSlug)
        }
    }

    // MARK: - Projects

    enum Projects {
        static let root = scopedID("projects", "root")
        static let addProjectButton = scopedID("projects", "addProjectButton")
        static let newConversationButton = scopedID("projects", "newConversationButton")
        static let filterMenuButton = scopedID("projects", "filterMenuButton")
        static let projectsSearchField = scopedID("projects", "projectsSearchField")
        static let conversationsSearchField = scopedID("projects", "conversationsSearchField")
        static let headerDivider = scopedID("projects", "headerDivider")
        static let errorBanner = scopedID("projects", "errorBanner")
        static let emptyState = scopedID("projects", "emptyState")
        static let pinnedSection = scopedID("projects", "pinnedSection")
        static let scratchSection = scopedID("projects", "scratchSection")
        static let archivedSection = scopedID("projects", "archivedSection")

        static func projectRow(_ id: UUID) -> String {
            scopedID("projects", "projectRow", item: id.uuidString)
        }

        static func sessionRow(_ id: UUID) -> String {
            scopedID("projects", "sessionRow", item: id.uuidString)
        }
    }

    // MARK: - Chat

    enum Chat {
        static let timeline = scopedID("chat", "timeline")
        static let emptyState = scopedID("chat", "emptyState")
        static let errorBanner = scopedID("chat", "errorBanner")
        static let undoConfirmationBanner = scopedID("chat", "undoConfirmationBanner")
        static let undoConfirmButton = scopedID("chat", "undoConfirmButton")
        static let undoCancelButton = scopedID("chat", "undoCancelButton")
        static let grillCard = scopedID("chat", "grillCard")
        static let grillSubmitButton = scopedID("chat", "grillSubmitButton")
        static let learnCard = scopedID("chat", "learnCard")
        static let openLiveBrowserButton = scopedID("chat", "openLiveBrowserButton")
        static let scrollToBottomButton = scopedID("chat", "scrollToBottomButton")

        static func turn(_ id: UUID) -> String {
            scopedID("chat", "turn", item: id.uuidString)
        }

        static func stepsAccordion(_ id: UUID) -> String {
            scopedID("chat", "stepsAccordion", item: id.uuidString)
        }
    }

    // MARK: - Prompt Composer

    enum PromptComposer {
        static let textEditor = scopedID("composer", "textEditor")
        static let attachmentStrip = scopedID("composer", "attachmentStrip")
        static let addContextButton = scopedID("composer", "addContextButton")
        static let permissionModeChip = scopedID("composer", "permissionModeChip")
        static let voiceButton = scopedID("composer", "voiceButton")
        static let sendStopButton = scopedID("composer", "sendStopButton")
        static let queueButton = scopedID("composer", "queueButton")
        static let slashPalette = scopedID("composer", "slashPalette")
        static let atMentionPalette = scopedID("composer", "atMentionPalette")
        static let stickyReadOnlyChip = scopedID("composer", "stickyReadOnlyChip")
        static let stickyReadOnlyDismissButton = scopedID("composer", "stickyReadOnlyDismissButton")

        static func slashPaletteOption(_ id: String) -> String {
            scopedID("composer", "slashPaletteOption", item: id)
        }

        static func atMentionPaletteOption(_ id: String) -> String {
            scopedID("composer", "atMentionPaletteOption", item: id)
        }
    }

    // MARK: - Modal & Zero Trust

    enum Modal {
        static let bannerContainer = scopedID("modal", "bannerContainer")
        static let bannerDismissButton = scopedID("modal", "bannerDismissButton")
        static let sheetContainer = scopedID("modal", "sheetContainer")
        static let sheetCloseButton = scopedID("modal", "sheetCloseButton")
        static let escalationContainer = scopedID("modal", "escalationContainer")
        static let escalationAllowOnceButton = scopedID("modal", "escalationAllowOnceButton")
        static let escalationAllowSessionButton = scopedID("modal", "escalationAllowSessionButton")
        static let escalationDenyButton = scopedID("modal", "escalationDenyButton")
    }

    // MARK: - Settings

    enum Settings {
        static let modal = scopedID("settings", "modal")
        static let closeButton = scopedID("settings", "closeButton")
        static let sidebar = scopedID("settings", "sidebar")
        static let generalTab = scopedID("settings", "tabGeneral")
        static let appearanceTab = scopedID("settings", "tabAppearance")
        static let modelsTab = scopedID("settings", "tabModels")
        static let connectorsTab = scopedID("settings", "tabConnectors")
        static let conversationsTab = scopedID("settings", "tabConversations")
        static let themeControl = scopedID("settings", "themeControl")
        static let languageControl = scopedID("settings", "languageControl")
        static let addModelButton = scopedID("settings", "addModelButton")

        static func modelRow(_ id: UUID) -> String {
            scopedID("settings", "modelRow", item: id.uuidString)
        }

        static func connectorRow(_ serverID: String) -> String {
            scopedID("settings", "connectorRow", item: serverID)
        }
    }

    // MARK: - Orchestration

    enum Orchestration {
        static let deckRoot = scopedID("orchestration", "deck.root")
        static let pipelineMainCard = scopedID("orchestration", "pipeline.main.card")
        static let pipelineModePicker = scopedID("orchestration", "pipeline.main.modePicker")
        static let pipelineSubagentGrid = scopedID("orchestration", "pipeline.subagent.grid")
        static let contextGraphCanvas = scopedID("orchestration", "context.graph.canvas")
        static let contextRefreshButton = scopedID("orchestration", "context.refreshButton")
        static let telemetrySummaryCard = scopedID("orchestration", "telemetry.summaryCard")
        static let telemetryChartZone = scopedID("orchestration", "telemetry.zone.chart")
        static let telemetryModelRingsRibbon = scopedID("orchestration", "telemetry.zone.modelRings")
        static let mcpSyncButton = scopedID("orchestration", "mcp.syncButton")

        static func harnessRow(_ entityID: String) -> String {
            scopedID("orchestration", "harness.row", item: entityID)
        }

        static func mcpCard(_ serverID: String) -> String {
            scopedID("orchestration", "mcp.card", item: serverID)
        }
    }

    // MARK: - Source Control

    enum SourceControl {
        static let changesRoot = scopedID("sourceControl", "changesRoot")
        static let refreshButton = scopedID("sourceControl", "refreshButton")
        static let diffViewerModal = scopedID("sourceControl", "diffViewerModal")
        static let diffViewerCloseButton = scopedID("sourceControl", "diffViewerClose")
        static let diffViewerTextView = scopedID("sourceControl", "diffViewerTextView")
        static let commitMessageField = scopedID("sourceControl", "commitMessageField")
        static let commitButton = scopedID("sourceControl", "commitButton")
        static let shadowReviewModal = scopedID("sourceControl", "shadowReviewModal")
        static let shadowReviewCloseButton = scopedID("sourceControl", "shadowReviewClose")
        static let shadowReviewApplyButton = scopedID("sourceControl", "shadowReviewApply")
        static let shadowReviewDiscardButton = scopedID("sourceControl", "shadowReviewDiscard")

        static func fileRow(_ path: String) -> String {
            scopedID("sourceControl", "fileRow", item: path)
        }
    }

    // MARK: - Diagnostics

    enum Diagnostics {
        static let logsRoot = scopedID("diagnostics", "logs.root")
        static let artifactsRoot = scopedID("diagnostics", "artifacts.root")
        static let securityAuditRoot = scopedID("diagnostics", "securityAudit.root")
        static let browserModal = scopedID("diagnostics", "browser.modal")
        static let browserCloseButton = scopedID("diagnostics", "browser.closeButton")
        static let browserTakeoverToggle = scopedID("diagnostics", "browser.takeoverToggle")

        static func logsEntryRow(_ entryID: String) -> String {
            scopedID("diagnostics", "logs.entry", item: entryID)
        }

        static func artifactsItemRow(_ fileName: String) -> String {
            scopedID("diagnostics", "artifacts.item", item: fileName)
        }

        static func securityAuditEventRow(_ eventID: String) -> String {
            scopedID("diagnostics", "securityAudit.event", item: eventID)
        }
    }

    // MARK: - Terminal

    enum Terminal {
        static let container = scopedID("terminal", "container")
        static let surface = scopedID("terminal", "surface")
        static let statusBar = scopedID("terminal", "statusBar")
        static let workingDirectoryBadge = scopedID("terminal", "workingDirectoryBadge")
        static let clearButton = scopedID("terminal", "clearButton")
        static let restartButton = scopedID("terminal", "restartButton")
        static let emptyState = scopedID("terminal", "emptyState")
    }
}
