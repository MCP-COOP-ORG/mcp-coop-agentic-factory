// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Shell.swift
// ROLE: Канонические accessibility-идентификаторы кнопок шапки и вкладок всех четырёх слотов WorkbenchShell.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID.
// CONTEXT: Предоставляет централизованные селекторы тулбара, боковых панелей и переключателей вкладок оболочки верстака.

import Foundation

package extension AppAccessibilityIDs {
    /// Идентификаторы управляющих элементов и вкладок каркаса `WorkbenchShell`.
    enum Shell {
        private enum Tokens {
            static let scope = "shell"
            static let workbenchRoot = "workbenchRoot"
            static let toggleLeftSidebar = "toggleLeftSidebar"
            static let swapSidebarsLeading = "swapSidebarsLeading"
            static let search = "search"
            static let settings = "settings"
            static let swapSidebarsTrailing = "swapSidebarsTrailing"
            static let toggleRightSidebar = "toggleRightSidebar"

            static let leadingSidebarTab = "leadingSidebar.tab"
            static let trailingSidebarTab = "trailingSidebar.tab"
            static let centerMainTab = "centerMain.tab"
            static let centerBottomTab = "centerBottom.tab"
            static let headerGitBranchButton = "header.gitBranchButton"
            static let headerProjectButton = "header.projectButton"
            static let headerChatButton = "header.chatButton"
            static let headerGitBranchPopover = "header.gitBranchPopover"
            static let headerProjectPopover = "header.projectPopover"
            static let headerChatPopover = "header.chatPopover"
            static let headerProjectSearchField = "header.projectSearchField"
            static let headerNewProjectButton = "header.newProjectButton"
            static let headerUpdatePillButton = "header.updatePillButton"
            static let headerUpdatePopover = "header.updatePopover"
            static let headerFeedbackButton = "header.feedbackButton"
        }

        package static let workbenchRoot = scopedID(Tokens.scope, Tokens.workbenchRoot)
        static let toggleLeftSidebar = scopedID(Tokens.scope, Tokens.toggleLeftSidebar)
        static let swapSidebarsLeading = scopedID(Tokens.scope, Tokens.swapSidebarsLeading)
        static let search = scopedID(Tokens.scope, Tokens.search)
        static let settings = scopedID(Tokens.scope, Tokens.settings)
        static let swapSidebarsTrailing = scopedID(Tokens.scope, Tokens.swapSidebarsTrailing)
        static let toggleRightSidebar = scopedID(Tokens.scope, Tokens.toggleRightSidebar)
        package static let headerGitBranchButton = scopedID(Tokens.scope, Tokens.headerGitBranchButton)
        package static let headerProjectButton = scopedID(Tokens.scope, Tokens.headerProjectButton)
        package static let headerChatButton = scopedID(Tokens.scope, Tokens.headerChatButton)
        package static let headerGitBranchPopover = scopedID(Tokens.scope, Tokens.headerGitBranchPopover)
        package static let headerProjectPopover = scopedID(Tokens.scope, Tokens.headerProjectPopover)
        package static let headerChatPopover = scopedID(Tokens.scope, Tokens.headerChatPopover)
        package static let headerProjectSearchField = scopedID(Tokens.scope, Tokens.headerProjectSearchField)
        package static let headerNewProjectButton = scopedID(Tokens.scope, Tokens.headerNewProjectButton)
        package static let headerUpdatePillButton = scopedID(Tokens.scope, Tokens.headerUpdatePillButton)
        package static let headerUpdatePopover = scopedID(Tokens.scope, Tokens.headerUpdatePopover)
        package static let headerFeedbackButton = scopedID(Tokens.scope, Tokens.headerFeedbackButton)

        static func leadingSidebarTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.leadingSidebarTab, item: rawSlug)
        }

        static func trailingSidebarTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.trailingSidebarTab, item: rawSlug)
        }

        static func centerMainTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.centerMainTab, item: rawSlug)
        }

        static func centerBottomTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.centerBottomTab, item: rawSlug)
        }
    }

    /// Идентификаторы модальной формы отправки обратной связи.
    enum Feedback {
        private enum Tokens {
            static let scope = "feedback"
            static let modal = "modal"
            static let categoryPicker = "categoryPicker"
            static let messageEditor = "messageEditor"
            static let contactField = "contactField"
            static let attachScreenshotButton = "attachScreenshotButton"
            static let pasteScreenshotButton = "pasteScreenshotButton"
            static let removeScreenshotButton = "removeScreenshotButton"
            static let diagnosticsToggle = "diagnosticsToggle"
            static let submitButton = "submitButton"
        }

        package static let modal = scopedID(Tokens.scope, Tokens.modal)
        package static let categoryPicker = scopedID(Tokens.scope, Tokens.categoryPicker)
        package static let messageEditor = scopedID(Tokens.scope, Tokens.messageEditor)
        package static let contactField = scopedID(Tokens.scope, Tokens.contactField)
        package static let attachScreenshotButton = scopedID(Tokens.scope, Tokens.attachScreenshotButton)
        package static let pasteScreenshotButton = scopedID(Tokens.scope, Tokens.pasteScreenshotButton)
        package static let removeScreenshotButton = scopedID(Tokens.scope, Tokens.removeScreenshotButton)
        package static let diagnosticsToggle = scopedID(Tokens.scope, Tokens.diagnosticsToggle)
        package static let submitButton = scopedID(Tokens.scope, Tokens.submitButton)
    }
}
