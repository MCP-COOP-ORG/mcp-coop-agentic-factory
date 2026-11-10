//
//  LLMRateLimitThrottleCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/LLM
//  Потокобезопасный координатор скользящего минутного окна (RPM/TPM), пейсинга запросов, умной ротации цепочек фолбэка и кулдауна при 429 (SDD AC-13 / Clean Architecture / Swift 6 Strict Concurrency / Synchronization.Mutex / ContinuousClock / Zero Magic / 100% DRY)
//

import Foundation
import Synchronization

/// Потокобезопасный координатор защиты квот запросов к API провайдеров LLM (`SDD AC-13`).
///
/// **Why & How:**
/// В режиме `.rateLimited` многие провайдеры (OpenRouter, Google Gemini, Anthropic, DeepSeek)
/// накладывают жесткие минутные ограничения (например, `15 RPM` или `16K–250K TPM`).
/// Чтобы предотвратить блокировки и ошибки `429 Too Many Requests`, координатор реализует 3 контура защиты:
/// 1. **Скользящее 60-секундное окно (RPM / TPM):** Учитывает точное время и объём отправленных запросов за последнюю минуту.
/// 2. **Межзапросный пейсинг:** Гарантирует минимальный интервал между запросами к одной и той же модели.
/// 3. **Умная ротация и кулдаун:** При исчерпании квоты первой модели поднимает свободные модели цепочки фолбэка,
///    а при ошибке `429` активирует ступенчатый кулдаун (`15s -> 30s -> 60s`).
nonisolated public final class LLMRateLimitThrottleCoordinator: Sendable {

    // MARK: - Внутренние типы состояния (Sendable / Zero Magic)

    /// Запись об отправленном запросе в скользящем окне.
    private struct RequestEntry: Sendable {
        var timestamp: ContinuousClock.Instant
        var tokens: Int
    }

    /// Состояние дроп-лимитов и кулдауна для конкретной модели.
    private struct ModelThrottleState: Sendable {
        var entries: [RequestEntry] = []
        var lastRequestInstant: ContinuousClock.Instant?
        var cooldownUntil: ContinuousClock.Instant?
    }

    // MARK: - Константы и конфигурация

    private static let modelKeySeparator = "::"

    public let maxRequestsPerMinute: Int
    public let maxTokensPerMinute: Int
    public let minimumPacingMilliseconds: Int
    public let cooldownScheduleSeconds: [Int]
    private let nowProvider: @Sendable () -> ContinuousClock.Instant

    /// Потокобезопасное хранилище состояний моделей под защитой `Synchronization.Mutex`.
    private let state: Mutex<[String: ModelThrottleState]>

    // MARK: - Инициализация (Dependency Injection для тестов и рантайма)

    public init(
        maxRequestsPerMinute: Int = LLMRateLimitTokens.defaultSafeRequestsPerMinute,
        maxTokensPerMinute: Int = LLMRateLimitTokens.defaultSafeTokensPerMinute,
        minimumPacingMilliseconds: Int = LLMRateLimitTokens.minimumInterRequestPacingMilliseconds,
        cooldownScheduleSeconds: [Int] = LLMRateLimitTokens.retryCooldownScheduleSeconds,
        nowProvider: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.maxRequestsPerMinute = maxRequestsPerMinute
        self.maxTokensPerMinute = maxTokensPerMinute
        self.minimumPacingMilliseconds = minimumPacingMilliseconds
        self.cooldownScheduleSeconds = cooldownScheduleSeconds
        self.nowProvider = nowProvider
        self.state = Mutex([:])
    }

    // MARK: - Канонический ключ модели (Провайдер + Идентификатор)

    /// Генерирует детерминированный ключ модели для изоляции квот по реальному провайдеру и ID.
    public static func modelKey(for model: LLMModelDescriptor) -> String {
        let provider = model.provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let identifier = model.modelIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(provider)\(modelKeySeparator)\(identifier)"
    }

    /// Экземплярный метод генерации ключа модели.
    public func modelKey(for model: LLMModelDescriptor) -> String {
        Self.modelKey(for: model)
    }

    // MARK: - Контур 2: Расчёт необходимой паузы ожидания

    /// Вычисляет минимальное время ожидания перед отправкой запроса к указанной модели (`AC-13`).
    ///
    /// При `mode == .unlimited` всегда возвращает `.zero`.
    /// При `mode == .rateLimited` учитывает активный кулдаун, лимит RPM, лимит TPM и интервал пейсинга.
    public func requiredWaitDuration(
        for model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        guard mode.isRateLimited else { return .zero }
        let key = modelKey(for: model)
        let now = nowProvider()

        return state.withLock { states in
            pruneExpiredEntriesUnderLock(&states, key: key, now: now)
            return calculateWaitDurationUnderLock(
                states: states,
                key: key,
                estimatedInputTokens: estimatedInputTokens,
                now: now
            )
        }
    }

    // MARK: - Контур 3: Умная ротация цепочки фолбэка

    /// Приоритезирует модели в цепочке фолбэка с подъёмом свободных моделей при исчерпании квот (`AC-13`).
    ///
    /// Если первая модель цепочки требует ожидания, а в цепочке есть готовые модели (`wait == .zero`),
    /// готовые модели перемещаются в начало списка без задержки когнитивного шага.
    public func prioritizeChainForRateLimit(
        _ chain: [LLMModelDescriptor],
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> (prioritizedChain: [LLMModelDescriptor], rotatedFromThrottledModel: LLMModelDescriptor?) {
        guard mode.isRateLimited, chain.count > 1 else {
            return (chain, nil)
        }

        let primaryModel = chain[0]
        let primaryWait = requiredWaitDuration(for: primaryModel, estimatedInputTokens: estimatedInputTokens, mode: mode)
        guard primaryWait > .zero else {
            return (chain, nil)
        }

        var waits: [(model: LLMModelDescriptor, wait: Duration, originalIndex: Int)] = []
        for (index, model) in chain.enumerated() {
            let wait = (index == 0)
                ? primaryWait
                : requiredWaitDuration(for: model, estimatedInputTokens: estimatedInputTokens, mode: mode)
            waits.append((model: model, wait: wait, originalIndex: index))
        }

        let readyModels = waits.filter { $0.wait == .zero }
        guard !readyModels.isEmpty else {
            return (chain, nil)
        }

        let delayedModels = waits.filter { $0.wait > .zero }
            .sorted { lhs, rhs in
                if lhs.wait != rhs.wait {
                    return lhs.wait < rhs.wait
                }
                return lhs.originalIndex < rhs.originalIndex
            }

        let prioritized = readyModels.map(\.model) + delayedModels.map(\.model)
        return (prioritizedChain: prioritized, rotatedFromThrottledModel: primaryModel)
    }

    // MARK: - Резервирование слота и фиксация отправки

    /// Атомарно вычисляет задержку и резервирует слот запроса в скользящем окне (`AC-13`).
    public func acquireSlotAndReserve(
        for model: LLMModelDescriptor,
        estimatedInputTokens: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        guard mode.isRateLimited else { return .zero }
        let key = modelKey(for: model)
        let now = nowProvider()

        return state.withLock { states in
            pruneExpiredEntriesUnderLock(&states, key: key, now: now)
            let wait = calculateWaitDurationUnderLock(
                states: states,
                key: key,
                estimatedInputTokens: estimatedInputTokens,
                now: now
            )

            let reservationInstant = now + wait
            let safeTokens = max(1, estimatedInputTokens)

            var modelState = states[key] ?? ModelThrottleState()
            modelState.entries.append(RequestEntry(timestamp: reservationInstant, tokens: safeTokens))
            modelState.lastRequestInstant = reservationInstant
            states[key] = modelState

            return wait
        }
    }

    // MARK: - Обновление факта выполнения запроса

    /// Уточняет фактический расход токенов последнего запроса модели и сбрасывает активный кулдаун (`AC-13`).
    public func recordCompletedUsage(for model: LLMModelDescriptor, actualTotalTokens: Int) {
        let key = modelKey(for: model)
        state.withLock { states in
            guard var modelState = states[key] else { return }
            if !modelState.entries.isEmpty {
                let lastIndex = modelState.entries.count - 1
                modelState.entries[lastIndex].tokens = max(1, actualTotalTokens)
            }
            modelState.cooldownUntil = nil
            states[key] = modelState
        }
    }

    // MARK: - Фиксация ошибки 429 и выставление кулдауна

    /// Регистрирует попадание в лимит `429 Too Many Requests` и устанавливает дедлайн кулдауна (`AC-13`).
    public func recordRateLimitHit(
        for model: LLMModelDescriptor,
        retryAttempt: Int,
        mode: AgentAPIRateLimitMode
    ) -> Duration {
        guard mode.isRateLimited, !cooldownScheduleSeconds.isEmpty else {
            return .zero
        }

        let key = modelKey(for: model)
        let now = nowProvider()
        let clampedIndex = max(0, min(retryAttempt, cooldownScheduleSeconds.count - 1))
        let cooldownSeconds = cooldownScheduleSeconds[clampedIndex]
        let cooldownDuration = Duration.seconds(cooldownSeconds)

        state.withLock { states in
            var modelState = states[key] ?? ModelThrottleState()
            modelState.cooldownUntil = now + cooldownDuration
            states[key] = modelState
        }

        return cooldownDuration
    }

    /// Сбрасывает активный кулдаун и таймер межзапросного пейсинга модели после того, как раннер уже выждал паузу `Retry-Cooldown` (`AC-13.3`).
    public func clearCooldownAfterRetryWait(for model: LLMModelDescriptor) {
        let key = modelKey(for: model)
        state.withLock { states in
            guard var modelState = states[key] else { return }
            modelState.cooldownUntil = nil
            modelState.lastRequestInstant = nil
            if !modelState.entries.isEmpty {
                modelState.entries.removeLast()
            }
            states[key] = modelState
        }
    }

    // MARK: - Очистка состояния и диагностические методы

    /// Сбрасывает состояние всех окон, пейсинга и кулдаунов.
    public func resetAll() {
        state.withLock { states in
            states.removeAll()
        }
    }

    /// Возвращает активный дедлайн кулдауна модели (если установлен).
    public func activeCooldownDeadline(for model: LLMModelDescriptor) -> ContinuousClock.Instant? {
        let key = modelKey(for: model)
        return state.withLock { states in
            states[key]?.cooldownUntil
        }
    }

    /// Возвращает число активных записей в минутном окне для модели.
    public func recordedEntriesCount(for model: LLMModelDescriptor) -> Int {
        let key = modelKey(for: model)
        let now = nowProvider()
        return state.withLock { states in
            pruneExpiredEntriesUnderLock(&states, key: key, now: now)
            return states[key]?.entries.count ?? 0
        }
    }

    /// Возвращает суммарное число токенов в минутном окне для модели.
    public func recordedWindowTokens(for model: LLMModelDescriptor) -> Int {
        let key = modelKey(for: model)
        let now = nowProvider()
        return state.withLock { states in
            pruneExpiredEntriesUnderLock(&states, key: key, now: now)
            return states[key]?.entries.reduce(0) { $0 + $1.tokens } ?? 0
        }
    }

    // MARK: - Вспомогательные приватные методы расчёта (под Mutex)

    private func pruneExpiredEntriesUnderLock(
        _ states: inout [String: ModelThrottleState],
        key: String,
        now: ContinuousClock.Instant
    ) {
        guard var modelState = states[key] else { return }
        let windowDuration = Duration.seconds(LLMRateLimitTokens.slidingWindowSeconds)
        modelState.entries.removeAll { $0.timestamp + windowDuration <= now }

        if let cooldownUntil = modelState.cooldownUntil, cooldownUntil <= now {
            modelState.cooldownUntil = nil
        }

        states[key] = modelState
    }

    private func calculateWaitDurationUnderLock(
        states: [String: ModelThrottleState],
        key: String,
        estimatedInputTokens: Int,
        now: ContinuousClock.Instant
    ) -> Duration {
        guard let modelState = states[key] else {
            return .zero
        }

        let windowDuration = Duration.seconds(LLMRateLimitTokens.slidingWindowSeconds)
        var waitCooldown: Duration = .zero
        var waitRPM: Duration = .zero
        var waitTPM: Duration = .zero
        var waitPacing: Duration = .zero

        // 1. Проверка активного кулдауна после 429
        if let cooldownUntil = modelState.cooldownUntil, cooldownUntil > now {
            waitCooldown = cooldownUntil - now
        }

        // 2. Проверка слота RPM в 60-секундном окне
        if modelState.entries.count >= maxRequestsPerMinute {
            let blockingIndex = modelState.entries.count - maxRequestsPerMinute
            let freeInstant = modelState.entries[blockingIndex].timestamp + windowDuration
            if freeInstant > now {
                waitRPM = freeInstant - now
            }
        }

        // 3. Проверка слота TPM в 60-секундном окне
        let safeEstimatedTokens = max(1, estimatedInputTokens)
        let currentWindowTokens = modelState.entries.reduce(0) { $0 + $1.tokens }
        if !modelState.entries.isEmpty && currentWindowTokens + safeEstimatedTokens > maxTokensPerMinute {
            var remainingTokens = currentWindowTokens
            var neededFreeInstant: ContinuousClock.Instant?
            for entry in modelState.entries {
                remainingTokens -= entry.tokens
                if remainingTokens + safeEstimatedTokens <= maxTokensPerMinute {
                    neededFreeInstant = entry.timestamp + windowDuration
                    break
                }
            }

            let candidateInstant = neededFreeInstant ?? modelState.entries.last.map { $0.timestamp + windowDuration }
            if let candidateInstant, candidateInstant > now {
                waitTPM = candidateInstant - now
            }
        }

        // 4. Проверка минимального интервала пейсинга
        if let lastRequestInstant = modelState.lastRequestInstant {
            let pacingDuration = Duration.milliseconds(minimumPacingMilliseconds)
            let allowedInstant = lastRequestInstant + pacingDuration
            if allowedInstant > now {
                waitPacing = allowedInstant - now
            }
        }

        let candidateWait = max(waitCooldown, max(waitRPM, max(waitTPM, waitPacing)))
        return max(.zero, candidateWait)
    }
}
