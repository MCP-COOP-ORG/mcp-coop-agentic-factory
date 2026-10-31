//
//  InspectorSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/Inspector/Models
//  Контракт критерия сортировки вкладок инспектора InspectorSortCriterion и адаптация категорий Artifacts (Clean Architecture / SOLID / DRY)
//

import SwiftUI

/// Специализированный контракт критерия сортировки вкладки инспектора,
/// инкапсулирующий идентификаторы доступности самой панели, кнопки сброса, контентной области и строк элементов (SRP / Zero Boilerplate).
public protocol InspectorSortCriterion: AppSortCriterion {
    static var resetAccessibilityID: String { get }
    static var sortBarAccessibilityID: String { get }
    static var contentAccessibilityID: String { get }
    static var rowAccessibilityPrefix: String { get }
    var rowAccessibilityID: String { get }
}

public extension InspectorSortCriterion {
    static var rowAccessibilityPrefix: String { "" }
    var rowAccessibilityID: String { accessibilityID }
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
