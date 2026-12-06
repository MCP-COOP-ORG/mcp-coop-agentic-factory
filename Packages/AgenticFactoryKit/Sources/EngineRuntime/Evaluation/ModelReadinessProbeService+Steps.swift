// ABOUTME: EngineRuntime/Evaluation/ModelReadinessProbeService+Steps.swift
// ROLE: Реализация role-specific шагов проверки готовности LLM-модели (connectivity, Decisions, tools, structured planning).
// BOUNDARIES: Nonisolated Sendable-расширение ModelReadinessProbeService; запрещены UI-импорты, прямой URLSession и public-символы.
// CONTEXT: Выделяет исполнение отдельных шагов проверки из ModelReadinessProbeService для соблюдения модульного потолка.

import Domain
import Foundation

extension ModelReadinessProbeService {
    func performStep(
        _ kind: ModelReadinessProbeStepKind,
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        switch kind {
        case .connectivity:
            try await runConnectivityStep(model: model, apiKey: apiKey)
        case .decisionRouting:
            try await runDecisionRoutingStep(model: model, apiKey: apiKey)
        case .toolSchemaCompliance:
            try await runToolSchemaStep(model: model, apiKey: apiKey)
        case .parallelToolCalling:
            try await runParallelToolsStep(model: model, apiKey: apiKey)
        case .structuredPlanning:
            try await runStructuredPlanningStep(model: model, apiKey: apiKey)
        }
    }

