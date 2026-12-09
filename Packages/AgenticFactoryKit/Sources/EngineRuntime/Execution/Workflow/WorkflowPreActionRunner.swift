// ABOUTME: EngineRuntime/Execution/Workflow/WorkflowPreActionRunner.swift
// ROLE: Детерминированный исполнитель пред-действий фаз воркфлоу (query_context, git diff, #H-N) с нулевой тратой токенов LLM.
// BOUNDARIES: Nonisolated Sendable-структура; запрещены вызовы LLM и мутирующие операции с файлами или Git.
// CONTEXT: Выполняет WorkflowPreActionKind при входе в фазу перед первым шагом LLM в AgentReActLoopRunner.

package import Domain
package import EngineSandbox
import Foundation

/// Результат выполнения детерминированных пред-действий перед входом в фазу воркфлоу.
package struct WorkflowPreActionOutput: Sendable, Equatable {
    package let contextBlock: String?
    package let emittedLogs: [AgentRuntimeLogRecord]

    package init(contextBlock: String?, emittedLogs: [AgentRuntimeLogRecord] = []) {
        self.contextBlock = contextBlock
        self.emittedLogs = emittedLogs
    }
}

/// Детерминированный исполнитель `preActions` при входе агента в новую фазу воркфлоу.
package struct WorkflowPreActionRunner: Sendable {
    private enum Tokens {
        static let logPrefix = "[WORKFLOW_PRE_ACTION]"
        static let blockHeaderPrefix = "<workflow_phase_pre_actions phase=\""
        static let blockHeaderClose = "\">"
        static let blockFooter = "</workflow_phase_pre_actions>"
        static let actionOpenPrefix = "  <pre_action type=\""
        static let actionOpenClose = "\">"
        static let actionClose = "  </pre_action>"
        static let notGitRepoNotice = "Workspace is not a Git repository."
        static let cleanWorkingTreeNotice = "Working tree is clean (no uncommitted git status or diff)."
        static let noContextToolNotice = "No workspace tool context available for pre-action."
        static let noInboundHandoffsNotice = "No inbound #H-N handoffs attached."
        static let inboundBriefReferencePrefix = "Attached inbound handoffs already present in initial brief: "
        static let contextIndexCallID = "preaction-context-index"
        static let contextNodeCallIDPrefix = "preaction-context-"
        static let quoteCharacter: Character = "\""
        static let gitStatusHeader = "git status --short:\n"
        static let gitDiffHeader = "git diff:\n"
        static let defaultContextDepth = 1
        static let gitStatusCommand = "status"
        static let gitShortFlag = "--short"
        static let gitDiffCommand = "diff"
        static let maxDiffCharacters = 24000
    }

    private let gitRunner: SafeGitCommandRunner
    private let queryContextExecutor: QueryContextToolExecutor

    package init(
        gitRunner: SafeGitCommandRunner = SafeGitCommandRunner(),
        queryContextExecutor: QueryContextToolExecutor = QueryContextToolExecutor()
    ) {
        self.gitRunner = gitRunner
        self.queryContextExecutor = queryContextExecutor
    }

    /// Извлекает компактную сводку ID уже прикреплённых в начальном брифе `<inbound_handoff id="...">`.
    package static func extractInboundHandoffSummary(from messages: [LLMChatMessage]) -> String? {
        let prefix = SquadOrchestrationTokens.inboundHandoffOpenPrefix
        var foundIDs: [String] = []
        var seen: Set<String> = []
        for message in messages where message.role == .user {
            var searchStart = message.content.startIndex
            while let range = message.content.range(of: prefix, range: searchStart ..< message.content.endIndex) {
                let idStart = range.upperBound
                guard let idEnd = message.content[idStart...].firstIndex(of: Tokens.quoteCharacter) else {
                    break
                }
                let rawID = String(message.content[idStart ..< idEnd])
                if !rawID.isEmpty, seen.insert(rawID).inserted {
                    foundIDs.append(rawID)
                }
                searchStart = message.content.index(after: idEnd)
            }
        }
        guard !foundIDs.isEmpty else {
            return nil
        }
        return "\(Tokens.inboundBriefReferencePrefix)\(foundIDs.joined(separator: HarnessTokens.commaSeparator))"
    }

    /// Выполняет все `preActions` указанной фазы и возвращает структурированный блок контекста.
    package func run(
        phaseID: WorkflowPhaseID,
        preActions: [WorkflowPreActionKind],
        toolContext: AgentToolExecutionContext?,
        inboundHandoffSummary: String? = nil
    ) async -> WorkflowPreActionOutput {
        guard !preActions.isEmpty else {
            return WorkflowPreActionOutput(contextBlock: nil)
        }

        var sections: [String] = []
        var logs: [AgentRuntimeLogRecord] = []

        for action in preActions {
            let content = await executeSingleAction(
                action,
                toolContext: toolContext,
                inboundHandoffSummary: inboundHandoffSummary
            )
            sections.append(
                "\(Tokens.actionOpenPrefix)\(action.rawValue)\(Tokens.actionOpenClose)\n"
                    + "\(content)\n\(Tokens.actionClose)"
            )
            if let actorTag = toolContext?.actorTag {
                logs.append(
                    AgentRuntimeLogRecord(
                        level: .info,
                        actorTag: actorTag,
                        message: "\(Tokens.logPrefix) \(phaseID.rawValue): \(action.rawValue)"
                    )
                )
            }
        }

        let block = ([
            "\(Tokens.blockHeaderPrefix)\(phaseID.rawValue)\(Tokens.blockHeaderClose)"
        ] + sections + [Tokens.blockFooter]).joined(separator: AgentToolTokens.newlineString)

        return WorkflowPreActionOutput(contextBlock: block, emittedLogs: logs)
    }

    private func executeSingleAction(
        _ action: WorkflowPreActionKind,
        toolContext: AgentToolExecutionContext?,
        inboundHandoffSummary: String?
    ) async -> String {
        switch action {
        case .queryTargetContextNodes:
            await executeQueryContextNodes(toolContext: toolContext)
        case .collectGitDiff:
            await executeCollectGitDiff(toolContext: toolContext)
        case .loadInboundHandoffs:
            inboundHandoffSummary?.trimmedNonEmpty ?? Tokens.noInboundHandoffsNotice
        }
    }

    private func executeQueryContextNodes(toolContext: AgentToolExecutionContext?) async -> String {
        guard let toolContext else {
            return Tokens.noContextToolNotice
        }
        let targetNodeIDs = (toolContext.scopedContextNodeIDs ?? []).sorted()
        if targetNodeIDs.isEmpty {
            let result = await queryContextExecutor.execute(
                callID: Tokens.contextIndexCallID,
                argumentsJSON: AgentToolTokens.emptyJSONObject,
                context: toolContext
            )
            return result.content
        }

        var chunks: [String] = []
        chunks.reserveCapacity(targetNodeIDs.count)
        for (index, nodeID) in targetNodeIDs.enumerated() {
            let payload: [String: Any] = [
                AgentToolTokens.nodeIDParam: nodeID,
                AgentToolTokens.depthParam: Tokens.defaultContextDepth,
                AgentToolTokens.includeASTParam: true
            ]
            let argsJSON = Self.encodeJSON(payload)
            let result = await queryContextExecutor.execute(
                callID: "\(Tokens.contextNodeCallIDPrefix)\(index)",
                argumentsJSON: argsJSON,
                context: toolContext
            )
            chunks.append(result.content)
        }
        return chunks.joined(separator: AgentToolTokens.paragraphSeparator)
    }

    private func executeCollectGitDiff(toolContext: AgentToolExecutionContext?) async -> String {
        guard let rootURL = toolContext?.workspaceAuthority.rootDirectoryURL else {
            return Tokens.noContextToolNotice
        }
        guard gitRunner.isGitRepository(at: rootURL) else {
            return Tokens.notGitRepoNotice
        }

        let statusOutput = await gitRunner.runGitAsync(
            subcommandArguments: [Tokens.gitStatusCommand, Tokens.gitShortFlag],
            in: rootURL
        )
        let diffOutput = await gitRunner.runGitAsync(
            subcommandArguments: [Tokens.gitDiffCommand],
            in: rootURL
        )

        var parts: [String] = []
        let statusText = statusOutput.stdoutUTF8
        if !statusText.isEmpty {
            parts.append("\(Tokens.gitStatusHeader)\(statusText)")
        }
        let diffText = diffOutput.stdoutUTF8
        if !diffText.isEmpty {
            let boundedDiff = diffText.count > Tokens.maxDiffCharacters
                ? String(diffText.prefix(Tokens.maxDiffCharacters)) + AgentToolTokens.truncationNoticeSuffix
                : diffText
            parts.append("\(Tokens.gitDiffHeader)\(boundedDiff)")
        }
        return parts.isEmpty ? Tokens.cleanWorkingTreeNotice : parts
            .joined(separator: AgentToolTokens.paragraphSeparator)
    }

    private static func encodeJSON(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let raw = String(data: data, encoding: .utf8) else {
            return AgentToolTokens.emptyJSONObject
        }
        return raw
    }
}
