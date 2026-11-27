// ABOUTME: Domain/Contracts/ModelDailyQuotaContracts.swift
// ROLE: Чистый потокобезопасный контракт персистентного суточного учёта запросов RPD моделей LLM.
// BOUNDARIES: Запрещены файловый I/O, зависимости от UI, @MainActor и сетевых клиентов.
// CONTEXT: Контракт суточных квот между слоем персистенции EngineSandbox и координатором квот EngineRuntime.

package import Foundation

/// Потокобезопасный контракт персистентного суточного учёта запросов (RPD) моделей LLM по календарным дням UTC.
package protocol ModelDailyQuotaStoring: Sendable {
    /// Возвращает число выполненных запросов модели за текущий календарный день UTC.
    func dailyUsedCount(for modelKey: String, at now: Date) -> Int

    /// Атомарно увеличивает суточный счётчик запросов модели и возвращает обновлённое значение.
    @discardableResult
    func incrementDailyUsage(for modelKey: String, at now: Date) -> Int

    /// Вручную сбрасывает суточный счётчик запросов указанной модели.
    func resetDailyUsage(for modelKey: String, at now: Date)

    /// Вычисляет момент ближайшего сброса суточной квоты (`00:00:00 UTC` следующего дня).
    func nextUTCResetDate(after now: Date) -> Date
}

package extension ModelDailyQuotaStoring {
    func dailyUsedCount(for modelKey: String) -> Int {
        dailyUsedCount(for: modelKey, at: Date())
    }

    @discardableResult
    func incrementDailyUsage(for modelKey: String) -> Int {
        incrementDailyUsage(for: modelKey, at: Date())
    }

    func resetDailyUsage(for modelKey: String) {
        resetDailyUsage(for: modelKey, at: Date())
    }

    func nextUTCResetDate() -> Date {
        nextUTCResetDate(after: Date())
    }
}
