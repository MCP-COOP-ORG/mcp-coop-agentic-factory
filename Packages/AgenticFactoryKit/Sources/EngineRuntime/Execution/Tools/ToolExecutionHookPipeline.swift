// ABOUTME: EngineRuntime/Execution/Tools/ToolExecutionHookPipeline.swift
// ROLE: Конвейер исполнения PreToolUse/PostToolUse хуков, пост-эффектов инвалидации кэша чтения и пульсов графа .context/.
// BOUNDARIES: Nonisolated Sendable-сервис; запрещены прямой файловый I/O, зависимости от SwiftUI и @MainActor.
// CONTEXT: Выделен по SRP из AgentToolDispatcher для изоляции контура хуков, аудит-логов и пост-эффектов вызова инструментов.

package import Domain
package import EngineSandbox
import Foundation

/// Координатор хуков `PreToolUse` / `PostToolUse`, аудита блокировок и пост-эффектов после вызова инструмента.
struct ToolExecutionHookPipeline: Sendable {
    private enum Tokens {
        static let hookBlockedPrefix = "Tool execution blocked by PreToolUse hook: "
        static let defaultBlockReason = "Policy denied tool execution."
        static let toolMetadataKey = "tool"
        static let hookMetadataKey = "hook"
    }

    let hookDispatcher: any AgentHookDispatching
    let readCacheStore: ToolOutputReadCacheStore?
    let auditLogger: any SecurityAuditLogging?
    let onContextNodeQueried: (@Sendable (_ sessionID: UUID, _ actorTag: AgentActorTag, _ nodeID: String) async
        -> Void)?

    /// Прогоняет контур `PreToolUse` и возвращает `AgentToolDispatchOutcome` с ошибкой, если хук заблокировал вызов.
    func evaluatePreToolHooks(
        call: AgentToolCall,
        context: AgentToolExecutionContext,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) async -> AgentToolDispatchOutcome? {
        let targetLabel = summary.isEmpty ? call.toolName : summary
        let prePayload = AgentHookPayload(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            eventKind: .preToolUse,
            workspaceAuthority: context.workspaceAuthority,
            activeHookTileIDs: context.activeHookTileIDs,
            targetRelativePath: targetLabel
        )

        let preDecisions: [AgentHookDecision]
        do {
            preDecisions = try await hookDispatcher.dispatch(
                payload: prePayload,
                authority: context.workspaceAuthority,
                customHooks: context.customHooks
            )
        } catch {
            let blockMessage = "\(Tokens.hookBlockedPrefix)\(error.localizedDescription)"
            await auditLogger?.record(
                SecurityAuditEvent(
                    sessionID: context.sessionID,
                    kind: .protectedPathBlocked,
                    summary: blockMessage,
                    target: targetLabel,
                    tier: nil,
                    metadata: [
                        Tokens.toolMetadataKey: call.toolName,
                        Tokens.hookMetadataKey: AgentHookEventKind.preToolUse.rawValue
                    ]
                )
            )
            return Self.makeRejectionOutcome(
                call: call,
                actorTag: context.actorTag,
                level: .warning,
                message: blockMessage,
                summary: summary,
                logs: &logs
            )
        }

        for decision in preDecisions {
            logs.append(contentsOf: decision.emittedLogs)
        }
        guard let blocked = preDecisions.first(where: { !$0.isAllowed }) else {
            return nil
        }

        let blockMessage = "\(Tokens.hookBlockedPrefix)\(blocked.reason ?? Tokens.defaultBlockReason)"
        return Self.makeRejectionOutcome(
            call: call,
            actorTag: context.actorTag,
            level: .warning,
            message: blockMessage,
            summary: summary,
            logs: &logs
        )
    }

    /// Применяет пост-эффекты успешного вызова инструмента (`query_context` пульс и инвалидация
    /// `ToolOutputReadCacheStore`).
    func applyPostToolEffects(
        call: AgentToolCall,
        toolResult: AgentToolResult,
        context: AgentToolExecutionContext
    ) async {
        guard !toolResult.isError else { return }

        if call.toolName == AgentToolTokens.queryContextToolName,
           let onContextNodeQueried,
           let dict = try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON) {
            let rawNodeID = AgentToolArgumentDecoder.optionalString(AgentToolTokens.nodeIDParam, in: dict)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedID = rawNodeID.flatMap { query in
                query.isEmpty ? nil : (context.contextGraphSnapshot.resolveNode(matching: query)?.id ?? query)
            } ?? context.contextGraphSnapshot.rootIndexNode?.id
            if let resolvedID {
                await onContextNodeQueried(context.sessionID, context.actorTag, resolvedID)
            }
        }

        if let readCacheStore {
            for modifiedPath in toolResult.modifiedRelativePaths {
                readCacheStore.invalidateFile(sessionID: context.sessionID, relativePath: modifiedPath)
            }
        }
    }

    /// Исполняет контур `PostToolUse` и дописывает сгенерированные хуками лог-записи.
    func evaluatePostToolHooks(
        call: AgentToolCall,
        context: AgentToolExecutionContext,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) async {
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
    }

    static func makeRejectionOutcome(
        call: AgentToolCall,
        actorTag: AgentActorTag,
        level: AgentLogLevel,
        message: String,
        summary: String,
        logs: inout [AgentRuntimeLogRecord]
    ) -> AgentToolDispatchOutcome {
        logs.append(
            AgentRuntimeLogRecord(
                level: level,
                actorTag: actorTag,
                message: "\(AgentToolTokens.logToolPrefix)\(AgentToolTokens.singleSpaceString)\(message)"
            )
        )
        return AgentToolDispatchOutcome(
            result: AgentToolResult(
                toolCallID: call.id,
                toolName: call.toolName,
                content: message,
                isError: true
            ),
            argumentSummary: summary,
            emittedLogs: logs
        )
    }
}
