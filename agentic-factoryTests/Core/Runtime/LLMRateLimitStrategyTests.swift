//
//  LLMRateLimitStrategyTests.swift
//  MCP Coop: Agentic Factory
//  agentic-factoryTests/Core/Runtime
//  Модульные тесты 3-контурной системы защиты квот API (AC-13 / CacheAwareContextCompactor / LLMRateLimitThrottleCoordinator / CognitiveNodeChainExecutor / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AC-13: 3-Contour API Rate Limit Strategy Suite")
struct LLMRateLimitStrategyTests {

    // MARK: - Контур 1: CacheAwareContextCompactor в режиме .rateLimited

    @Test("AC-13.1: CacheAwareContextCompactor compacts at 8K threshold and protects last 2 messages in .rateLimited mode")
    func compactorRateLimitedThresholdAndProtectedCount() {
        // Формируем длинный вывод инструмента (~10,200 токенов, что > 8,000, но < 96,000)
        let largeToolOutput = String(repeating: "let benchmarkSampleValue = 42_000\n", count: 1_200)
        let estimatedTokens = HarnessRuleParser.estimateTokens(for: largeToolOutput)
        #expect(estimatedTokens >= AgentCacheTokens.rateLimitedCompactionTokenThreshold)
        #expect(estimatedTokens < AgentCacheTokens.compactionTokenThreshold)

        let initialMessages: [LLMChatMessage] = [
            LLMChatMessage(role: .user, content: "Start benchmark analysis"),
            LLMChatMessage(
                role: .agent,
                content: "Calling benchmark tool",
                toolCalls: [
                    AgentToolCall(
                        id: "call_tool_1",
                        toolName: AgentToolTokens.readFileToolName,
                        argumentsJSON: "{\"path\":\"Benchmark.swift\"}"
                    )
                ]
            ),
            LLMChatMessage(
                role: .user,
                content: largeToolOutput,
                toolCallID: "call_tool_1",
                toolName: AgentToolTokens.readFileToolName
            ),
            LLMChatMessage(role: .agent, content: "Recent message 1"),
            LLMChatMessage(role: .user, content: "Recent message 2")
        ]

        // 1. В режиме .unlimited при горячем окне компакция НЕ срабатывает (< 96K токенов)
        let unlimitedResult = CacheAwareContextCompactor.compactIfNeeded(
            messages: initialMessages,
            systemPrompt: "System",
            windowState: .hot,
            shouldRunColdCacheCompaction: false,
            rateLimitMode: .unlimited
        )
        #expect(unlimitedResult.compactionApplied == false)
        #expect(unlimitedResult.compactedMessagesCount == 0)
        #expect(unlimitedResult.messages.count == initialMessages.count)

        // 2. В режиме .rateLimited порог снижается до 8K токенов — компакция применяется
        let rateLimitedResult = CacheAwareContextCompactor.compactIfNeeded(
            messages: initialMessages,
            systemPrompt: "System",
            windowState: .hot,
            shouldRunColdCacheCompaction: false,
            rateLimitMode: .rateLimited
        )
        #expect(rateLimitedResult.compactionApplied == true)
        #expect(rateLimitedResult.compactedMessagesCount == 1)
        #expect(rateLimitedResult.savedTokens > 0)

        // Старый результат инструмента замаскирован детерминированным паспортом
        #expect(rateLimitedResult.messages[2].content.hasPrefix(AgentCacheTokens.compactedPrefix))

        // Последние 2 сообщения защищены от маскирования
        #expect(rateLimitedResult.messages[3].content == "Recent message 1")
        #expect(rateLimitedResult.messages[4].content == "Recent message 2")
    }

    // MARK: - Контур 2: LLMRateLimitThrottleCoordinator (Скользящее окно RPM/TPM и пейсинг)

