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

    /// Детерминированно проецирует 3-зонную обсерваторию с учётом привязанных к слотам `[THK]/[DEC]/[EXC]` моделей.
    func telemetryObservatory(
        models: [LLMModelDescriptor],
        referenceDate: Date = Date()
    ) -> TelemetryObservatorySnapshot {
        let modelsByID = Dictionary(uniqueKeysWithValues: models.map { ($0.id, $0) })
        var boundModelsBySlot: [AgentModelModuleKind: LLMModelDescriptor] = [:]
        for slot in AgentModelModuleKind.allCases {
            if let primaryID = modelChain(for: .mainAgent, slot: slot).first,
               let descriptor = modelsByID[primaryID] {
                boundModelsBySlot[slot] = descriptor
            }
        }

        return TelemetryObservatoryProjectionEngine.project(
            telemetryByAgent: telemetryByAgent,
            boundModelsBySlot: boundModelsBySlot,
            allModels: models,
            rateLimitsByModelKey: modelRateLimitsByKey,
            groupingMode: telemetryGroupingMode,
            selectedTurnID: selectedTelemetryTurnID,
            selectedModelKey: selectedTelemetryModelKey,
            pinnedModelKeys: pinnedTelemetryModelKeys,
            orderedModelKeys: orderedTelemetryModelKeys,
            undoRollbacksCount: sessionUndoRollbacksCount,
            referenceDate: referenceDate
        )
    }

    /// Переключает режим сегментации столбцов верхнего графика (`Агенты` ↔ `Модели`).
    func setTelemetryGroupingMode(_ mode: TelemetryChartGroupingMode) {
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

    /// Обновляет ход, над которым в данный момент находится курсор пользователя.
    func setHoveredTelemetryTurn(_ turnID: UUID?) {
        hoveredTelemetryTurnID = turnID
    }

    /// Переключает подсветку конкретной модели на верхнем графике при клике на карточку кольца.
    func toggleTelemetryModelFilter(_ modelKey: String) {
        if selectedTelemetryModelKey == modelKey {
            selectedTelemetryModelKey = nil
        } else {
            selectedTelemetryModelKey = modelKey
        }
    }

    /// Сохраняет свежий эфемерный снимок rate-limit квот модели (с сохранением накопленного failoverCount).
    func applyModelRateLimit(_ snapshot: LLMProviderRateLimitSnapshot) {
        let previousFailovers = modelRateLimitsByKey[snapshot.modelKey]?.failoverCount ?? 0
        let merged = LLMProviderRateLimitSnapshot(
            modelKey: snapshot.modelKey,
            updatedAt: snapshot.updatedAt,
            requestsLimit: snapshot.requestsLimit,
            requestsRemaining: snapshot.requestsRemaining,
            requestsResetAt: snapshot.requestsResetAt,
            tokensLimit: snapshot.tokensLimit,
            tokensRemaining: snapshot.tokensRemaining,
            tokensResetAt: snapshot.tokensResetAt,
            cooldownUntil: snapshot.cooldownUntil,
            isRateLimited429: snapshot.isRateLimited429,
            failoverCount: max(previousFailovers, snapshot.failoverCount),
            source: snapshot.source
        )
        modelRateLimitsByKey[snapshot.modelKey] = merged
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
