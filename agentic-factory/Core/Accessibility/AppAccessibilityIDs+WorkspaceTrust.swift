//
//  AppAccessibilityIDs+WorkspaceTrust.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Типизированные идентификаторы доступности для баннера доверия к рабочей области и карточки доверия проекта в Settings (AC-13 / Zero Magic Strings)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Контур доверия к репозиторию (Workspace Trust Gate — AC-13)

    static let workspaceTrustBanner = "workspace.trustBanner"
    static let workspaceTrustApproveButton = "workspace.trustBanner.approve"
    static let workspaceTrustStayRestrictedButton = "workspace.trustBanner.stayRestricted"
    static let settingsProjectTrustCard = "settings.project.trustCard"
    static let settingsProjectTrustToggle = "settings.project.trustToggle"
    static let settingsProjectPathText = "settings.project.pathText"
}
