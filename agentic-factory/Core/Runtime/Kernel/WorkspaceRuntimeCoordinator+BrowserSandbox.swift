//
//  WorkspaceRuntimeCoordinator+BrowserSandbox.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Интеграция изолированного браузерного контура [SA-4] Browser с WorkspaceRuntimeCoordinator: управление сессиями WKWebView, Interactive Takeover, ручными скриншотами в SessionArtifactStore и циклом Human Handoff -> Resume Agent (con-runtime-hardened-browser AC-1, AC-6, AC-7, AC-8 / SRP / @MainActor)
//

import Foundation

extension WorkspaceRuntimeCoordinator {
    private enum BrowserCoordinatorTokens {
        static let resumePromptPrefix = "Interactive browser verification completed for "
        static let resumePromptInfix = " ("
        static let resumePromptSuffix = "). Delegate to 'browser' (SA-4) with reset_context: false to inspect the updated page state and continue the task."
        static let handoffLogPrefix = "[SA-4 Browser Handoff] Paused for user takeover ("
        static let handoffLogOriginInfix = ") at "
    }

    // MARK: - Привязка событий BrowserSessionRegistry к состоянию координатора (AC-6, AC-7, AC-8)

    internal func configureBrowserSandboxHandlers() {
        browserSessionRegistry.onHandoffTriggered = { [weak self] sessionID, state in
            self?.recordPendingBrowserHandoff(state, for: sessionID)
        }

        browserSessionRegistry.onHostFactsUpdated = { [weak self] sessionID, facts in
            guard let self, self.activeSessionID == sessionID else { return }
            self.onBrowserHostFactsDidChange?(facts)
        }

        browserSessionRegistry.onArtifactProduced = { [weak self] sessionID, item, actorTag in
            guard let self else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.activeSessionID == sessionID {
                    try? await self.kernel.recordArtifact(item, actorTag: actorTag)
                    await self.refreshActiveSessionArtifacts()
                }
            }
        }
    }

    // MARK: - Доступ к активной сессии браузера и фактам <browser_host_facts> (AC-6, AC-8)

    /// Возвращает контроллер сессии браузера текущего активного чата (если он уже был инициализирован).
    public func activeBrowserSession() -> (any HardenedWebViewSessionControlling)? {
        guard let sessionID = activeSessionID else { return nil }
        return browserSessionRegistry.session(for: sessionID)
    }

    /// Возвращает живой провайдер `WKWebView` текущего активного чата для `AgentBrowserModalView` (`AC-8`).
    public func activeBrowserWebViewSession() -> (any HardenedWebViewProviding)? {
        guard let sessionID = activeSessionID else { return nil }
        return browserSessionRegistry.webViewSession(for: sessionID)
    }

    /// Лениво создаёт или возвращает провайдер `WKWebView` для активной сессии чата (`Open Browser` в UI — `AC-8`).
    @discardableResult
    public func ensureActiveBrowserWebViewSession(
        horizonMode: BrowserNetworkHorizonMode? = nil
    ) async -> (any HardenedWebViewProviding)? {
        guard let sessionID = activeSessionID else { return nil }
        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)
        let session = try? await browserSessionRegistry.prepareSession(
            sessionID: sessionID,
            actorTag: browserActor,
            requestedHorizonMode: horizonMode
        )
        if let session {
            onBrowserHostFactsDidChange?(session.hostFacts)
        }
        return session as? any HardenedWebViewProviding
    }

    /// Актуальный слепок верифицированных фактов `<browser_host_facts>` для активного чата (`nil`, если браузер ещё не открывался).
    public var activeBrowserHostFacts: BrowserHostFactsSnapshot? {
        guard let sessionID = activeSessionID else { return nil }
        return browserSessionRegistry.hostFacts(for: sessionID)
    }

    /// Показывает, включён ли пользовательский режим `Interactive Takeover` для активной сессии браузера (`AC-7`, `AC-8`).
    public var isBrowserInteractiveTakeoverEnabled: Bool {
        activeBrowserSession()?.isInteractiveTakeoverEnabled ?? false
    }

    /// Переключает режим `Interactive Takeover` (разблокируя прямой ввод мыши и клавиатуры пользователя в `AgentBrowserModalView` — `AC-7`, `AC-8`).
    public func setBrowserInteractiveTakeover(_ isEnabled: Bool) {
        guard let session = activeBrowserSession() else { return }
        session.setInteractiveTakeoverEnabled(isEnabled)
        onBrowserHostFactsDidChange?(session.hostFacts)
    }

    /// Сохраняет ручной PNG-скриншот текущего окна браузера напрямую в карантинный `SessionArtifactStore` и обновляет `Inspector -> Artifacts` (`AC-8`).
    @discardableResult
    public func captureActiveBrowserScreenshotToArtifacts() async -> AgentArtifactItem? {
        guard let sessionID = activeSessionID else { return nil }
        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)
        guard let session = try? await browserSessionRegistry.prepareSession(
            sessionID: sessionID,
            actorTag: browserActor
        ) else {
            return nil
        }
        guard let artifact = try? await session.captureScreenshotToArtifacts(sessionID: sessionID) else {
            return nil
        }
        await Task.yield()
        await refreshActiveSessionArtifacts()
        onBrowserHostFactsDidChange?(session.hostFacts)
        return artifact
    }

    /// Подготавливает выбранные файлы во временной staging-папке сессии для одноразовой выдачи в `<input type="file">` без открытия Finder (`AC-2`).
    @discardableResult
    public func stageActiveBrowserUploadFiles(_ fileURLs: [URL]) async throws -> [URL] {
        guard let sessionID = activeSessionID else { return [] }
        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)
        let session = try await browserSessionRegistry.prepareSession(sessionID: sessionID, actorTag: browserActor)
        return try session.stageUploadFiles(fileURLs)
    }

    // MARK: - Жизненный цикл Human Handoff и возврат управления агенту (AC-7)

    /// Фиксирует паузу `Human Handoff` для указанной сессии, включает баннер `Workspace` и логирует причину остановки (`AC-7`).
    public func recordPendingBrowserHandoff(_ state: BrowserHumanHandoffState, for sessionID: UUID) {
        pendingBrowserHandoffBySession[sessionID] = state
        let browserActor = AgentActorTag.subAgent(index: SandboxTokens.browserDefaultSubagentIndex)
        let logMessage = "\(BrowserCoordinatorTokens.handoffLogPrefix)\(state.reason.rawValue)\(BrowserCoordinatorTokens.handoffLogOriginInfix)\(state.origin)"
        let logRecord = AgentRuntimeLogRecord(level: .warning, actorTag: browserActor, message: logMessage)
        emittedLogRecords.append(logRecord)
        onLogRecordEmitted?(logRecord)

        if activeSessionID == sessionID {
            onPendingBrowserHandoffDidChange?(state)
            onBrowserHostFactsDidChange?(browserSessionRegistry.hostFacts(for: sessionID))
        }
    }

    /// Скрывает баннер `Human Handoff` активной сессии без автоматического продолжения хода агента.
    public func dismissActiveBrowserHandoff() {
        guard let sessionID = activeSessionID else { return }
        pendingBrowserHandoffBySession.removeValue(forKey: sessionID)
        activeBrowserSession()?.clearPendingHandoff()
        onPendingBrowserHandoffDidChange?(nil)
        onBrowserHostFactsDidChange?(browserSessionRegistry.hostFacts(for: sessionID))
    }

    /// Завершает `Interactive Takeover` пользователя, сбрасывает блокировку `pendingHandoff` и возобновляет задачу агента (`Resume Agent` — `AC-7`).
    public func resumeAfterBrowserHandoff(
        submitContinuationPrompt: Bool = true,
        customNote: String? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async {
        guard let sessionID = activeSessionID else { return }
        let resolvedHandoff = pendingBrowserHandoffBySession.removeValue(forKey: sessionID)
        if let session = browserSessionRegistry.session(for: sessionID) {
            session.clearPendingHandoff()
            onBrowserHostFactsDidChange?(session.hostFacts)
        }
        onPendingBrowserHandoffDidChange?(nil)

        guard submitContinuationPrompt else { return }
        let originLabel = resolvedHandoff?.origin ?? (activeBrowserHostFacts?.currentOrigin ?? BrowserEnvelopeSyntaxTokens.noneLiteral)
        let reasonLabel = resolvedHandoff?.reason.rawValue ?? BrowserHumanHandoffReason.authenticationOrSSO.rawValue
        let promptText = customNote?.trimmedNonEmpty
            ?? "\(BrowserCoordinatorTokens.resumePromptPrefix)\(originLabel)\(BrowserCoordinatorTokens.resumePromptInfix)\(reasonLabel)\(BrowserCoordinatorTokens.resumePromptSuffix)"
        _ = try? await submitPrompt(
            promptText,
            actorTag: .mainAgent,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    internal func notifyActiveBrowserStateChanged() {
        onPendingBrowserHandoffDidChange?(activePendingBrowserHandoff)
        onBrowserHostFactsDidChange?(activeBrowserHostFacts)
    }

    internal func cleanupBrowserSessionState(for sessionID: UUID) async {
        let wasActive = (activeSessionID == sessionID)
        pendingBrowserHandoffBySession.removeValue(forKey: sessionID)
        await browserSessionRegistry.invalidateSession(sessionID)
        if wasActive {
            onPendingBrowserHandoffDidChange?(nil)
            onBrowserHostFactsDidChange?(nil)
        }
    }
}
