//
//  AgentToolDispatcher.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools
//  Диспетчер реестра кодинг-инструментов ([AgentToolKind: any AgentToolExecuting]) с прогоном хуков PreToolUse / PostToolUse и генерацией диагностических логов (SDD AC-1, AC-6 / SRP / OCP / DIP / Sendable / Zero Magic)
//

import Foundation

/// Диспетчер инструментов кодинг-агента, связывающий `PreToolUse` / `PostToolUse` хуки и реестр `AgentToolExecuting` (`AC-6`).
nonisolated public struct AgentToolDispatcher: AgentToolDispatching, Sendable {
    private enum Messages {
        static let unknownToolPrefix = "Unsupported or unregistered tool: "
        static let availableToolsInfix = ". Available workspace tools: "
        static let directToolHintSuffix = ". Call these tools directly."
        static let commaSeparator = ", "
        static let hookBlockedPrefix = "Tool execution blocked by PreToolUse hook: "
        static let defaultBlockReason = "Policy denied tool execution."
        static let startedVerb = "Invoking"
        static let completedVerb = "Completed"
        static let failedVerb = "Failed"
        static let maxSummaryLength = 80
    }

    private let executorsByName: [String: any AgentToolExecuting]
    private let orderedDefinitions: [AgentToolDefinition]
    private let hookDispatcher: any AgentHookDispatching

    public init(
        executors: [any AgentToolExecuting]? = nil,
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher()
    ) {
        let resolvedExecutors: [any AgentToolExecuting] = executors ?? [
            ReadFileToolExecutor(),
            WriteFileToolExecutor(),
            EditFileToolExecutor(),
            SearchCodebaseToolExecutor(),
            RunCommandToolExecutor(),
            QueryContextToolExecutor()
        ]

        var map: [String: any AgentToolExecuting] = [:]
        var defs: [AgentToolDefinition] = []
        for executor in resolvedExecutors {
            map[executor.kind.rawValue] = executor
            defs.append(executor.definition)
        }
        self.executorsByName = map
        self.orderedDefinitions = defs
        self.hookDispatcher = hookDispatcher
    }

    public var registeredDefinitions: [AgentToolDefinition] {
        orderedDefinitions
    }

    /// Извлекает краткую сводку главного аргумента (`path`, `query` или `command`) для `▸ [TOOL] ...` (`AC-7`).
    public func summarizeArguments(for call: AgentToolCall) -> String {
        guard let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) else {
            return ""
        }
        for key in [AgentToolTokens.pathParam, AgentToolTokens.queryParam, AgentToolTokens.commandParam, AgentToolTokens.nodeIDParam] {
            if let value = dict[key] as? String, !value.isEmpty {
                let singleLine = value.replacingOccurrences(
                    of: AgentToolTokens.newlineString,
                    with: AgentToolTokens.singleSpaceString
                )
                return String(singleLine.prefix(Messages.maxSummaryLength))
            }
        }
        return ""
    }

    /// Проверяет `PreToolUse` хук, вызывает соответствующий `AgentToolExecuting` и прогоняет `PostToolUse` хук (`AC-6`).
    public func dispatch(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolDispatchOutcome {
        let summary = summarizeArguments(for: call)
        var logs: [AgentRuntimeLogRecord] = []

        guard let executor = executorsByName[call.toolName] else {
            let availableNames = orderedDefinitions.map(\.name).joined(separator: Messages.commaSeparator)
            let errText = "\(Messages.unknownToolPrefix)\(call.toolName)\(Messages.availableToolsInfix)\(availableNames)\(Messages.directToolHintSuffix)"
            logs.append(AgentRuntimeLogRecord(level: .error, actorTag: context.actorTag, message: "\(AgentToolTokens.logToolPrefix) \(errText)"))
            return AgentToolDispatchOutcome(
                result: AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: errText, isError: true),
                argumentSummary: summary,
                emittedLogs: logs
            )
        }

        // 1. PreToolUse Hook Gate
        let prePayload = AgentHookPayload(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            eventKind: .preToolUse,
            workspaceAuthority: context.workspaceAuthority,
            activeHookTileIDs: context.activeHookTileIDs,
            targetRelativePath: summary.isEmpty ? call.toolName : summary
        )

        if let preDecisions = try? await hookDispatcher.dispatch(
            payload: prePayload,
            authority: context.workspaceAuthority,
            customHooks: context.customHooks
        ) {
            for decision in preDecisions {
                logs.append(contentsOf: decision.emittedLogs)
            }
            if let blocked = preDecisions.first(where: { !$0.isAllowed }) {
                let reason = blocked.reason ?? Messages.defaultBlockReason
                let blockMessage = "\(Messages.hookBlockedPrefix)\(reason)"
                logs.append(AgentRuntimeLogRecord(level: .warning, actorTag: context.actorTag, message: "\(AgentToolTokens.logToolPrefix) \(blockMessage)"))
                return AgentToolDispatchOutcome(
                    result: AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: blockMessage, isError: true),
                    argumentSummary: summary,
                    emittedLogs: logs
                )
            }
        }

        // 2. Выполнение инструмента
        logs.append(
            AgentRuntimeLogRecord(
                level: .info,
                actorTag: context.actorTag,
                message: "\(AgentToolTokens.logToolPrefix) \(Messages.startedVerb) \(call.toolName)(\(summary))"
            )
        )

        let toolResult = await executor.execute(
            callID: call.id,
            argumentsJSON: call.argumentsJSON,
            context: context
        )

        let statusVerb = toolResult.isError ? Messages.failedVerb : Messages.completedVerb
        let statusLevel: AgentLogLevel = toolResult.isError ? .warning : .success
        logs.append(
            AgentRuntimeLogRecord(
                level: statusLevel,
                actorTag: context.actorTag,
                message: "\(AgentToolTokens.logToolPrefix) \(statusVerb) \(call.toolName)(\(summary))"
            )
        )

        // 3. PostToolUse Hook
        let postPayload = AgentHookPayload(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            eventKind: .postToolUse,
            workspaceAuthority: context.workspaceAuthority,
            activeHookTileIDs: context.activeHookTileIDs,
            targetRelativePath: summary.isEmpty ? call.toolName : summary
        )
        if let postDecisions = try? await hookDispatcher.dispatch(
            payload: postPayload,
            authority: context.workspaceAuthority,
            customHooks: context.customHooks
        ) {
            for decision in postDecisions {
                logs.append(contentsOf: decision.emittedLogs)
            }
        }

        return AgentToolDispatchOutcome(
            result: toolResult,
            argumentSummary: summary,
            emittedLogs: logs
        )
    }
}
