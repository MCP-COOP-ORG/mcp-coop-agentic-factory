//
//  WorkspaceRuntimeCoordinator+MicroVMShadow.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Координация гибридной политики маршрутизации песочницы (`SandboxRoutingPolicy`), жизненного цикла образа `Micro-VM` (`MicroVMImageStoring` + `MicroVMStandbyPooling`) и ревью спекулятивной файловой дельты APFS CoW (`ShadowWorkspaceDryRunning`) для `Settings` и `Workspace` (SDD con-runtime-microvm-shadow AC-1..AC-8 / SRP / DIP / Sendable)
//

import Foundation

extension WorkspaceRuntimeCoordinator {
    private enum MicroVMShadowLogMessages {
        static let prefix = "[SANDBOX]"
        static func runtimeInstalled(bytes: Int64) -> String {
            "\(prefix) Micro-VM runtime image verified and activated (\(bytes) bytes)."
        }
        static func runtimeInstallFailed(reason: String) -> String {
            "\(prefix) Micro-VM runtime installation failed: \(reason)"
        }
        static let runtimeRemoved = "\(prefix) Micro-VM runtime image removed and warm VM pool shut down."
        static func shadowStaged(delta: ShadowExecutionDelta) -> String {
            "\(prefix) Shadow CoW dry-run staged (+\(delta.createdCount) ~\(delta.modifiedCount) -\(delta.deletedCount)) for command: \(delta.commandLine)"
        }
        static func shadowApplied(count: Int) -> String {
            "\(prefix) Applied \(count) staged Shadow CoW file change(s) to live workspace."
        }
        static func shadowApplyFailed(reason: String) -> String {
            "\(prefix) Failed to apply Shadow CoW delta: \(reason)"
        }
        static let shadowDiscarded = "\(prefix) Discarded staged Shadow CoW workspace without modifying live files."
    }

    // MARK: - Политика гибридной маршрутизации песочницы (AC-5, AC-7)

    /// Обновляет политику маршрутизации песочницы (`Auto Hybrid` / `Seatbelt Only` / `Prefer Micro-VM`),
    /// сохраняет выбор в `AppProfileStoring` и уведомляет подписчиков `Settings -> Execution & Security` (`AC-5`, `AC-7`).
    public func setSandboxRoutingPolicy(_ policy: SandboxRoutingPolicy) {
        let didChange = (sandboxRoutingPolicy != policy)
        sandboxRoutingPolicy = policy
        var store = profileStore
        store.sandboxRoutingPolicy = policy
        if didChange {
            onSandboxRoutingPolicyDidChange?(policy)
        }
    }

    // MARK: - Жизненный цикл образа и прогресса Micro-VM Runtime (AC-1, AC-3, AC-7)

    /// Запускает фоновую подписку на `AsyncStream<MicroVMRuntimeStatus>` из `MicroVMImageStoring`
    /// для реактивного обновления карточки `Settings -> Execution & Security` без опроса по таймеру (`AC-1`, `AC-7`).
    func configureMicroVMAndShadowHandlers() {
        microVMStatusObservationTask?.cancel()
        let store = microVMImageStore
        microVMStatusObservationTask = Task { @MainActor [weak self] in
            let initial = await store.currentStatus()
            self?.applyObservedMicroVMStatus(initial)
            let stream = await store.observeStatus()
            for await nextStatus in stream {
                if Task.isCancelled { break }
                self?.applyObservedMicroVMStatus(nextStatus)
            }
        }
    }

    /// Принудительно перечитывает актуальный статус локального образа `Micro-VM` из `MicroVMImageStoring` (`AC-1`, `AC-7`).
    public func refreshMicroVMRuntimeStatus() async {
        let latest = await microVMImageStore.currentStatus()
        applyObservedMicroVMStatus(latest)
    }

    /// Запускает загрузку и криптографическую `SHA-256` верификацию гостевого образа `Micro-VM` по требованию (`Download Runtime` / `Retry` — `AC-1`, `AC-7`).
    public func downloadMicroVMRuntime(
        descriptor: MicroVMImageDescriptor = .defaultDescriptor,
        actorTag: AgentActorTag = .mainAgent
    ) async {
        do {
            let installed = try await microVMImageStore.installImage(
                descriptor: descriptor,
                onProgress: nil
            )
            await refreshMicroVMRuntimeStatus()
            try? await kernel.emitRuntimeLog(
                level: .success,
                actorTag: actorTag,
                message: MicroVMShadowLogMessages.runtimeInstalled(bytes: installed.manifest.totalBytes)
            )
        } catch {
            await refreshMicroVMRuntimeStatus()
            try? await kernel.emitRuntimeLog(
                level: .error,
                actorTag: actorTag,
                message: MicroVMShadowLogMessages.runtimeInstallFailed(reason: error.localizedDescription)
            )
        }
    }

    /// Останавливает прогретый инстанс `MicroVMStandbyPooling` и атомарно удаляет установленный образ `Micro-VM` с диска (`Remove` — `AC-1`, `AC-3`, `AC-7`).
    public func removeMicroVMRuntime(actorTag: AgentActorTag = .mainAgent) async {
        await microVMStandbyPool.shutdownAll()
        try? await microVMImageStore.removeInstalledImage()
        await refreshMicroVMRuntimeStatus()
        try? await kernel.emitRuntimeLog(
            level: .info,
            actorTag: actorTag,
            message: MicroVMShadowLogMessages.runtimeRemoved
        )
    }

