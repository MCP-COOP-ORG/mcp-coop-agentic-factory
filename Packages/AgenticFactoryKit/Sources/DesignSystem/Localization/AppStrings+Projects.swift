// ABOUTME: DesignSystem/Localization/AppStrings+Projects.swift
// ROLE: Typed localization wrappers for project catalog and conversation list UI strings.
// BOUNDARIES: Wraps catalog keys via AppStrings.tr without business logic or layout assumptions.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

package extension AppStrings {
    enum Projects {
        private enum Keys {
            static let newProjectTooltip = "sidebar.projects.newTooltip"
            static let newConversationTitle = "sidebar.newConversation.title"
            static let newConversationTooltip = "sidebar.newConversation.tooltip"
            static let searchPlaceholder = "sidebar.search.placeholder"
            static let searchClearTooltip = "sidebar.search.clearTooltip"
            static let searchTooltip = "sidebar.search.tooltip"
            static let projectsSectionTitle = "sidebar.section.projects.title"
            static let conversationsSectionTitle = "sidebar.section.conversations.title"
            static let archivedFolderTitle = "sidebar.archived.folderTitle"
            static let emptyConversations = "sidebar.projects.emptyConversations"
            static let projectNewConversationTooltip = "sidebar.project.newConversationTooltip"
            static let projectMoreActionsTooltip = "sidebar.project.moreActionsTooltip"
            static let projectDelete = "sidebar.project.delete"
            static let projectCopyName = "sidebar.project.copyName"
            static let projectCopyPath = "sidebar.project.copyPath"
            static let projectSettings = "sidebar.project.settings"
            static let projectRevealInFinder = "sidebar.project.revealInFinder"
            static let projectTrustToggle = "settings.project.trustToggleTitle"
            static let filterTooltip = "sidebar.filter.tooltip"
            static let filterSortRecent = "sidebar.filter.sortRecent"
            static let filterSortName = "sidebar.filter.sortName"
            static let filterHideArchived = "sidebar.filter.hideArchived"
            static let filterShowArchived = "sidebar.filter.showArchived"
            static let conversationMoreActionsTooltip = "sidebar.conversation.moreActionsTooltip"
            static let conversationRename = "sidebar.conversation.rename"
            static let conversationPin = "sidebar.conversation.pin"
            static let conversationUnpin = "sidebar.conversation.unpin"
            static let conversationArchive = "sidebar.conversation.archive"
            static let conversationUnarchive = "sidebar.conversation.unarchive"
            static let conversationMarkRead = "sidebar.conversation.markRead"
            static let conversationMarkUnread = "sidebar.conversation.markUnread"
            static let conversationCopyMenu = "sidebar.conversation.copyMenu"
            static let conversationCopyName = "sidebar.conversation.copyName"
            static let conversationCopyID = "sidebar.conversation.copyID"
            static let conversationCopyProjectName = "sidebar.conversation.copyProjectName"
            static let conversationMoveToProject = "sidebar.conversation.moveToProjectMenu"
            static let conversationDelete = "sidebar.conversation.delete"
            static let timeNow = "sidebar.time.now"
            static let searchProjectsPlaceholder = "header.projects.searchPlaceholder"
            static let recentProjectsSection = "header.projects.recentSection"
            static let newProjectAction = "header.projects.newProject"
            static let noProjectsFound = "header.projects.empty"
        }

        package static func newProjectTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newProjectTooltip, default: "New Project ⌘⇧N", manager: manager)
        }

        package static func searchProjectsPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchProjectsPlaceholder, default: "Search Projects", manager: manager)
        }

        package static func recentProjectsSection(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.recentProjectsSection, default: "Recent", manager: manager)
        }

        package static func newProjectAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newProjectAction, default: "New Project", manager: manager)
        }

        package static func noProjectsFound(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.noProjectsFound, default: "No projects", manager: manager)
        }

        package static func newConversationTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newConversationTitle, default: "New Conversation", manager: manager)
        }

        package static func newConversationTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newConversationTooltip, default: "New Conversation ⌘N", manager: manager)
        }

        package static func searchPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchPlaceholder, default: "Search", manager: manager)
        }

        package static func searchClearTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchClearTooltip, default: "Clear Search", manager: manager)
        }

        package static func searchTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchTooltip, default: "Search Conversations ⌘F", manager: manager)
        }

        package static func projectsSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectsSectionTitle, default: "Projects", manager: manager)
        }

        package static func conversationsSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationsSectionTitle, default: "Conversations", manager: manager)
        }

        package static func archivedFolderTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.archivedFolderTitle, default: "Archived", manager: manager)
        }

        package static func emptyConversations(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyConversations, default: "No conversations yet", manager: manager)
        }

        package static func projectNewConversationTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectNewConversationTooltip, default: "New Conversation in Project", manager: manager)
        }

        package static func projectMoreActionsTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectMoreActionsTooltip, default: "Project Actions", manager: manager)
        }

        package static func projectDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectDelete, default: "Delete Project", manager: manager)
        }

        package static func projectCopyName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectCopyName, default: "Copy Project Name", manager: manager)
        }

        package static func projectCopyPath(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectCopyPath, default: "Copy Project Path", manager: manager)
        }

        package static func projectTrustToggle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectTrustToggle, default: "Trusted Repository", manager: manager)
        }

        package static func conversationMoreActionsTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMoreActionsTooltip, default: "Conversation Actions", manager: manager)
        }

        package static func conversationRename(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationRename, default: "Rename", manager: manager)
        }

        package static func conversationPin(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationPin, default: "Pin", manager: manager)
        }

        package static func conversationUnpin(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationUnpin, default: "Unpin", manager: manager)
        }

        package static func conversationArchive(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationArchive, default: "Archive", manager: manager)
        }

        package static func conversationUnarchive(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationUnarchive, default: "Unarchive", manager: manager)
        }

        package static func conversationMarkRead(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMarkRead, default: "Mark Read", manager: manager)
        }

        package static func conversationMarkUnread(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMarkUnread, default: "Mark Unread", manager: manager)
        }

        package static func conversationMoveToProject(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMoveToProject, default: "Move to Project", manager: manager)
        }

        package static func conversationDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationDelete, default: "Delete", manager: manager)
        }

        package static func timeNow(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.timeNow, default: "now", manager: manager)
        }

        package static func pinnedSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.section.pinned.title", default: "Pinned", manager: manager)
        }

        package static func scratchSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.section.scratch.title", default: "Scratch", manager: manager)
        }

        package static func emptyProjectsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.projects.emptyTitle", default: "No projects yet", manager: manager)
        }

        package static func emptyProjectsSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sidebar.projects.emptySubtitle",
                default: "Add a workspace folder to start organizing sessions.",
                manager: manager
            )
        }

        package static func trustedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.project.trustedBadge", default: "Trusted", manager: manager)
        }

        package static func untrustedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.project.untrustedBadge", default: "Restricted", manager: manager)
        }

        package static func unreadBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.conversation.unreadBadge", default: "New", manager: manager)
        }

        package static func errorBannerTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.error.title", default: "Catalog Error", manager: manager)
        }

        package static func filterTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterTooltip, default: "Sort & Filter", manager: manager)
        }

        package static func filterSortRecent(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterSortRecent, default: "Sort: Recent", manager: manager)
        }

        package static func filterSortName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterSortName, default: "Sort: Name", manager: manager)
        }

        package static func filterHideArchived(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterHideArchived, default: "Hide Archived", manager: manager)
        }

        package static func filterShowArchived(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterShowArchived, default: "Show Archived", manager: manager)
        }

        package static func projectSettings(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettings, default: "Project Settings…", manager: manager)
        }

        package static func projectRevealInFinder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectRevealInFinder, default: "Reveal in Finder", manager: manager)
        }

        package static func conversationCopyMenu(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyMenu, default: "Copy", manager: manager)
        }

        package static func conversationCopyName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyName, default: "Copy Name", manager: manager)
        }

        package static func conversationCopyID(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyID, default: "Copy ID", manager: manager)
        }

        package static func conversationCopyProjectName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyProjectName, default: "Copy Project Name", manager: manager)
        }
    }
}
