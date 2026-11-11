//
//  AgentBrowserViewModel.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/BrowserViewer
//  Реактивная @Observable ViewModel модального окна защищённого браузера [SA-4] (AgentBrowserModalView): синхронизация <browser_host_facts>, переключение Interactive Takeover, ручной скриншот в SessionArtifactStore и возврат управления Resume Agent (con-runtime-hardened-browser AC-7, AC-8 / SRP / @MainActor)
//

import Foundation
import Observation

/// Изолированная модель состояния живого модального окна защищённого браузера `AgentBrowserModalView` (`AC-7`, `AC-8`).
@Observable
@MainActor
public final class AgentBrowserViewModel {
    private static let savedBadgeResetNanoseconds: UInt64 = 1_800_000_000

    public private(set) var hostFacts: BrowserHostFactsSnapshot = BrowserHostFactsSnapshot()
    public private(set) var pendingHandoff: BrowserHumanHandoffState?
    public private(set) var isInteractiveTakeoverEnabled: Bool = false
    public private(set) var isCapturingScreenshot: Bool = false
    public private(set) var didJustSaveScreenshot: Bool = false
    public private(set) var activeWebViewSession: (any HardenedWebViewProviding)?

    @ObservationIgnored public var onSetInteractiveTakeover: ((Bool) -> Void)?
    @ObservationIgnored public var onCaptureScreenshot: (() async -> AgentArtifactItem?)?
    @ObservationIgnored public var onResumeAgentAfterHandoff: (() async -> Void)?
    @ObservationIgnored public var onDismiss: (() -> Void)?
    @ObservationIgnored private var screenshotBadgeResetTask: Task<Void, Never>?

    public init() {}

    // MARK: - Вычисляемые свойства представления

    public var displayAddressText: String {
        if let currentURL = hostFacts.currentURL?.trimmedNonEmpty {
            return currentURL
        }
        return AppStrings.browserViewerAddressPlaceholder
    }

    public var horizonMode: BrowserNetworkHorizonMode {
        hostFacts.horizonMode
    }

    public var isExternalWebHorizon: Bool {
        if case .externalWeb = hostFacts.horizonMode {
            return true
        }
        return false
    }

    // MARK: - Конфигурация и реактивная синхронизация из WorkspaceRuntimeCoordinator

    public func configure(
        webViewSession: (any HardenedWebViewProviding)?,
        hostFacts: BrowserHostFactsSnapshot?,
        pendingHandoff: BrowserHumanHandoffState?,
        enableInteractiveTakeoverImmediately: Bool = false
    ) {
        self.activeWebViewSession = webViewSession
        self.hostFacts = hostFacts ?? webViewSession?.hostFacts ?? BrowserHostFactsSnapshot()
        self.pendingHandoff = pendingHandoff ?? self.hostFacts.pendingHandoff
        self.didJustSaveScreenshot = false

        let resolvedTakeover = enableInteractiveTakeoverImmediately
            || (webViewSession?.isInteractiveTakeoverEnabled ?? false)
        self.isInteractiveTakeoverEnabled = resolvedTakeover
        if enableInteractiveTakeoverImmediately {
            webViewSession?.setInteractiveTakeoverEnabled(true)
            onSetInteractiveTakeover?(true)
        }
    }

    public func applyHostFacts(_ updatedFacts: BrowserHostFactsSnapshot?) {
        if let updatedFacts {
            hostFacts = updatedFacts
            if let factsHandoff = updatedFacts.pendingHandoff, pendingHandoff == nil {
                pendingHandoff = factsHandoff
            }
        } else if activeWebViewSession == nil {
            hostFacts = BrowserHostFactsSnapshot()
        }
        if let session = activeWebViewSession {
            isInteractiveTakeoverEnabled = session.isInteractiveTakeoverEnabled
        }
    }

    public func applyPendingHandoff(_ handoff: BrowserHumanHandoffState?) {
        pendingHandoff = handoff
        if handoff == nil, let session = activeWebViewSession {
            isInteractiveTakeoverEnabled = session.isInteractiveTakeoverEnabled
        }
    }

    // MARK: - Пользовательские команды тулбара модального окна (AC-7, AC-8)

    public func setInteractiveTakeover(_ isEnabled: Bool) {
        guard isInteractiveTakeoverEnabled != isEnabled else { return }
        isInteractiveTakeoverEnabled = isEnabled
        activeWebViewSession?.setInteractiveTakeoverEnabled(isEnabled)
        onSetInteractiveTakeover?(isEnabled)
    }

    public func captureScreenshotToArtifacts() async {
        guard !isCapturingScreenshot else { return }
        isCapturingScreenshot = true
        defer { isCapturingScreenshot = false }

        let captured = await onCaptureScreenshot?()
        if let sessionFacts = activeWebViewSession?.hostFacts {
            hostFacts = sessionFacts
        }
        guard captured != nil else { return }

        didJustSaveScreenshot = true
        screenshotBadgeResetTask?.cancel()
        screenshotBadgeResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: Self.savedBadgeResetNanoseconds)
            guard !Task.isCancelled else { return }
            self?.didJustSaveScreenshot = false
        }
    }

    public func resumeAgentAfterHandoff() async {
        isInteractiveTakeoverEnabled = false
        pendingHandoff = nil
        await onResumeAgentAfterHandoff?()
        onDismiss?()
    }
}
