//
//  InspectorSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Models
//  Контракт критерия сортировки вкладок инспектора InspectorSortCriterion и адаптация категорий Changes и Artifacts (Clean Architecture / SOLID)
//

import SwiftUI

/// Специализированный контракт критерия сортировки вкладки инспектора,
/// инкапсулирующий идентификаторы доступности самой панели, кнопки сброса и контентной области (SRP / Zero Boilerplate).
public protocol InspectorSortCriterion: AppSortCriterion {
    static var resetAccessibilityID: String { get }
    static var sortBarAccessibilityID: String { get }
    static var contentAccessibilityID: String { get }
}

// MARK: - Changes: Статусы изменённых файлов (WorkspaceChangeKind -> InspectorSortCriterion)

extension WorkspaceChangeKind: InspectorSortCriterion {
    public static let resetAccessibilityID = AppAccessibilityIDs.inspectorChangesSortAll
    public static let sortBarAccessibilityID = AppAccessibilityIDs.inspectorChangesSortBar
    public static let contentAccessibilityID = AppAccessibilityIDs.inspectorChangesContent

    @MainActor
    public var title: String {
        switch self {
        case .added:
            return AppStrings.inspectorChangesSortAddedTitle
        case .modified:
            return AppStrings.inspectorChangesSortModifiedTitle
        }
    }

    public var systemImage: String {
        switch self {
        case .added:
            return AppSymbols.changeAdded
        case .modified:
            return AppSymbols.changeModified
        }
    }

    public var accessibilityID: String {
        switch self {
        case .added:
            return AppAccessibilityIDs.inspectorChangesSortAdded
        case .modified:
            return AppAccessibilityIDs.inspectorChangesSortModified
        }
    }
}

// MARK: - Artifacts: Типы артефактов агента (AgentArtifactKind -> InspectorSortCriterion)

extension AgentArtifactKind: InspectorSortCriterion {
    public static let resetAccessibilityID = AppAccessibilityIDs.inspectorArtifactsSortAll
    public static let sortBarAccessibilityID = AppAccessibilityIDs.inspectorArtifactsSortBar
    public static let contentAccessibilityID = AppAccessibilityIDs.inspectorArtifactsContent

    @MainActor
    public var title: String {
        switch self {
        case .plan:
            return AppStrings.inspectorArtifactsSortPlanTitle
        case .walkthrough:
            return AppStrings.inspectorArtifactsSortWalkthroughTitle
        case .image:
            return AppStrings.inspectorArtifactsSortImageTitle
        case .attachment:
            return AppStrings.inspectorArtifactsSortAttachmentTitle
        }
    }

    public var systemImage: String {
        switch self {
        case .plan:
            return AppSymbols.artifactPlan
        case .walkthrough:
            return AppSymbols.artifactWalkthrough
        case .image:
            return AppSymbols.artifactImage
        case .attachment:
            return AppSymbols.artifactAttachment
        }
    }

    public var accessibilityID: String {
        switch self {
        case .plan:
            return AppAccessibilityIDs.inspectorArtifactsSortPlan
        case .walkthrough:
            return AppAccessibilityIDs.inspectorArtifactsSortWalkthrough
        case .image:
            return AppAccessibilityIDs.inspectorArtifactsSortImage
        case .attachment:
            return AppAccessibilityIDs.inspectorArtifactsSortAttachment
        }
    }
}
