//
//  AgentArtifactsSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/AgentArtifacts/Models
//  Адаптация доменной категории артефактов (AgentArtifactKind) к универсальной капсуле сортировки и заголовкам групп инспектора (SOLID / Open-Closed / DRY)
//

import SwiftUI

extension AgentArtifactKind: InspectorSortCriterion {
    public static let resetAccessibilityID = AppAccessibilityIDs.inspectorArtifactsSortAll
    public static let resetSystemImage = AppSymbols.tabArtifacts
    public static let sortBarAccessibilityID = AppAccessibilityIDs.inspectorArtifactsSortBar
    public static let contentAccessibilityID = AppAccessibilityIDs.inspectorArtifactsContent
    public static let rowAccessibilityPrefix = AppAccessibilityIDs.inspectorArtifactsRowPrefix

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

    public var rowAccessibilityID: String {
        switch self {
        case .plan:
            return AppAccessibilityIDs.inspectorArtifactsRowPlan
        case .walkthrough:
            return AppAccessibilityIDs.inspectorArtifactsRowWalkthrough
        case .image:
            return AppAccessibilityIDs.inspectorArtifactsRowImage
        case .attachment:
            return AppAccessibilityIDs.inspectorArtifactsRowAttachment
        }
    }

    /// Стабильный идентификатор шапки раскрывающейся группы категории для Accessibility и XCUITest.
    public var groupHeaderAccessibilityID: String {
        "\(AppAccessibilityIDs.inspectorArtifactsGroupHeaderPrefix)\(rawValue)"
    }
}

// MARK: - PromptContextAttachmentMode + UI Presentation

/// Визуальные и локализованные атрибуты режимов прикрепления контекста (`+ Add Context`).
extension PromptContextAttachmentMode {
    /// Локализованный заголовок пункта меню (`Files` / `Images`).
    @MainActor
    public var title: String {
        switch self {
        case .files:
            return AppStrings.workspacePromptAddContextFilesTitle
        case .images:
            return AppStrings.workspacePromptAddContextImagesTitle
        }
    }

    /// Системная иконка SF Symbols для пункта меню.
    public var systemImage: String {
        switch self {
        case .files:
            return AppSymbols.artifactAttachment
        case .images:
            return AppSymbols.artifactImage
        }
    }

    /// Идентификатор доступности для UI-тестирования.
    public var accessibilityID: String {
        switch self {
        case .files:
            return AppAccessibilityIDs.workspacePromptAddContextFilesOption
        case .images:
            return AppAccessibilityIDs.workspacePromptAddContextImagesOption
        }
    }
}