    func runConnectivityStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        if model.recommendedTag == .decision,
           ModelReadinessProbeCatalog.supportsDecisionsAPI(provider: model.provider) {
            return try await runDecisionsConnectivityStep(model: model, apiKey: apiKey)
        }
        let chatRequest = LLMChatRequest(
            model: model,
            apiKey: apiKey,
            messages: [LLMChatMessage(role: .user, content: ModelReadinessProbeCatalog.Prompts.connectivityUser)],
            systemPrompt: ModelReadinessProbeCatalog.Prompts.connectivitySystem
        )
        let collected = try await collectStreamOutput(for: chatRequest)
        guard collected.text.trimmedNonEmpty != nil else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .emptyResponse,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.emptyResponseDetail
            )
        }
        return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
    }

    func runDecisionsConnectivityStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        let decisionsRequest = ModelReadinessProbeCatalog.makeConnectivityDecisionRequest(
            model: model,
            apiKey: apiKey
        )
        let response = try await decisionsClient.evaluateDecisions(request: decisionsRequest)
        guard !response.answers.isEmpty else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .emptyResponse,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.emptyResponseDetail
            )
        }
        return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
    }

    func runDecisionRoutingStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        if ModelReadinessProbeCatalog.supportsDecisionsAPI(provider: model.provider) {
            return try await runNativeDecisionsStep(model: model, apiKey: apiKey)
        }
        return try await runFallbackClosedSetDecisionStep(model: model, apiKey: apiKey)
    }

    func runNativeDecisionsStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        let decisionsRequest = ModelReadinessProbeCatalog.makeDecisionRoutingRequest(
            model: model,
            apiKey: apiKey
        )
        let response = try await decisionsClient.evaluateDecisions(request: decisionsRequest)
        if case let .choice(selected, _, _) = response.answers[ModelReadinessProbeCatalog.Prompts.decisionQuestionKey],
           ModelReadinessProbeCatalog.isValidClosedSetDecision(selected) {
            return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
        }
        return StepExecutionOutcome(
            status: .failed,
            failureCode: .invalidDecisionOutput,
            diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.invalidDecisionDetail
        )
    }

    func runFallbackClosedSetDecisionStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        let chatRequest = LLMChatRequest(
            model: model,
            apiKey: apiKey,
            messages: [LLMChatMessage(role: .user, content: ModelReadinessProbeCatalog.Prompts.decisionFallbackUser)],
            systemPrompt: ModelReadinessProbeCatalog.Prompts.decisionFallbackSystem
        )
        let collected = try await collectStreamOutput(for: chatRequest)
        guard let trimmed = collected.text.trimmedNonEmpty else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .emptyResponse,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.emptyResponseDetail
            )
        }
        guard ModelReadinessProbeCatalog.isValidClosedSetDecision(trimmed) else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .invalidDecisionOutput,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.invalidDecisionDetail
            )
        }
        return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
    }

    func runToolSchemaStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        let chatRequest = LLMChatRequest(
            model: model,
            apiKey: apiKey,
            messages: [LLMChatMessage(role: .user, content: ModelReadinessProbeCatalog.Prompts.toolSchemaUser)],
            systemPrompt: ModelReadinessProbeCatalog.Prompts.toolSchemaSystem,
            tools: [ModelReadinessProbeCatalog.makeReadFileToolDefinition()]
        )
        let collected = try await collectStreamOutput(for: chatRequest)
        let hasValidCall = collected.toolCalls.contains {
            ModelReadinessProbeCatalog.isValidToolCall(
                $0,
                expectedName: ModelReadinessProbeCatalog.ToolNames.readFile,
                requiredKey: ModelReadinessProbeCatalog.ToolNames.pathParam
            )
        }
        guard hasValidCall else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .invalidToolArguments,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.invalidToolArgumentsDetail
            )
        }
        return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
    }

    func runParallelToolsStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        let chatRequest = LLMChatRequest(
            model: model,
            apiKey: apiKey,
            messages: [LLMChatMessage(role: .user, content: ModelReadinessProbeCatalog.Prompts.parallelToolsUser)],
            systemPrompt: ModelReadinessProbeCatalog.Prompts.parallelToolsSystem,
            tools: ModelReadinessProbeCatalog.makeParallelToolDefinitions()
        )
        let collected = try await collectStreamOutput(for: chatRequest)
        let validCount = collected.toolCalls.filter {
            ModelReadinessProbeCatalog.isValidParallelProbeToolCall($0)
        }.count
        if validCount >= ModelReadinessProbeCatalog.Limits.requiredParallelToolCalls {
            return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
        }
        if validCount == ModelReadinessProbeCatalog.Limits.minimumSequentialToolCalls {
            return StepExecutionOutcome(
                status: .warning,
                failureCode: .missingParallelToolCalls,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.missingParallelToolCallsDetail
            )
        }
        return StepExecutionOutcome(
            status: .failed,
            failureCode: .invalidToolArguments,
            diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.invalidToolArgumentsDetail
        )
    }

    func runStructuredPlanningStep(
        model: LLMModelDescriptor,
        apiKey: String
    ) async throws -> StepExecutionOutcome {
        let chatRequest = LLMChatRequest(
            model: model,
            apiKey: apiKey,
            messages: [LLMChatMessage(role: .user, content: ModelReadinessProbeCatalog.Prompts.structuredPlanUser)],
            systemPrompt: ModelReadinessProbeCatalog.Prompts.structuredPlanSystem
        )
        let collected = try await collectStreamOutput(for: chatRequest)
        guard let trimmed = collected.text.trimmedNonEmpty else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .emptyResponse,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.emptyResponseDetail
            )
        }
        guard ModelReadinessProbeCatalog.isValidStructuredPlan(trimmed) else {
            return StepExecutionOutcome(
                status: .failed,
                failureCode: .invalidPlanFormat,
                diagnosticDetail: ModelReadinessProbeCatalog.EndpointTokens.invalidPlanFormatDetail
            )
        }
        return StepExecutionOutcome(status: .passed, failureCode: nil, diagnosticDetail: nil)
    }

    func collectStreamOutput(
        for request: LLMChatRequest
    ) async throws -> (text: String, toolCalls: [AgentToolCall]) {
        var text = ""
        var toolCalls: [AgentToolCall] = []
        for try await event in streamingClient.streamChatEvents(request: request) {
            try Task.checkCancellation()
            switch event {
            case let .textDelta(chunk):
                text.append(chunk)
            case let .toolCall(call):
                toolCalls.append(call)
            case .usage:
                break
            }
        }
        return (text, toolCalls)
    }
}