    @Test("AC-13.2: LLMRateLimitThrottleCoordinator sliding window RPM, TPM and inter-request pacing")
    func throttleCoordinatorSlidingWindowAndPacing() {
        let mockClock = ControllableInstantClock()
        let coordinator = LLMRateLimitThrottleCoordinator(
            maxRequestsPerMinute: 3,
            maxTokensPerMinute: 10_000,
            minimumPacingMilliseconds: 2_000,
            cooldownScheduleSeconds: [15, 30, 60],
            nowProvider: { mockClock.now }
        )

        let testModel = LLMModelDescriptor(
            title: "Model Alpha",
            provider: "OpenRouter",
            modelIdentifier: "meta-llama/llama-3-70b-instruct"
        )

        // 1. В режиме .unlimited время ожидания всегда равно .zero
        let unlimitedWait = coordinator.requiredWaitDuration(
            for: testModel,
            estimatedInputTokens: 20_000,
            mode: .unlimited
        )
        #expect(unlimitedWait == .zero)

        // 2. Первый запрос в режиме .rateLimited не требует ожидания
        let wait1 = coordinator.acquireSlotAndReserve(
            for: testModel,
            estimatedInputTokens: 1_000,
            mode: .rateLimited
        )
        #expect(wait1 == .zero)
        #expect(coordinator.recordedEntriesCount(for: testModel) == 1)
        #expect(coordinator.recordedWindowTokens(for: testModel) == 1_000)

        // 3. Проверка пейсинга: мгновенно следующий запрос требует ожидания 2.0 секунды
        let pacingWaitImmediate = coordinator.requiredWaitDuration(
            for: testModel,
            estimatedInputTokens: 500,
            mode: .rateLimited
        )
        #expect(pacingWaitImmediate == .milliseconds(2_000))

        // Сдвиг часов на 1 секунду: остаток пейсинга 1.0 секунда
        mockClock.advance(by: .seconds(1))
        let pacingWaitAfter1s = coordinator.requiredWaitDuration(
            for: testModel,
            estimatedInputTokens: 500,
            mode: .rateLimited
        )
        #expect(pacingWaitAfter1s == .seconds(1))

        // Сдвиг часов ещё на 1.5 секунды (всего 2.5с с момента запроса 1 > 2.0с)
        mockClock.advance(by: .milliseconds(1_500))
        #expect(coordinator.requiredWaitDuration(for: testModel, estimatedInputTokens: 500, mode: .rateLimited) == .zero)

        // 4. Отправка Запроса 2 при t = 2.5s
        let wait2 = coordinator.acquireSlotAndReserve(
            for: testModel,
            estimatedInputTokens: 2_000,
            mode: .rateLimited
        )
        #expect(wait2 == .zero)
        #expect(coordinator.recordedEntriesCount(for: testModel) == 2)

        // Сдвиг часов на 2.5с (до 5.0с) и отправка Запроса 3
        mockClock.advance(by: .milliseconds(2_500))
        let wait3 = coordinator.acquireSlotAndReserve(
            for: testModel,
            estimatedInputTokens: 1_500,
            mode: .rateLimited
        )
        #expect(wait3 == .zero)
        #expect(coordinator.recordedEntriesCount(for: testModel) == 3)
        #expect(coordinator.recordedWindowTokens(for: testModel) == 4_500)

        // 5. Потолок RPM: в окне уже 3 запроса при лимите 3 RPM.
        // Запрос 4 при t = 5.0s должен ждать освобождения Запроса 1 (при t = 0s + 60s = 60s) -> пауза 55s
        let rpmWait = coordinator.requiredWaitDuration(
            for: testModel,
            estimatedInputTokens: 500,
            mode: .rateLimited
        )
        #expect(rpmWait == .seconds(55))

        // 6. Потолок TPM
        coordinator.resetAll()
        let modelBeta = LLMModelDescriptor(
            title: "Model Beta",
            provider: "Anthropic",
            modelIdentifier: "claude-3-5-sonnet"
        )
        _ = coordinator.acquireSlotAndReserve(
            for: modelBeta,
            estimatedInputTokens: 8_000,
            mode: .rateLimited
        )
        mockClock.advance(by: .seconds(3)) // пейсинг выполнен
        // Запрос на 3,000 токенов превышает потолок 10,000 TPM (8,000 + 3,000 = 11,000)
        let tpmWait = coordinator.requiredWaitDuration(
            for: modelBeta,
            estimatedInputTokens: 3_000,
            mode: .rateLimited
        )
        #expect(tpmWait == .seconds(57))

        // 7. Очистка скользящего окна после истечения 60 секунд
        mockClock.advance(by: .seconds(61))
        let expiredWait = coordinator.requiredWaitDuration(
            for: modelBeta,
            estimatedInputTokens: 3_000,
            mode: .rateLimited
        )
        #expect(expiredWait == .zero)
        #expect(coordinator.recordedEntriesCount(for: modelBeta) == 0)
    }

    // MARK: - Контур 3: Умная ротация цепочки фолбэка и Retry-Cooldown при 429

    @Test("AC-13.3: prioritizeChainForRateLimit promotes ready models over throttled ones")
    func prioritizeChainRotation() {
        let mockClock = ControllableInstantClock()
        let coordinator = LLMRateLimitThrottleCoordinator(
            cooldownScheduleSeconds: [15, 30, 60],
            nowProvider: { mockClock.now }
        )

        let modelThrottled = LLMModelDescriptor(
            title: "Model Throttled",
            provider: "OpenRouter",
            modelIdentifier: "primary-model"
        )
        let modelReady = LLMModelDescriptor(
            title: "Model Ready",
            provider: "OpenAI",
            modelIdentifier: "gpt-4o-mini"
        )

        // Первая модель получает ошибку 429 и встаёт на кулдаун 15 секунд
        let cooldownDuration = coordinator.recordRateLimitHit(
            for: modelThrottled,
            retryAttempt: 0,
            mode: .rateLimited
        )
        #expect(cooldownDuration == .seconds(15))

        let chain = [modelThrottled, modelReady]
        let (prioritized, rotatedFrom) = coordinator.prioritizeChainForRateLimit(
            chain,
            estimatedInputTokens: 1_000,
            mode: .rateLimited
        )

        #expect(rotatedFrom?.id == modelThrottled.id)
        #expect(prioritized.count == 2)
        #expect(prioritized[0].id == modelReady.id)
        #expect(prioritized[1].id == modelThrottled.id)
    }

