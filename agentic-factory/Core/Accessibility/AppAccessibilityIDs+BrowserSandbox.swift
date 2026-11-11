//
//  AppAccessibilityIDs+BrowserSandbox.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Стабильные идентификаторы доступности для модального окна AgentBrowserModalView, баннера паузы WorkspaceBrowserHandoffBannerView и кнопок быстрого открытия браузера [SA-4] (con-runtime-hardened-browser AC-7, AC-8 / Zero Magic Strings)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Живое модальное окно браузера AgentBrowserModalView (AC-8)

    static let browserViewerModal = "browserViewer.modal"
    static let browserViewerCloseButton = "browserViewer.closeButton"
    static let browserViewerAddressBar = "browserViewer.addressBar"
    static let browserViewerHorizonBadge = "browserViewer.horizonBadge"
    static let browserViewerViewportModeBadge = "browserViewer.viewportModeBadge"
    static let browserViewerTakeScreenshotButton = "browserViewer.takeScreenshotButton"
    static let browserViewerInteractiveTakeoverToggle = "browserViewer.interactiveTakeoverToggle"
    static let browserViewerResumeAgentButton = "browserViewer.resumeAgentButton"
    static let browserViewerWebViewContainer = "browserViewer.webViewContainer"
    static let browserViewerHostFactsBar = "browserViewer.hostFactsBar"

    // MARK: - Баннер Human Handoff и быстрые действия в Workspace (AC-7, AC-8)

    static let workspaceBrowserHandoffBanner = "workspace.browserHandoff.banner"
    static let workspaceBrowserHandoffOpenButton = "workspace.browserHandoff.openButton"
    static let workspaceBrowserHandoffResumeButton = "workspace.browserHandoff.resumeButton"
    static let workspaceSubagentOpenBrowserButton = "workspace.subagent.openBrowserButton"

    static func workspaceOutputStepOpenBrowserButton(id: String) -> String {
        "workspace.output.step.openBrowser.\(id)"
    }
}
