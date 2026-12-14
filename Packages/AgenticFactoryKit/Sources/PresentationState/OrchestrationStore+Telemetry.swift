// ABOUTME: PresentationState/OrchestrationStore+Telemetry.swift
// ROLE: Реактивные экшены и вычисляемая проекция 3-зонной обсерватории телеметрии в расширении OrchestrationStore.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямой файловый I/O; расчёты делегируются в Domain.
// CONTEXT: Связывает потоки телеметрии сессии, привязки моделей слотов и live rate-limits с FeatureOrchestration/Telemetry.

package import Domain
package import Foundation

package extension OrchestrationStore {
    /// Снимок 3-зонной обсерватории телеметрии без внешнего каталога моделей (использует только модели из записей
    /// шагов).
    var telemetryObservatory: TelemetryObservatorySnapshot {
        telemetryObservatory(models: [])
    }

    /// Детерминированно проецирует 3-зонную обсерваторию с учётом привязанных к слотам `[THK]/[DEC]/[EXC]` моделей
    /// (с мемоизацией в `OrchestrationTelemetryViewState`).
    func telemetryObservatory(
        models: [LLMModelDescriptor],
        referenceDate: Date = Date()
    ) -> TelemetryObservatorySnapshot {
        telemetryState.memoizedObservatory(
            models: models,
            mainAgentChains: modelChainsByAgent[.defaultRoot] ?? [:],
            referenceDate: referenceDate
        )
    }

    /// Переключает режим сегментации столбцов верхнего графика (`Агенты` ↔ `Модели`).
    func setTelemetryGroupingMode(_ mode: TelemetryChartGroupingMode) {
        guard telemetryGroupingMode != mode else { return }
        telemetryGroupingMode = mode
    }

    /// Фиксирует или снимает выбор конкретного хода (`T#N`) для трассировки шагов `[THK]/[DEC]/[EXC]`.
    func toggleTelemetryTurnSelection(_ turnID: UUID) {
        if selectedTelemetryTurnID == turnID {
            selectedTelemetryTurnID = nil
        } else {
            selectedTelemetryTurnID = turnID
        }
    }

    /// Переключает подсветку конкретной модели на верхнем графике при клике на карточку кольца.
    func toggleTelemetryModelFilter(_ modelKey: String) {
        if selectedTelemetryModelKey == modelKey {
            selectedTelemetryModelKey = nil
        } else {
            selectedTelemetryModelKey = modelKey
        }
    }

    /// Сохраняет свежий эфемерный снимок rate-limit квот модели (с сохранением накопленного failoverCount и
    /// комбинированием HTTP + локальных суточных RPD лимитов).
    func applyModelRateLimit(_ snapshot: LLMProviderRateLimitSnapshot) {
        if let existing = modelRateLimitsByKey[snapshot.modelKey] {
            modelRateLimitsByKey[snapshot.modelKey] = existing.mergingIncomingUpdate(snapshot)
        } else {
            modelRateLimitsByKey[snapshot.modelKey] = snapshot
        }
    }

    /// Вручную сбрасывает суточный счётчик `RPD` модели через порт оркестрации.
    func resetModelDailyQuota(modelKey: String) async {
        await runSessionPortAction(
            operation: { _ in try await self.port.resetModelDailyQuota(modelKey) },
            onSuccess: { _ in
                if let reset = self.modelRateLimitsByKey[modelKey]?.resettingDailyQuota() {
                    self.modelRateLimitsByKey[modelKey] = reset
                }
            }
        )
    }

    /// Регистрирует синхронный откат `Undo` в рамках активной сессии для метрик надёжности.
    func recordUndoRollback() {
        sessionUndoRollbacksCount += 1
    }

    /// Переключает закрепление (`Pin`) карточки модели с сохранением инварианта `Pinned → Unpinned`.
    func toggleTelemetryModelPin(_ modelKey: String, availableKeys: [String] = []) {
        let catalog = availableKeys.isEmpty ? telemetryObservatory.modelRings.map(\.modelKey) : availableKeys
        let updated = TelemetryModelOrderEngine.togglePin(
            modelKey,
            catalogKeys: catalog,
            orderedKeys: orderedTelemetryModelKeys,
            pinnedKeys: pinnedTelemetryModelKeys
        )
        orderedTelemetryModelKeys = updated.orderedKeys
        pinnedTelemetryModelKeys = updated.pinnedKeys
    }

    /// Перемещает карточку модели перед `targetKey` строго внутри её группы (`Pinned` или `Unpinned`).
    func moveTelemetryModel(_ sourceKey: String, before targetKey: String, availableKeys: [String] = []) {
        let catalog = availableKeys.isEmpty ? telemetryObservatory.modelRings.map(\.modelKey) : availableKeys
        let updated = TelemetryModelOrderEngine.move(
            sourceKey: sourceKey,
            before: targetKey,
            catalogKeys: catalog,
            orderedKeys: orderedTelemetryModelKeys,
            pinnedKeys: pinnedTelemetryModelKeys
        )
        orderedTelemetryModelKeys = updated.orderedKeys
        pinnedTelemetryModelKeys = updated.pinnedKeys
    }

    var latestABGuardResult: HarnessABGuardResult? {
        telemetryState.latestABGuardResult
    }

    var isRunningABGuard: Bool {
        telemetryState.isRunningABGuard
    }

    var ambientRoutineStatusByProjectID: [UUID: AmbientRoutineStatus] {
        telemetryState.ambientRoutineStatusByProjectID
    }

    /// Сохраняет последний результат локальной A/B-проверки регрессий харнесса.
    func applyABGuardResult(_ result: HarnessABGuardResult) {
        telemetryState.latestABGuardResult = result
    }

    /// Обновляет индикатор выполнения быстрой A/B-проверки харнесса.
    func setABGuardRunning(_ isRunning: Bool) {
        telemetryState.isRunningABGuard = isRunning
    }

    /// Обновляет статус фоновой ambient-рутины проверки дрейфа контекста для указанного проекта.
    func applyAmbientRoutineStatus(_ status: AmbientRoutineStatus, for projectID: UUID) {
        telemetryState.ambientRoutineStatusByProjectID[projectID] = status
    }

    /// Удаляет статус фоновой ambient-рутины при удалении проекта из каталога.
    func removeAmbientRoutineStatus(for projectID: UUID) {
        telemetryState.ambientRoutineStatusByProjectID.removeValue(forKey: projectID)
    }

    /// Теги агентов с телеметрией, отсортированные по коду актора (`[MA]`, `[SA-1]`, ...).
    var sortedTelemetryAgents: [AgentActorTag] {
        telemetryState.sortedTelemetryAgents
    }

    /// Применяет обновлённый снимок телеметрии, если он относится к активной сессии.
    func applyTelemetry(
        _ snapshot: AgentSessionTelemetrySnapshot,
        for sessionID: UUID? = nil
    ) {
        if let sessionID, sessionID != activeSessionID {
            return
        }
        telemetryState.apply(snapshot, selectedAgentTag: pipelineState.selectedAgentTag)
    }

    /// Сбрасывает интерактивные выделения обсерватории (и опционально счётчики сессии при переключении чата).
    func resetTelemetrySelections(resetSessionCounters: Bool = false) {
        selectedTelemetryTurnID = nil
        hoveredTelemetryTurnID = nil
        selectedTelemetryModelKey = nil
        if resetSessionCounters {
            modelRateLimitsByKey.removeAll()
            pinnedTelemetryModelKeys.removeAll()
            orderedTelemetryModelKeys.removeAll()
            sessionUndoRollbacksCount = 0
        }
    }
}