    @Test("AC-13.3: CognitiveNodeChainExecutor handles 429 with retry-cooldown for single-model chain")
    func singleModelRetryCooldownOn429() async throws {
        let singleModel = LLMModelDescriptor(
            title: "Gemini Pro Single",
            provider: "Google Gemini",
            modelIdentifier: "gemini-1.5-pro"
        )

        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey("sk-gemini-test", forModelID: singleModel.id)

        let mockClient = RateLimitRetryMockLLMClient()
        let sleepDurations = Mutex<[Duration]>([])
        let capturedLogs = Mutex<[AgentRuntimeLogRecord]>([])

        let coordinator = LLMRateLimitThrottleCoordinator()

        let executor = CognitiveNodeChainExecutor(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher(),
            promptCacheCoordinator: BranchPromptCacheCoordinator(),
            readCacheStore: ToolOutputReadCacheStore(),
            rateLimitCoordinator: coordinator,
            rateLimitMode: .rateLimited,
            sleepProvider: { duration in
                sleepDurations.withLock { $0.append(duration) }
            }
        )

        let outcome = await executor.executeStepWithFallback(
            sessionID: UUID(),
            actorTag: .mainAgent,
            moduleKind: .thinking,
            chain: [singleModel],
            messages: [LLMChatMessage(role: .user, content: "Execute single-model task")],
            systemPrompt: "Test System Prompt",
            tools: [],
            contextGraph: .empty,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { log in
                capturedLogs.withLock { $0.append(log) }
            }
        )

        // 1. Успешный исход после автоматического повтора
        switch outcome {
        case .success(let text, let toolCalls):
            #expect(text == "Retry succeeded")
            #expect(toolCalls.isEmpty)
        case .failure(let error):
            Issue.record("Expected successful step outcome after retry cooldown, but failed with: \(error)")
        }

        // 2. Клиент был вызван дважды (1 попытка со сбоем 429 + 1 успешная попытка)
        #expect(mockClient.totalCalls == 2)

        // 3. Зафиксирован ровно один вызов sleepProvider с паузой из расписания кулдауна (15с)
        let sleeps = sleepDurations.withLock { $0 }
        #expect(sleeps.count == 1)
        #expect(sleeps.first == .seconds(LLMRateLimitTokens.retryCooldownScheduleSeconds[0]))

        // 4. В журнале логов присутствует предупреждение о Retry-Cooldown
        let logs = capturedLogs.withLock { $0 }
        let hasCooldownLog = logs.contains { record in
            record.level == .warning && record.message.contains(singleModel.title)
        }
        #expect(hasCooldownLog == true)
    }
}

// MARK: - Тестовые дублёры (Mocks & Spies)

/// Управляемые виртуальные часы для детерминированного тестирования без реального ожидания.
private final class ControllableInstantClock: Sendable {
    private let current: Mutex<ContinuousClock.Instant>

    init(start: ContinuousClock.Instant = .now) {
        self.current = Mutex(start)
    }

    var now: ContinuousClock.Instant {
        current.withLock { $0 }
    }

    func advance(by duration: Duration) {
        current.withLock { $0 = $0 + duration }
    }
}

/// Мок потокового клиента LLM: на первом вызове выбрасывает 429, на повторном возвращает успех.
private final class RateLimitRetryMockLLMClient: LLMStreamingClientProtocol, Sendable {
    private struct State: Sendable {
        var callCount = 0
    }
    private let state = Mutex(State())

    var totalCalls: Int {
        state.withLock { $0.callCount }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let attempt = state.withLock { state -> Int in
            state.callCount += 1
            return state.callCount
        }

        return AsyncThrowingStream { continuation in
            if attempt == 1 {
                continuation.finish(
                    throwing: LLMRuntimeError.rateLimitedOrQuotaExhausted(
                        statusCode: 429,
                        message: "Quota exceeded"
                    )
                )
            } else {
                continuation.yield(.textDelta("Retry succeeded"))
                continuation.yield(
                    .usage(
                        LLMTokenUsage(
                            inputTokens: 500,
                            outputTokens: 20,
                            cacheReadInputTokens: 0
                        )
                    )
                )
                continuation.finish()
            }
        }
    }
}
