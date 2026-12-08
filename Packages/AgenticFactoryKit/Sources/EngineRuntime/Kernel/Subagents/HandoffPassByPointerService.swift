// ABOUTME: EngineRuntime/Kernel/Subagents/HandoffPassByPointerService.swift
// ROLE: Резолв конвертов #H-N по ссылкам (Pass-by-Pointer), XML-инъекция <inbound_handoff> и синтез детерминированных фолбэк-конвертов.
// BOUNDARIES: Nonisolated Sendable-сервис; запрещены зависимости от SwiftUI, @MainActor и передача полного тела в UI-поток AgentEventBus.
// CONTEXT: Связывает SessionHandoffBlackboard, SessionAgentTreeRegistry и AgentKernel для передачи знаний между агентами без копипасты.

package import Domain
import Foundation

/// Ошибка резолва входного указателя `#H-N` на доске `SessionHandoffBlackboard`.
struct MissingInboundHandoffError: Error, Sendable, Equatable {
    let missingID: HandoffID
    let message: String
}

/// Запрос на синтез детерминированного фолбэк-конверта `HandoffEnvelope` при завершении хода без `complete_handoff`.
struct FallbackHandoffSynthesisRequest: Sendable {
    let sessionID: UUID
    let authorAgentID: AgentInstanceID
    let authorRoleSlug: String
    let recipientAgentID: AgentInstanceID?
    let responseText: String
    let modifiedPaths: [String]
    let workingSnapshot: SubagentWorkingContextSnapshot
    let turnSequence: Int
}

/// Запрос на публикацию эскалационного конверта `architectural_blocker` при исчерпании раундов ревью.
struct MaxRoundsEscalationRequest: Sendable {
    let sessionID: UUID
    let parentAgentID: AgentInstanceID
    let authorEnvelope: HandoffEnvelope
    let verifierEnvelope: HandoffEnvelope
    let maxRounds: Int
    let turnSequence: Int
}

/// Сервис разрешения указателей `#H-N` (`Pass-by-Pointer`), форматирования `<inbound_handoff>` и синтеза
/// фолбэк-конвертов.
struct HandoffPassByPointerService: Sendable {
    private enum Tokens {
        static let missingPrefix = "Referenced input handoff '"
        static let missingSuffix = "' was not found on SessionHandoffBlackboard."
        static let allowedPathsDirectiveHeader = "\n\n[Allowed Paths Scope]: "
        static let targetNodesDirectiveHeader = "\n[Scoped .context/ Nodes]: "
        static let keyValueEquals = "="
        static let anchorLinePrefix = "#L"
        static let anchorLineDash = "-L"
        static let bulletPrefix = "- "
        static let rolePairOpen = " ("
        static let rolePairClose = ")"
        static let markdownHeadingChars = CharacterSet(charactersIn: "#-* \t")
        static let fallbackSummaryPrefix = "Synthesized fallback handoff from working context ("
        static let fallbackSummaryFilesInfix = " touched files, "
        static let fallbackSummaryNodesInfix = " queried nodes)."
        static let fallbackHeadlineSuffix = " completed delegated objective"
        static let blockerRiskSummary = "Agent reported ARCHITECTURAL_BLOCKER during execution."
        static let maxRoundsEscalationHeadlinePrefix = "[MAX_VERIFICATION_ROUNDS_EXCEEDED] "
        static let maxRoundsEscalationInfix = " rounds exhausted on "
        static let maxRoundsEscalationSummaryPrefix =
            "Author <-> Verifier loop exhausted maximum verification rounds ("
        static let maxRoundsEscalationSummaryInfix = "). Latest verifier report from "
        static let colonSpace = ": "
    }

    package init() {}

    /// Загружает полные конверты `HandoffEnvelope` по списку `handoffIDs` из `SessionHandoffBlackboard` (с подгрузкой
    /// блобов `> 32 KB`).
    func loadInboundEnvelopes(
        sessionID: UUID,
        handoffIDs: [HandoffID],
        blackboard: SessionHandoffBlackboard
    ) async -> Result<[HandoffEnvelope], MissingInboundHandoffError> {
        guard !handoffIDs.isEmpty else {
            return .success([])
        }
        if !blackboard.isSessionLoaded(sessionID) {
            _ = try? await blackboard.replaySession(sessionID)
        }
        var loaded: [HandoffEnvelope] = []
        loaded.reserveCapacity(handoffIDs.count)
        for handoffID in handoffIDs {
            let resolved: HandoffEnvelope? = if let full = try? await blackboard.loadFullEnvelope(
                sessionID: sessionID,
                handoffID: handoffID
            ) {
                full
            } else {
                blackboard.envelope(sessionID: sessionID, handoffID: handoffID)
            }
            guard let envelope = resolved else {
                let msg = "\(Tokens.missingPrefix)\(handoffID.displayTag)\(Tokens.missingSuffix)"
                return .failure(MissingInboundHandoffError(missingID: handoffID, message: msg))
            }
            loaded.append(envelope)
        }
        return .success(loaded)
    }

