//
//  AppAccessibilityIDs+MicroVMShadow.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Идентификаторы доступности для карточки «Sandbox & Micro-VM Runtime» в GeneralSettingsView и баннера ревью теневого прогона WorkspaceShadowRunReviewBannerView (SDD con-runtime-microvm-shadow AC-7, AC-8 / Zero Magic Strings)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Карточка Sandbox & Micro-VM Runtime в Settings -> General (AC-7)

    static let settingsSandboxRuntimeCard = "settings.general.sandboxRuntimeCard"
    static let settingsSandboxRoutingPicker = "settings.general.sandboxRoutingPicker"
    static let settingsMicroVMStatusBadge = "settings.general.microVMStatusBadge"
    static let settingsMicroVMDownloadButton = "settings.general.microVMDownloadButton"
    static let settingsMicroVMRemoveButton = "settings.general.microVMRemoveButton"

    // MARK: - Баннер ревью теневого прогона APFS CoW в Workspace (AC-8)

    static let workspaceShadowRunBanner = "workspace.shadowRun.banner"
    static let workspaceShadowRunInspectDiffButton = "workspace.shadowRun.inspectDiffButton"
    static let workspaceShadowRunDiscardButton = "workspace.shadowRun.discardButton"
    static let workspaceShadowRunApplyButton = "workspace.shadowRun.applyButton"
}
