// ABOUTME: DesignSystem/Localization/AppStrings+Projects.swift
// ROLE: Типизированные аксессоры локализации каталога проектов, сессий диалогов и контекстного меню рабочего пространства.
// BOUNDARIES: Чистый слой локализации над Localizable.xcstrings через AppStrings.tr / trFormat без доменных моделей.
// CONTEXT: Предоставляет локализованные строки для навигационного дерева проектов и управления сессиями FeatureProjects.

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
            AppStrings.tr(Keys.newProjectTooltip, manager: manager)
        }

        package static func searchProjectsPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchProjectsPlaceholder, manager: manager)
        }

        package static func recentProjectsSection(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.recentProjectsSection, manager: manager)
        }

        package static func newProjectAction(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newProjectAction, manager: manager)
        }

        package static func noProjectsFound(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.noProjectsFound, manager: manager)
        }

        package static func newConversationTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newConversationTitle, manager: manager)
        }

        package static func newConversationTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.newConversationTooltip, manager: manager)
        }

        package static func searchPlaceholder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchPlaceholder, manager: manager)
        }

        package static func searchClearTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchClearTooltip, manager: manager)
        }

        package static func searchTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.searchTooltip, manager: manager)
        }

        package static func projectsSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectsSectionTitle, manager: manager)
        }

        package static func conversationsSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationsSectionTitle, manager: manager)
        }

        package static func archivedFolderTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.archivedFolderTitle, manager: manager)
        }

        package static func emptyConversations(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.emptyConversations, manager: manager)
        }

        package static func projectNewConversationTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectNewConversationTooltip, manager: manager)
        }

        package static func projectMoreActionsTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectMoreActionsTooltip, manager: manager)
        }

        package static func projectDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectDelete, manager: manager)
        }

        package static func projectCopyName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectCopyName, manager: manager)
        }

        package static func projectCopyPath(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectCopyPath, manager: manager)
        }

        package static func projectTrustToggle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectTrustToggle, manager: manager)
        }

        package static func conversationMoreActionsTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMoreActionsTooltip, manager: manager)
        }

        package static func conversationRename(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationRename, manager: manager)
        }

        package static func conversationPin(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationPin, manager: manager)
        }

        package static func conversationUnpin(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationUnpin, manager: manager)
        }

        package static func conversationArchive(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationArchive, manager: manager)
        }

        package static func conversationUnarchive(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationUnarchive, manager: manager)
        }

        package static func conversationMarkRead(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMarkRead, manager: manager)
        }

        package static func conversationMarkUnread(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMarkUnread, manager: manager)
        }

        package static func conversationMoveToProject(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationMoveToProject, manager: manager)
        }

        package static func conversationDelete(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationDelete, manager: manager)
        }

        package static func timeNow(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.timeNow, manager: manager)
        }

        package static func pinnedSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.section.pinned.title", manager: manager)
        }

        package static func scratchSectionTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.section.scratch.title", manager: manager)
        }

        package static func emptyProjectsTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.projects.emptyTitle", manager: manager)
        }

        package static func emptyProjectsSubtitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(
                "sidebar.projects.emptySubtitle",
                manager: manager
            )
        }

        package static func trustedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.project.trustedBadge", manager: manager)
        }

        package static func untrustedBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.project.untrustedBadge", manager: manager)
        }

        package static func unreadBadge(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.conversation.unreadBadge", manager: manager)
        }

        package static func errorBannerTitle(manager: LanguageManager? = nil) -> String {
            AppStrings.tr("sidebar.error.title", manager: manager)
        }

        package static func filterTooltip(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterTooltip, manager: manager)
        }

        package static func filterSortRecent(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterSortRecent, manager: manager)
        }

        package static func filterSortName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterSortName, manager: manager)
        }

        package static func filterHideArchived(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterHideArchived, manager: manager)
        }

        package static func filterShowArchived(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.filterShowArchived, manager: manager)
        }

        package static func projectSettings(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectSettings, manager: manager)
        }

        package static func projectRevealInFinder(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.projectRevealInFinder, manager: manager)
        }

        package static func conversationCopyMenu(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyMenu, manager: manager)
        }

        package static func conversationCopyName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyName, manager: manager)
        }

        package static func conversationCopyID(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyID, manager: manager)
        }

        package static func conversationCopyProjectName(manager: LanguageManager? = nil) -> String {
            AppStrings.tr(Keys.conversationCopyProjectName, manager: manager)
        }
    }
}
