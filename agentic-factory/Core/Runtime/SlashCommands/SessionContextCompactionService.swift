//
//  SessionContextCompactionService.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/SlashCommands
//  Сервис семантического сжатия контекста сессии /compact через модель [THK] с фолбэком и защитой квот (SDD AC-10 / DIP / Sendable / Zero Magic)
//

import Foundation

/// Реализация сервиса семантического сжатия истории сессии (`/compact` — `AC-10`).
///
/// **Why & How:**
/// При выполнении команды `/compact` накопленная история диалога и изолированных веток сжимается
/// в компактную архитектурную выжимку с сохранением ключевых решений, состояния файлов и фокусной директивы пользователя.
/// Сервис:
/// 1. Оценивает входной объем токенов истории (`estimatedTokensBefore`).
/// 2. Формирует запрос к моделям цепочки `request.candidateModels` (начиная с приоритетной `[THK]`).
/// 3. Учитывает лимиты скорости и квот провайдеров через `LLMRateLimitThrottleCoordinator`.
/// 4. Потоково считывает суммаризацию и при ошибках переключается на модели фолбэка.
/// 5. Рассчитывает объем сжатой сводки (`estimatedTokensAfter`) и возвращает `ContextCompactionSummaryMetadata`.
nonisolated public final class SessionContextCompactionService: SessionContextCompacting, Sendable {

    private enum Tokens {
        static let historyHeader = "The following is the conversation history to be compacted:"
        static let rolePrefix = "\n### ["
        static let roleSuffix = "]:\n"
        static let toolCallPrefix = "\n* Tool called `"
        static let toolCallArgsPrefix = "` with arguments: "
        static let focusDirectiveHeader = "\n\nUser Focus Directive for Compaction:\n"
        static let emptySummaryErrorMessage = "Empty summary response received from LLM model during /compact execution."
        static let emptyResponseStatusCode = 200
        static let newlineString = "\n"
    }

    private let llmClient: any LLMStreamingClientProtocol
    private let rateLimitCoordinator: LLMRateLimitThrottleCoordinator?
    private let sleepProvider: @Sendable (Duration) async throws -> Void

    public init(
        llmClient: any LLMStreamingClientProtocol,
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator? = nil,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.llmClient = llmClient
        self.rateLimitCoordinator = rateLimitCoordinator
        self.sleepProvider = sleepProvider
    }

    // MARK: - SessionContextCompacting

    public func compactSessionContext(
        request: SessionContextCompactionRequest
    ) async throws -> ContextCompactionSummaryMetadata {
        guard !request.candidateModels.isEmpty else {
            throw LLMRuntimeError.noModelConfigured(module: .thinking)
        }

        // 1. Оценка объема токенов до сжатия
        let estimatedTokensBefore = computeEstimatedTokens(from: request.conversationMessages)

        // 2. Сериализация истории сообщений для суммаризатора
        let userPromptContent = formatMessagesForCompaction(
            messages: request.conversationMessages,
            focusInstruction: request.focusInstruction
        )

        var lastEncounteredError: Error?
        var generatedSummary: String?

        // 3. Выполнение запроса с фолбэком по цепочке моделей-кандидатов
        for (index, model) in request.candidateModels.enumerated() {
            guard let apiKey = request.apiKeysByModelID[model.id]?.trimmedNonEmpty else {
                lastEncounteredError = LLMRuntimeError.missingAPIKey(modelTitle: model.title)
                continue
            }

            // Пейсинг и троттлинг при активном Rate-Limit Mode
            if let coordinator = rateLimitCoordinator, request.rateLimitMode.isRateLimited {
                let waitDuration = coordinator.acquireSlotAndReserve(
                    for: model,
                    estimatedInputTokens: estimatedTokensBefore,
                    mode: request.rateLimitMode
                )
                if waitDuration > .zero {
                    try await sleepProvider(waitDuration)
                }
            }

            let chatRequest = LLMChatRequest(
                model: model,
                apiKey: apiKey,
                messages: [LLMChatMessage(role: .user, content: userPromptContent)],
                systemPrompt: request.compactionPromptTemplate,
                tools: []
            )

            do {
                var responseBuffer = ""
                var capturedUsage: LLMTokenUsage?

                for try await event in llmClient.streamChatEvents(request: chatRequest) {
                    switch event {
                    case let .textDelta(chunk):
                        responseBuffer += chunk
                    case .toolCall:
                        break
                    case let .usage(usage):
                        capturedUsage = usage
                    }
                }

                let trimmedSummary = responseBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedSummary.isEmpty else {
                    throw LLMRuntimeError.serverError(
                        statusCode: Tokens.emptyResponseStatusCode,
                        message: Tokens.emptySummaryErrorMessage
                    )
                }

                if let coordinator = rateLimitCoordinator {
                    let totalTokens = capturedUsage?.totalTokens ?? max(1, (trimmedSummary.count / HarnessTokens.charsPerTokenEstimate))
                    coordinator.recordCompletedUsage(for: model, actualTotalTokens: totalTokens)
                }

                generatedSummary = trimmedSummary
                break
            } catch {
                lastEncounteredError = error
                let canFallback = (error as? LLMRuntimeError)?.shouldTriggerFallback ?? true
                let isLastModel = (index == request.candidateModels.count - 1)

                if !canFallback || isLastModel {
                    throw error
                }
            }
        }

        guard let finalSummary = generatedSummary else {
            throw lastEncounteredError ?? LLMRuntimeError.noModelConfigured(module: .thinking)
        }

        // 4. Оценка объема токенов после сжатия
        let estimatedTokensAfter = max(
            1,
            (finalSummary.count + HarnessTokens.charsPerTokenEstimate - 1) / HarnessTokens.charsPerTokenEstimate
        )

        return ContextCompactionSummaryMetadata(
            summaryMarkdown: finalSummary,
            focusInstruction: request.focusInstruction,
            estimatedTokensBefore: estimatedTokensBefore,
            estimatedTokensAfter: estimatedTokensAfter,
            compactedTurnCount: request.compactedTurnCount
        )
    }

    // MARK: - Вспомогательные методы форматирования и расчета токенов

    private func computeEstimatedTokens(from messages: [LLMChatMessage]) -> Int {
        var totalCharacters = 0
        for message in messages {
            totalCharacters += message.content.count
            for call in message.toolCalls {
                totalCharacters += call.toolName.count + call.argumentsJSON.count
            }
        }
        return max(
            0,
            (totalCharacters + HarnessTokens.charsPerTokenEstimate - 1) / HarnessTokens.charsPerTokenEstimate
        )
    }

    private func formatMessagesForCompaction(
        messages: [LLMChatMessage],
        focusInstruction: String?
    ) -> String {
        var lines: [String] = []
        lines.append(Tokens.historyHeader)

        for message in messages {
            let roleName = message.role.rawValue.uppercased()
            if !message.content.isEmpty {
                lines.append("\(Tokens.rolePrefix)\(roleName)\(Tokens.roleSuffix)\(message.content)")
            }
            for call in message.toolCalls {
                lines.append("\(Tokens.toolCallPrefix)\(call.toolName)\(Tokens.toolCallArgsPrefix)\(call.argumentsJSON)")
            }
        }

        if let focus = focusInstruction?.trimmedNonEmpty {
            lines.append("\(Tokens.focusDirectiveHeader)\(focus)")
        }

        return lines.joined(separator: Tokens.newlineString)
    }
}
