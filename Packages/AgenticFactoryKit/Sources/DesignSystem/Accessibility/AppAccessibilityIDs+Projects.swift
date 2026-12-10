// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Projects.swift
// ROLE: Детерминированные accessibility-идентификаторы дерева проектов, сессий диалогов и карточек рабочего пространства.
// BOUNDARIES: Чистые строковые константы и хелперы, формируемые строго через AppAccessibilityIDs.Projects.scopedID.
// CONTEXT: Предоставляет стабильные UI-селекторы для навигационной боковой панели FeatureProjects и переключателя сессий.

package import Foundation

package extension AppAccessibilityIDs {
    enum Projects {
        package static let root = scopedID("projects", "root")
        package static let addProjectButton = scopedID("projects", "addProjectButton")
        package static let newConversationButton = scopedID("projects", "newConversationButton")
        package static let filterMenuButton = scopedID("projects", "filterMenuButton")
        package static let projectsSearchField = scopedID("projects", "projectsSearchField")
        package static let conversationsSearchField = scopedID("projects", "conversationsSearchField")
        package static let headerDivider = scopedID("projects", "headerDivider")
        package static let errorBanner = scopedID("projects", "errorBanner")
        package static let emptyState = scopedID("projects", "emptyState")
        package static let pinnedSection = scopedID("projects", "pinnedSection")
        package static let scratchSection = scopedID("projects", "scratchSection")
        package static let archivedSection = scopedID("projects", "archivedSection")

        package static func projectRow(_ id: UUID) -> String {
            scopedID("projects", "projectRow", item: id.uuidString)
        }

        package static func projectAddSessionButton(_ id: UUID) -> String {
            scopedID("projects", "projectAddSession", item: id.uuidString)
        }

        package static func projectActionsButton(_ id: UUID) -> String {
            scopedID("projects", "projectActions", item: id.uuidString)
        }

        package static func projectSettingsButton(_ id: UUID) -> String {
            scopedID("projects", "projectSettings", item: id.uuidString)
        }

        package static func projectRevealInFinderButton(_ id: UUID) -> String {
            scopedID("projects", "projectRevealInFinder", item: id.uuidString)
        }

        package static func projectTrustBadgeButton(_ id: UUID) -> String {
            scopedID("projects", "projectTrustBadge", item: id.uuidString)
        }

        package static func projectArchivedToggle(_ id: UUID) -> String {
            scopedID("projects", "projectArchivedToggle", item: id.uuidString)
        }

        package static func sessionRow(_ id: UUID) -> String {
            scopedID("projects", "sessionRow", item: id.uuidString)
        }

        package static func sessionRenameField(_ id: UUID) -> String {
            scopedID("projects", "sessionRenameField", item: id.uuidString)
        }

        package static func sessionPinButton(_ id: UUID) -> String {
            scopedID("projects", "sessionPinButton", item: id.uuidString)
        }

        package static func sessionArchiveButton(_ id: UUID) -> String {
            scopedID("projects", "sessionArchiveButton", item: id.uuidString)
        }

        package static func sessionMoveToProjectButton(_ id: UUID) -> String {
            scopedID("projects", "sessionMoveToProjectButton", item: id.uuidString)
        }

        package static func sessionDeleteButton(_ id: UUID) -> String {
            scopedID("projects", "sessionDeleteButton", item: id.uuidString)
        }

        package static func promoteProjectOption(_ id: UUID) -> String {
            scopedID("projects", "promoteProjectOption", item: id.uuidString)
        }
    }
}
