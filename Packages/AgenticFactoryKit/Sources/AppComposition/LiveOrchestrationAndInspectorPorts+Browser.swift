// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts+Browser.swift
// ROLE: Сборка браузерных замыканий BrowserSessionActionPort (takeover, закрытие, навигация, история, viewport, скриншоты, внешний браузер, сброс и resume handoff).
// BOUNDARIES: Единственное место, связывающее BrowserSessionActionPort с BrowserSessionRegistry и NSWorkspace.shared.open; без утечки AppKit в PresentationState.
// CONTEXT: Связывает действия пользовательского интерфейса браузера с BrowserSessionRegistry и EngineRuntime.

internal import AppKit
import Domain
import EngineSandbox
import Foundation
import PresentationState

extension LiveOrchestrationAndInspectorPorts {
    private enum BrowserPortTokens {
        static let resumePromptPrefix = "Manual browser handoff completed"
        static let resumePromptOriginPrefix = " for "
        static let resumePromptSuffix = ". Continue the task from the current browser state."
    }

    @MainActor
    static func makeBrowserSessionPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> BrowserSessionActionPort {
        var port = BrowserSessionActionPort()
        port.setBrowserInteractiveTakeover = { sessionID, isActive in
            services.browserSessionRegistry.session(for: sessionID)?.setInteractiveTakeoverEnabled(isActive)
            return services.browserSessionRegistry.hostFacts(for: sessionID)
        }
        port.closeBrowserSession = { sessionID in
            await services.sandboxPolicyService.cleanupBrowserSession(sessionID)
        }
        port.navigateBrowser = { sessionID, url in
            let session = try await services.browserSessionRegistry.ensureSessionForUser(sessionID: sessionID)
            try await session.navigateByUser(to: url)
            return services.browserSessionRegistry.hostFacts(for: sessionID)
        }
        port.browserGoBack = { sessionID in
            services.browserSessionRegistry.session(for: sessionID)?.goBack()
        }
        port.browserGoForward = { sessionID in
            services.browserSessionRegistry.session(for: sessionID)?.goForward()
        }
        port.browserReloadOrStop = { sessionID in
            services.browserSessionRegistry.session(for: sessionID)?.reloadOrStop()
        }
        port.setBrowserViewportPreset = { sessionID, preset in
            services.browserSessionRegistry.session(for: sessionID)?.setViewportPreset(preset)
        }
        port.captureBrowserScreenshot = { sessionID in
            guard let session = services.browserSessionRegistry.session(for: sessionID) else {
                return nil
            }
            return try await session.captureScreenshotToArtifacts(sessionID: sessionID)
        }
        port.openBrowserInDefaultBrowser = { url in
            guard let scheme = url.scheme?.lowercased(),
                  BrowserURLPolicyTokens.allowedNetworkSchemes.contains(scheme) else {
                return
            }
            NSWorkspace.shared.open(url)
        }
        port.resetBrowserEphemeralSession = { sessionID in
            await services.browserSessionRegistry.session(for: sessionID)?.resetEphemeralData()
            return services.browserSessionRegistry.hostFacts(for: sessionID)
        }
        port.resumeBrowserFromHandoff = { sessionID in
            let session = services.browserSessionRegistry.session(for: sessionID)
            let pendingOrigin = session?.hostFacts.pendingHandoff?.origin
            session?.resumeFromHandoff()
            let updatedFacts = services.browserSessionRegistry.hostFacts(for: sessionID)
            triggerResumeTurnIfIdle(coordinator: coordinator, sessionID: sessionID, origin: pendingOrigin)
            return updatedFacts
        }
        return port
    }

    @MainActor
    private static func triggerResumeTurnIfIdle(
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        origin: String?
    ) {
        guard let chatSession = coordinator.workbench?.chatSession,
              chatSession.activeManifest?.sessionID == sessionID,
              !chatSession.isTurnInFlight else {
            return
        }
        let originClause = origin.map { "\(BrowserPortTokens.resumePromptOriginPrefix)\($0)" } ?? ""
        let resumePrompt = "\(BrowserPortTokens.resumePromptPrefix)\(originClause)\(BrowserPortTokens.resumePromptSuffix)"
        Task { @MainActor in
            await chatSession.submitTurn(PromptTurnSubmission(prompt: resumePrompt))
        }
    }
}
