//
//  WorkspaceViewModel+BrowserSandbox.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Шов взаимодействия WorkspaceViewModel с защищённым браузером [SA-4] Browser: состояние Human-in-the-Loop Handoff, открытие живого AgentBrowserModalView в 1 клик и продолжение работы агента (con-runtime-hardened-browser AC-7, AC-8 / SRP)
//

import Foundation

extension WorkspaceViewModel {
    /// Показывает, наделён ли текущий выбранный субагент браузерными инструментами (`[SA-4] Browser` — декларативно из `SystemHarness`, `Zero-Hardcode`).
    public var isSelectedAgentBrowserSubagent: Bool {
        guard selectedAgent.isSubAgent else { return false }
        return systemHarnessProvider
            .roleSpec(for: selectedAgent)
            .allowedToolKinds
            .contains(where: \.isBrowserTool)
    }

    /// Синхронизирует состояние ожидания ручного вмешательства в браузер (`SSO` / `2FA` / оплата / `CAPTCHA`) из `WorkspaceRuntimeCoordinator` (`AC-7`).
    public func applyPendingBrowserHandoff(_ state: BrowserHumanHandoffState?) {
        pendingBrowserHandoff = state
    }

    /// Запрашивает открытие модального окна `AgentBrowserModalView` (опционально сразу включая `Interactive Takeover` из баннера `Handoff` — `AC-7`, `AC-8`).
    public func requestOpenBrowserViewer(enableInteractiveTakeover: Bool = false) {
        onOpenBrowserViewerRequested?(enableInteractiveTakeover)
    }

    /// Снимает блокировку `Human-in-the-Loop Handoff` и возобновляет ход агента с актуальными активными хуками (`AC-7`).
    public func requestResumeBrowserHandoff() {
        pendingBrowserHandoff = nil
        let hookTileIDs = activeSession.activeHookTileIDs
        onResumeBrowserHandoffRequested?(hookTileIDs)
    }
}
