// ABOUTME: EngineRuntime/Harness/SlashCommands/SessionContextCompactionService.swift
// ROLE: Семантическое сжатие истории диалога `/compact` через цепочку моделей `[THK]` с фолбэком и защитой квот.
// BOUNDARIES: Без UI/AppStrings и без прямой мутации файлов сессии (возвращает чистую сводку `ContextCompactionSummaryMetadata`).
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (§4 Слайс 2.6b)

package import Domain
import Foundation

/// Константы форматирования истории и ошибок сервиса семантического сжатия `/compact`.
package enum SessionContextCompactionTokens: Sendable {
    package static let historyHeader = "The following is the conversation history to be compacted:"
    package static let rolePrefix = "\n### ["
    package static let roleSuffix = "]:\n"
    package static let toolCallPrefix = "\n* Tool called `"
    package static let toolCallArgsPrefix = "` with arguments: "
    package static let focusDirectiveHeader = "\n\nUser Focus Directive for Compaction:\n"
    package static let emptySummaryErrorMessage =
        "Empty summary response received from LLM model during /compact execution."
    package static let emptyResponseStatusCode = 200
    package static let newlineString = "\n"
}

/// Сервис семантического сжатия истории сессии (`/compact`) с пейсингом `Rate-Limit` и фолбэком по цепочке моделей.
package final class SessionContextCompactionService: SessionContextCompacting, Sendable {
    private let llmClient: any LLMStreamingClientProtocol
    private let rateLimitCoordinator: LLMRateLimitThrottleCoordinator?
    private let sleepProvider: @Sendable (Duration) async throws -> Void

    package init(
        llmClient: any LLMStreamingClientProtocol,
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator? = nil,
        sleepProvider: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.llmClient = llmClient
        self.rateLimitCoordinator = rateLimitCoordinator
        self.sleepProvider = sleepProvider
    }

    /// Выполняет потоковую суммаризацию истории диалога через приоритетную модель `[THK]` или фолбэки цепочки.
    package func compactSessionContext(
        request: SessionContextCompactionRequest
    ) async throws -> ContextCompactionSummaryMetadata {
        guard !request.candidateModels.isEmpty else {
            throw LLMRuntimeError.noModelConfigured(module: .thinking)
        }

        let estimatedTokensBefore = computeEstimatedTokens(from: request.conversationMessages)
        let userPromptContent = formatMessagesForCompaction(
            messages: request.conversationMessages,
            focusInstruction: request.focusInstruction
        )

        var lastEncounteredError: (any Error)?
        var generatedSummary: String?

        for (index, model) in request.candidateModels.enumerated() {
            guard let apiKey = request.apiKeysByModelID[model.id]?.trimmedNonEmpty else {
                lastEncounteredError = LLMRuntimeError.missingAPIKey(modelTitle: model.title)
                continue
            }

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
                        statusCode: SessionContextCompactionTokens.emptyResponseStatusCode,
                        message: SessionContextCompactionTokens.emptySummaryErrorMessage
                    )
                }

                if let coordinator = rateLimitCoordinator {
                    let totalTokens = capturedUsage?.totalTokens
                        ?? HarnessTokens.estimateTokens(for: trimmedSummary)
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

        let estimatedTokensAfter = HarnessTokens.estimateTokens(for: finalSummary)

        return ContextCompactionSummaryMetadata(
            summaryMarkdown: finalSummary,
            focusInstruction: request.focusInstruction,
            estimatedTokensBefore: estimatedTokensBefore,
            estimatedTokensAfter: estimatedTokensAfter,
            compactedTurnCount: request.compactedTurnCount
        )
    }

    private func computeEstimatedTokens(from messages: [LLMChatMessage]) -> Int {
        var totalCharacters = 0
        for message in messages {
            totalCharacters += message.content.count
            for call in message.toolCalls {
                totalCharacters += call.toolName.count + call.argumentsJSON.count
            }
        }
        let charsPerToken = HarnessTokens.charsPerTokenEstimate
        return max(0, (totalCharacters + charsPerToken - 1) / charsPerToken)
    }

    private func formatMessagesForCompaction(
        messages: [LLMChatMessage],
        focusInstruction: String?
    ) -> String {
        var lines: [String] = [SessionContextCompactionTokens.historyHeader]

        for message in messages {
            let roleName = message.role.rawValue.uppercased()
            if !message.content.isEmpty {
                lines.append(
                    "\(SessionContextCompactionTokens.rolePrefix)\(roleName)\(SessionContextCompactionTokens.roleSuffix)\(message.content)"
                )
            }
            for call in message.toolCalls {
                lines.append(
                    "\(SessionContextCompactionTokens.toolCallPrefix)\(call.toolName)\(SessionContextCompactionTokens.toolCallArgsPrefix)\(call.argumentsJSON)"
                )
            }
        }

        if let focus = focusInstruction?.trimmedNonEmpty {
            lines.append("\(SessionContextCompactionTokens.focusDirectiveHeader)\(focus)")
        }

        return lines.joined(separator: SessionContextCompactionTokens.newlineString)
    }
}
