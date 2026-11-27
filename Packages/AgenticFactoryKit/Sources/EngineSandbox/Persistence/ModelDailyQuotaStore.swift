// ABOUTME: EngineSandbox/Persistence/ModelDailyQuotaStore.swift
// ROLE: Потокобезопасное персистентное хранилище суточных счётчиков RPD моделей LLM в формате JSON со сбросом по UTC.
// BOUNDARIES: Запрещены сетевые запросы, блокирующие операции на @MainActor и зависимости от UI-слоя.
// CONTEXT: Реализация ModelDailyQuotaStoring в EngineSandbox поверх MutexBox и атомарного JSON-файла с правами 0o600.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасное хранилище суточных счётчиков запросов (RPD) по моделям с автосбросом в `00:00:00 UTC`.
package final class ModelDailyQuotaStore: ModelDailyQuotaStoring {
    private struct DailyQuotaLedgerSnapshot: Codable, Sendable, Equatable {
        var utcDateStamp: String
        var countsByModelKey: [String: Int]
    }

    private struct StoreState: Sendable {
        var isLoaded: Bool
        var ledger: DailyQuotaLedgerSnapshot
    }

    package let storageFileURL: URL
    private let state: MutexBox<StoreState>

    package init(
        storageFileURL: URL? = nil,
        telemetryRootURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        let resolvedURL = storageFileURL
            ?? telemetryRootURL?.appendingPathComponent(SandboxTokens.dailyModelQuotasFileName, isDirectory: false)
            ?? SandboxTokens.dailyModelQuotasFileURL(homeDirectoryURL: homeDirectoryURL)
        self.storageFileURL = resolvedURL
        self.state = MutexBox(
            StoreState(
                isLoaded: false,
                ledger: DailyQuotaLedgerSnapshot(utcDateStamp: "", countsByModelKey: [:])
            )
        )
    }

    package func dailyUsedCount(for modelKey: String, at now: Date) -> Int {
        let normalizedKey = LLMModelCapabilitiesTokens.normalizeModelKey(modelKey)
        guard !normalizedKey.isEmpty else { return 0 }
        return state.withLock { storeState in
            ensureLoadedAndCurrentDay(&storeState, at: now)
            return max(0, storeState.ledger.countsByModelKey[normalizedKey] ?? 0)
        }
    }

    @discardableResult
    package func incrementDailyUsage(for modelKey: String, at now: Date) -> Int {
        let normalizedKey = LLMModelCapabilitiesTokens.normalizeModelKey(modelKey)
        guard !normalizedKey.isEmpty else { return 0 }
        return state.withLock { storeState in
            ensureLoadedAndCurrentDay(&storeState, at: now)
            let updatedCount = max(0, storeState.ledger.countsByModelKey[normalizedKey] ?? 0) + 1
            storeState.ledger.countsByModelKey[normalizedKey] = updatedCount
            persist(storeState.ledger)
            return updatedCount
        }
    }

    package func resetDailyUsage(for modelKey: String, at now: Date) {
        let normalizedKey = LLMModelCapabilitiesTokens.normalizeModelKey(modelKey)
        guard !normalizedKey.isEmpty else { return }
        state.withLock { storeState in
            ensureLoadedAndCurrentDay(&storeState, at: now)
            if storeState.ledger.countsByModelKey.removeValue(forKey: normalizedKey) != nil {
                persist(storeState.ledger)
            }
        }
    }

    package func nextUTCResetDate(after now: Date) -> Date {
        let calendar = Self.utcCalendar
        let startOfToday = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: 1, to: startOfToday)
            ?? startOfToday.addingTimeInterval(TimeInterval(SharedUnitTokens.secondsPerDay))
    }

    // MARK: - Приватные хелперы персистенции и UTC-сброса

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private static func utcDayStamp(for date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
    }

    private func ensureLoadedAndCurrentDay(_ storeState: inout StoreState, at now: Date) {
        let currentDayStamp = Self.utcDayStamp(for: now)
        if !storeState.isLoaded {
            let loaded = (try? SandboxTokens.loadJSONConfig(
                from: storageFileURL,
                defaultValue: DailyQuotaLedgerSnapshot(utcDateStamp: currentDayStamp, countsByModelKey: [:])
            )) ?? DailyQuotaLedgerSnapshot(utcDateStamp: currentDayStamp, countsByModelKey: [:])
            storeState.ledger = loaded
            storeState.isLoaded = true
        }

        if storeState.ledger.utcDateStamp != currentDayStamp {
            let hadPriorUsage = !storeState.ledger.countsByModelKey.isEmpty
            storeState.ledger = DailyQuotaLedgerSnapshot(utcDateStamp: currentDayStamp, countsByModelKey: [:])
            if hadPriorUsage {
                persist(storeState.ledger)
            }
        }
    }

    private func persist(_ ledger: DailyQuotaLedgerSnapshot) {
        try? SandboxTokens.saveJSONConfig(ledger, to: storageFileURL)
        try? SandboxTokens.ensureOwnerOnlyFilePermissions(at: storageFileURL)
    }
}