    private func applyObservedMicroVMStatus(_ status: MicroVMRuntimeStatus) {
        guard microVMRuntimeStatus != status else { return }
        microVMRuntimeStatus = status
        onMicroVMStatusDidChange?(status)
    }

    // MARK: - Спекулятивный теневой прогон APFS CoW и баннер ревью (AC-6, AC-8)

    /// Публикует новую ожидающую подтверждения файловую дельту `ShadowExecutionDelta` для отображения баннера ревью в `Workspace`,
    /// предварительно утилизируя предыдущий неподтверждённый теневой клон при его наличии (`AC-6`, `AC-8`).
    public func stagePendingShadowDelta(
        _ delta: ShadowExecutionDelta,
        actorTag: AgentActorTag = .mainAgent
    ) async {
        if let previous = pendingShadowExecutionDelta, previous.id != delta.id {
            await shadowDryRunService.discardShadowWorkspace(previous)
        }
        pendingShadowExecutionDelta = delta
        onPendingShadowDeltaDidChange?(delta)
        try? await kernel.emitRuntimeLog(
            level: .warning,
            actorTag: actorTag,
            message: MicroVMShadowLogMessages.shadowStaged(delta: delta)
        )
    }

    /// Синхронизирует `ReadCacheStore`, `ContextGraph` и список изменений `Inspector -> Changes` после автоматического коммита безопасной малой дельты (`AC-6`).
    func handleAutoCommittedShadowDelta(_ delta: ShadowExecutionDelta) async {
        kernel.readCacheStore.invalidateSession(delta.sessionID)
        refreshActiveSessionContextGraph()
        await refreshActiveSessionChanges()
    }

    /// Атомарно переносит подтверждённую пользователем дельту из теневого клона в живой воркспейс (`Apply` — `AC-6`, `AC-8`),
    /// удаляет теневой каталог и обновляет `Inspector -> Changes` и граф контекста.
    @discardableResult
    public func applyPendingShadowDelta(
        actorTag: AgentActorTag = .mainAgent
    ) async -> Bool {
        guard let delta = pendingShadowExecutionDelta,
              let authority = activeAuthority else {
            return false
        }
        do {
            try await shadowDryRunService.commitDeltaToWorkspace(
                delta,
                liveWorkspaceRootURL: authority.rootDirectoryURL
            )
            pendingShadowExecutionDelta = nil
            onPendingShadowDeltaDidChange?(nil)
            kernel.readCacheStore.invalidateSession(authority.sessionID)
            refreshActiveSessionContextGraph()
            await refreshActiveSessionChanges()
            try? await kernel.emitRuntimeLog(
                level: .success,
                actorTag: actorTag,
                message: MicroVMShadowLogMessages.shadowApplied(count: delta.totalChangedFilesCount)
            )
            return true
        } catch {
            try? await kernel.emitRuntimeLog(
                level: .error,
                actorTag: actorTag,
                message: MicroVMShadowLogMessages.shadowApplyFailed(reason: "\(error)")
            )
            return false
        }
    }

    /// Отклоняет ожидающую теневую дельту и физически удаляет клон `~/.mcp-coop/sandbox/shadow/<UUID>` без касания живых файлов (`Discard` — `AC-6`, `AC-8`).
    public func discardPendingShadowDelta(
        actorTag: AgentActorTag = .mainAgent
    ) async {
        guard let delta = pendingShadowExecutionDelta else {
            return
        }
        pendingShadowExecutionDelta = nil
        onPendingShadowDeltaDidChange?(nil)
        await shadowDryRunService.discardShadowWorkspace(delta)
        try? await kernel.emitRuntimeLog(
            level: .info,
            actorTag: actorTag,
            message: MicroVMShadowLogMessages.shadowDiscarded
        )
    }

    /// Формирует построчный предпросмотр диффа (`AgentChangedFileItem` + `AgentFileDiffDocument`) между живым воркспейсом и теневым клоном для `View Diff` (`AC-8`).
    public func buildPendingShadowDiffPreview() async -> (
        changedFiles: [AgentChangedFileItem],
        documentsByPath: [String: AgentFileDiffDocument]
    ) {
        guard let delta = pendingShadowExecutionDelta,
              let authority = activeAuthority else {
            return ([], [:])
        }
        return await shadowDryRunService.makeDiffPreview(
            for: delta,
            liveWorkspaceRootURL: authority.rootDirectoryURL
        )
    }

    /// Сбрасывает и удаляет устаревший теневой клон при переключении активной сессии чата.
    func clearStalePendingShadowDeltaIfNeeded(for activeSessionID: UUID) async {
        guard let delta = pendingShadowExecutionDelta,
              delta.sessionID != activeSessionID else {
            return
        }
        pendingShadowExecutionDelta = nil
        onPendingShadowDeltaDidChange?(nil)
        await shadowDryRunService.discardShadowWorkspace(delta)
    }
}