    /// Формирует входной бриф агента с инъекцией `<inbound_handoff id="H-N" from="...">`, `<skill_parameters>` и
    /// разрешённых областей.
    package static func formatInboundBrief(
        objective: String,
        allowedPaths: [String],
        targetNodes: [String],
        inboundEnvelopes: [HandoffEnvelope] = [],
        skillParameters: [String: String] = [:]
    ) -> String {
        var sections: [String] = []
        if !inboundEnvelopes.isEmpty {
            sections.append(contentsOf: inboundEnvelopes.map { formatInboundHandoffXML($0) })
        }
        if !skillParameters.isEmpty {
            sections.append(formatSkillParametersXML(skillParameters))
        }

        var body = objective.trimmingCharacters(in: .whitespacesAndNewlines)
        if !allowedPaths.isEmpty {
            body += "\(Tokens.allowedPathsDirectiveHeader)\(allowedPaths.joined(separator: HarnessTokens.commaSeparator))"
        }
        if !targetNodes.isEmpty {
            body += "\(Tokens.targetNodesDirectiveHeader)\(targetNodes.joined(separator: HarnessTokens.commaSeparator))"
        }
        sections.append(body)
        return sections.joined(separator: AgentToolTokens.paragraphSeparator)
    }

    /// Рендерит канонический XML-блок `<inbound_handoff id="H-N" from="...">...</inbound_handoff>`.
    package static func formatInboundHandoffXML(_ envelope: HandoffEnvelope) -> String {
        let escapedHeadline = HarnessTokens.escapeXML(envelope.headline)
        let openTag = "\(SquadOrchestrationTokens.inboundHandoffOpenPrefix)\(envelope.id.rawValue)"
            + "\(SquadOrchestrationTokens.inboundHandoffFromAttr)\(envelope.authorAgentID.rawValue)"
            + "\(SquadOrchestrationTokens.inboundHandoffRoleAttr)\(envelope.authorRoleSlug)"
            + "\(SquadOrchestrationTokens.inboundHandoffStatusAttr)\(envelope.status.rawValue)"
            + "\(SquadOrchestrationTokens.inboundHandoffHeadlineAttr)\(escapedHeadline)"
            + "\(SquadOrchestrationTokens.inboundHandoffOpenClose)"

        var lines: [String] = [
            openTag,
            SquadOrchestrationTokens.inboundSummaryOpenTag,
            envelope.summary,
            SquadOrchestrationTokens.inboundSummaryCloseTag
        ]
        if !envelope.exactAnchors.isEmpty {
            lines.append(SquadOrchestrationTokens.inboundAnchorsOpenTag)
            for anchor in envelope.exactAnchors {
                lines.append(formatExactAnchorLine(anchor))
            }
            lines.append(SquadOrchestrationTokens.inboundAnchorsCloseTag)
        }
        if !envelope.openRisks.isEmpty {
            lines.append(SquadOrchestrationTokens.inboundRisksOpenTag)
            for risk in envelope.openRisks {
                lines.append("\(Tokens.bulletPrefix)\(risk)")
            }
            lines.append(SquadOrchestrationTokens.inboundRisksCloseTag)
        }
        lines.append(SquadOrchestrationTokens.inboundHandoffCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }

    /// Синтезирует и публикует детерминированный `HandoffEnvelope` из `SubagentWorkingContextSnapshot`, когда агент
    /// завершил ход без вызова `complete_handoff`.
    func synthesizeAndPublishFallbackEnvelope(
        _ request: FallbackHandoffSynthesisRequest,
        kernel: AgentKernel,
        agentTreeRegistry: SessionAgentTreeRegistry
    ) async -> HandoffEnvelope {
        let hasBlocker = request.responseText.contains(AgentToolTokens.executionArchitecturalBlockerPrefix)
        let status: HandoffOutcomeStatus = hasBlocker ? .architecturalBlocker : .completed
        let headline = Self.extractFallbackHeadline(
            from: request.responseText,
            snapshot: request.workingSnapshot,
            agentID: request.authorAgentID
        )
        let summary = request.responseText.trimmedNonEmpty
            ?? "\(Tokens.fallbackSummaryPrefix)\(request.workingSnapshot.touchedFiles.count)\(Tokens.fallbackSummaryFilesInfix)\(request.workingSnapshot.queriedNodeIDs.count)\(Tokens.fallbackSummaryNodesInfix)"
        let anchors = request.workingSnapshot.touchedFiles.map { HandoffExactAnchor(relativePath: $0.relativePath) }
        var combinedModified = request.modifiedPaths
        for item in request.workingSnapshot.touchedFiles
            where item.wasModified && !combinedModified.contains(item.relativePath) {
            combinedModified.append(item.relativePath)
        }
        let openRisks = hasBlocker ? [Tokens.blockerRiskSummary] : []

        return await publishAndRecordEnvelope(
            HandoffPublishRequest(
                sessionID: request.sessionID,
                authorAgentID: request.authorAgentID,
                authorRoleSlug: request.authorRoleSlug,
                recipientAgentID: request.recipientAgentID,
                status: status,
                headline: headline,
                summary: summary,
                exactAnchors: anchors,
                openRisks: openRisks,
                modifiedRelativePaths: combinedModified,
                turnSequence: request.turnSequence
            ),
            kernel: kernel,
            agentTreeRegistry: agentTreeRegistry
        )
    }

    /// Публикует эскалационный конверт `architectural_blocker` при исчерпании `maxVerificationRounds` в цикле
    /// `Author ⇄ Verifier`.
    func publishMaxRoundsEscalationEnvelope(
        _ request: MaxRoundsEscalationRequest,
        kernel: AgentKernel,
        agentTreeRegistry: SessionAgentTreeRegistry
    ) async -> HandoffEnvelope {
        let rawHeadline = "\(Tokens.maxRoundsEscalationHeadlinePrefix)\(request.maxRounds)"
            + "\(Tokens.maxRoundsEscalationInfix)\(request.authorEnvelope.authorAgentID.rawValue)"
        let headline = String(rawHeadline.prefix(AgentToolTokens.handoffHeadlineMaxLength))
        let summary = "\(Tokens.maxRoundsEscalationSummaryPrefix)\(request.maxRounds)"
            + "\(Tokens.maxRoundsEscalationSummaryInfix)\(request.verifierEnvelope.id.displayTag)"
            + "\(Tokens.colonSpace)\(request.verifierEnvelope.summary)"
        return await publishAndRecordEnvelope(
            HandoffPublishRequest(
                sessionID: request.sessionID,
                authorAgentID: request.verifierEnvelope.authorAgentID,
                authorRoleSlug: request.verifierEnvelope.authorRoleSlug,
                recipientAgentID: request.parentAgentID,
                status: .architecturalBlocker,
                headline: headline,
                summary: summary,
                exactAnchors: request.verifierEnvelope.exactAnchors.isEmpty
                    ? request.authorEnvelope.exactAnchors
                    : request.verifierEnvelope.exactAnchors,
                openRisks: request.verifierEnvelope.openRisks,
                modifiedRelativePaths: request.authorEnvelope.modifiedRelativePaths,
                turnSequence: request.turnSequence
            ),
            kernel: kernel,
            agentTreeRegistry: agentTreeRegistry
        )
    }

    private func publishAndRecordEnvelope(
        _ publishRequest: HandoffPublishRequest,
        kernel: AgentKernel,
        agentTreeRegistry: SessionAgentTreeRegistry
    ) async -> HandoffEnvelope {
        let envelope: HandoffEnvelope = if let persisted = try? await kernel.handoffBlackboard
            .publishAndPersist(publishRequest) {
            persisted
        } else {
            kernel.handoffBlackboard.publish(publishRequest)
        }
        agentTreeRegistry.recordOutboundHandoff(
            sessionID: publishRequest.sessionID,
            authorAgentID: publishRequest.authorAgentID,
            handoffID: envelope.id
        )
        _ = try? await kernel.recordSquadLifecycleEvent(
            sessionID: publishRequest.sessionID,
            actorTag: publishRequest.authorAgentID,
            payload: .handoffPublished(projection: envelope.makeChipProjection())
        )
        return envelope
    }

    private static func formatSkillParametersXML(_ parameters: [String: String]) -> String {
        var lines: [String] = [SquadOrchestrationTokens.skillParametersOpenTag]
        for key in parameters.keys.sorted() {
            if let value = parameters[key] {
                lines.append("\(key)\(Tokens.keyValueEquals)\(value)")
            }
        }
        lines.append(SquadOrchestrationTokens.skillParametersCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }

    private static func formatExactAnchorLine(_ anchor: HandoffExactAnchor) -> String {
        var line = "\(Tokens.bulletPrefix)\(anchor.relativePath)"
        if let start = anchor.startLine {
            line += "\(Tokens.anchorLinePrefix)\(start)"
            if let end = anchor.endLine, end > start {
                line += "\(Tokens.anchorLineDash)\(end)"
            }
        }
        if let symbol = anchor.symbolName, !symbol.isEmpty {
            line += "\(Tokens.rolePairOpen)\(symbol)\(Tokens.rolePairClose)"
        }
        return line
    }

    private static func extractFallbackHeadline(
        from responseText: String,
        snapshot: SubagentWorkingContextSnapshot,
        agentID: AgentInstanceID
    ) -> String {
        let firstNonEmptyLine = responseText
            .split(separator: AgentToolTokens.newlineCharacter)
            .map { $0.trimmingCharacters(in: Tokens.markdownHeadingChars) }
            .first { !$0.isEmpty }
        let candidate = firstNonEmptyLine
            ?? snapshot.activeBrief?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? "\(agentID.displayLabel)\(Tokens.fallbackHeadlineSuffix)"
        return String(candidate.prefix(AgentToolTokens.handoffHeadlineMaxLength))
    }
}
