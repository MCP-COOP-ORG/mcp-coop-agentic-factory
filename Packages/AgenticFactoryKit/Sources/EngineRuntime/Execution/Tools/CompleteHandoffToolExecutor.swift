// ABOUTME: EngineRuntime/Execution/Tools/CompleteHandoffToolExecutor.swift
// ROLE: Исполнитель инструмента complete_handoff со строгой валидацией конверта #H-N, записью в SessionHandoffBlackboard и эмиссией HandoffChipProjection.
// BOUNDARIES: Nonisolated-структура; запрещены UI-зависимости, @MainActor и передача полного тела конверта в поток UI-событий AgentEventBus.
// CONTEXT: Публикует иммутабельные конверты HandoffEnvelope в RAM/JSONL/Blob доски сессии и отправляет тонкий паспорт чипа через AgentEventBus.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Опциональные хуки контекста сессии и дерева агентов для обогащения публикуемого конверта `complete_handoff`.
package struct CompleteHandoffToolHooks: Sendable {
    package let resolveRecipientAgentID: (@Sendable (_ sessionID: UUID, _ authorID: AgentInstanceID)
        -> AgentInstanceID?)?
    package let resolveModifiedPaths: (@Sendable (_ sessionID: UUID, _ authorID: AgentInstanceID) -> [String])?
    package let resolveTurnSequence: (@Sendable (_ sessionID: UUID) async -> Int)?
    package let recordSessionEvent: (@Sendable (AgentSessionEvent) async -> Void)?
    package let onEnvelopePublished: (@Sendable (HandoffEnvelope) async -> Void)?

    package init(
        resolveRecipientAgentID: (@Sendable (_ sessionID: UUID, _ authorID: AgentInstanceID) -> AgentInstanceID?)? =
            nil,
        resolveModifiedPaths: (@Sendable (_ sessionID: UUID, _ authorID: AgentInstanceID) -> [String])? = nil,
        resolveTurnSequence: (@Sendable (_ sessionID: UUID) async -> Int)? = nil,
        recordSessionEvent: (@Sendable (AgentSessionEvent) async -> Void)? = nil,
        onEnvelopePublished: (@Sendable (HandoffEnvelope) async -> Void)? = nil
    ) {
        self.resolveRecipientAgentID = resolveRecipientAgentID
        self.resolveModifiedPaths = resolveModifiedPaths
        self.resolveTurnSequence = resolveTurnSequence
        self.recordSessionEvent = recordSessionEvent
        self.onEnvelopePublished = onEnvelopePublished
    }
}

/// Исполнитель инструмента `complete_handoff` для атомарной публикации отчёта `#H-N` на `SessionHandoffBlackboard`.
struct CompleteHandoffToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens {
        static let relativePathAlias = "relative_path"
        static let symbolParam = "symbol"
        static let symbolNameAlias = "symbol_name"
        static let minLineNumber = 1
        static let defaultTurnSequence = 0
        static let invalidStatusPrefix = "Invalid 'status' value '"
        static let invalidStatusInfix = "'. Allowed values: "
        static let emptyHeadlineError = "Parameter 'headline' must be a non-empty single-line summary."
        static let headlineTooLongPrefix = "Parameter 'headline' exceeds maximum length of "
        static let headlineTooLongSuffix = " characters."
        static let emptySummaryError = "Parameter 'summary' must be a non-empty structured report."
        static let invalidAnchorsTypeError = "Parameter 'exact_anchors' must be an array of anchor objects."
        static let invalidAnchorItemError = "Each item in 'exact_anchors' must be a JSON object with a non-empty 'path'."
        static let invalidAnchorStartLineError = "Anchor 'start_line' must be an integer >= 1."
        static let invalidAnchorEndLineError = "Anchor 'end_line' must be an integer >= 'start_line' (>= 1)."
        static let invalidOpenRisksTypeError = "Parameter 'open_risks' must be an array of strings."
        static let persistFailedPrefix = "Failed to publish handoff envelope: "
    }

    package let kind: AgentToolKind = .completeHandoff
    private let handoffBlackboard: SessionHandoffBlackboard
    private let eventBus: AgentEventBus?
    private let hooks: CompleteHandoffToolHooks
    private let systemHarnessProvider: any SystemHarnessProviding

    package init(
        handoffBlackboard: SessionHandoffBlackboard,
        eventBus: AgentEventBus? = nil,
        hooks: CompleteHandoffToolHooks = CompleteHandoffToolHooks(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.handoffBlackboard = handoffBlackboard
        self.eventBus = eventBus
        self.hooks = hooks
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .completeHandoff)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(
            callID: callID,
            argumentsJSON: argumentsJSON
        ) { args throws(AgentToolValidationError) in
            let validated = try Self.validatePayload(in: args)
            if let workflow = systemHarnessProvider.resolvedWorkflow(for: context.actorTag) {
                let outputInput = HandoffOutputValidationInput(
                    status: validated.status,
                    headline: validated.headline,
                    summary: validated.summary,
                    exactAnchors: validated.exactAnchors,
                    openRisks: validated.openRisks
                )
                if let outputError = WorkflowOutputValidator.validate(
                    outputInput,
                    requirement: workflow.outputRequirement,
                    workflowID: workflow.id
                ) {
                    throw AgentToolValidationError(outputError)
                }
            }
            return await publishValidatedHandoff(validated, callID: callID, context: context)
        }
    }

    private func publishValidatedHandoff(
        _ validated: ValidatedHandoffPayload,
        callID: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        let recipientID = hooks.resolveRecipientAgentID?(context.sessionID, context.actorTag)
        let modifiedPaths = hooks.resolveModifiedPaths?(context.sessionID, context.actorTag) ?? []
        let turnSequence = await hooks.resolveTurnSequence?(context.sessionID) ?? Tokens.defaultTurnSequence
        let request = HandoffPublishRequest(
            sessionID: context.sessionID,
            authorAgentID: context.actorTag,
            authorRoleSlug: context.actorTag.roleSlug,
            recipientAgentID: recipientID,
            status: validated.status,
            headline: validated.headline,
            summary: validated.summary,
            exactAnchors: validated.exactAnchors,
            openRisks: validated.openRisks,
            modifiedRelativePaths: modifiedPaths,
            turnSequence: turnSequence
        )

        let envelope: HandoffEnvelope
        do {
            envelope = try await handoffBlackboard.publishAndPersist(request)
        } catch {
            return errorResult(
                callID: callID,
                content: "\(Tokens.persistFailedPrefix)\(error.localizedDescription)"
            )
        }

        let handoffEvent = AgentSessionEvent(
            sessionID: context.sessionID,
            actorTag: context.actorTag,
            payload: .handoffPublished(projection: envelope.makeChipProjection())
        )
        if let recordSessionEvent = hooks.recordSessionEvent {
            await recordSessionEvent(handoffEvent)
        } else if let eventBus {
            await eventBus.publish(handoffEvent)
        }
        await hooks.onEnvelopePublished?(envelope)
        return successResult(callID: callID, content: Self.formatConfirmation(for: envelope))
    }

    // MARK: - Строгая валидация полей конверта complete_handoff

    private struct ValidatedHandoffPayload {
        let status: HandoffOutcomeStatus
        let headline: String
        let summary: String
        let exactAnchors: [HandoffExactAnchor]
        let openRisks: [String]
    }

    private static func validatePayload(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> ValidatedHandoffPayload {
        let rawStatus = try AgentToolArgumentDecoder.requireString(AgentToolTokens.statusParam, in: args)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let status = HandoffOutcomeStatus(rawValue: rawStatus.lowercased()) else {
            let allowed = HandoffOutcomeStatus.allCases.map(\.rawValue)
                .joined(separator: HarnessTokens.commaSeparator)
            throw AgentToolValidationError(
                "\(Tokens.invalidStatusPrefix)\(rawStatus)\(Tokens.invalidStatusInfix)\(allowed)"
            )
        }

        let rawHeadline = try AgentToolArgumentDecoder.requireString(AgentToolTokens.headlineParam, in: args)
            .replacingOccurrences(of: AgentToolTokens.newlineString, with: AgentToolTokens.singleSpaceString)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawHeadline.isEmpty else {
            throw AgentToolValidationError(Tokens.emptyHeadlineError)
        }
        guard rawHeadline.count <= AgentToolTokens.handoffHeadlineMaxLength else {
            throw AgentToolValidationError(
                "\(Tokens.headlineTooLongPrefix)\(AgentToolTokens.handoffHeadlineMaxLength)\(Tokens.headlineTooLongSuffix)"
            )
        }

        let rawSummary = try AgentToolArgumentDecoder.requireString(AgentToolTokens.summaryParam, in: args)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawSummary.isEmpty else {
            throw AgentToolValidationError(Tokens.emptySummaryError)
        }

        let anchors = try parseExactAnchors(in: args)
        let risks = try parseOpenRisks(in: args)
        return ValidatedHandoffPayload(
            status: status,
            headline: rawHeadline,
            summary: rawSummary,
            exactAnchors: anchors,
            openRisks: risks
        )
    }

    private static func parseExactAnchors(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> [HandoffExactAnchor] {
        guard let rawValue = args[AgentToolTokens.exactAnchorsParam], !(rawValue is NSNull) else {
            return []
        }
        guard let rawArray = rawValue as? [Any] else {
            throw AgentToolValidationError(Tokens.invalidAnchorsTypeError)
        }
        var anchors: [HandoffExactAnchor] = []
        anchors.reserveCapacity(rawArray.count)
        for element in rawArray {
            guard let itemDict = element as? [String: Any],
                  let rawPath = AgentToolArgumentDecoder.optionalString(
                      AgentToolTokens.pathParam,
                      aliases: [Tokens.relativePathAlias],
                      in: itemDict
                  )?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !rawPath.isEmpty else {
                throw AgentToolValidationError(Tokens.invalidAnchorItemError)
            }
            let startLine = try parseValidatedAnchorLine(
                key: AgentToolTokens.startLineParam,
                in: itemDict,
                minimum: Tokens.minLineNumber,
                errorMessage: Tokens.invalidAnchorStartLineError
            )
            let endLine = try parseValidatedAnchorLine(
                key: AgentToolTokens.endLineParam,
                in: itemDict,
                minimum: startLine ?? Tokens.minLineNumber,
                errorMessage: Tokens.invalidAnchorEndLineError
            )
            let symbol = AgentToolArgumentDecoder.optionalString(
                Tokens.symbolParam,
                aliases: [Tokens.symbolNameAlias],
                in: itemDict
            )?.trimmingCharacters(in: .whitespacesAndNewlines)
            anchors.append(
                HandoffExactAnchor(
                    relativePath: rawPath,
                    startLine: startLine,
                    endLine: endLine,
                    symbolName: (symbol?.isEmpty == true) ? nil : symbol
                )
            )
        }
        return anchors
    }

    private static func parseValidatedAnchorLine(
        key: String,
        in dict: [String: Any],
        minimum: Int,
        errorMessage: String
    ) throws(AgentToolValidationError) -> Int? {
        guard let raw = dict[key], !(raw is NSNull) else {
            return nil
        }
        guard let parsed = AgentToolArgumentDecoder.optionalInt(key, in: dict),
              parsed >= minimum else {
            throw AgentToolValidationError(errorMessage)
        }
        return parsed
    }

    private static func parseOpenRisks(
        in args: [String: Any]
    ) throws(AgentToolValidationError) -> [String] {
        guard let rawValue = args[AgentToolTokens.openRisksParam], !(rawValue is NSNull) else {
            return []
        }
        guard let rawArray = rawValue as? [Any] else {
            throw AgentToolValidationError(Tokens.invalidOpenRisksTypeError)
        }
        var risks: [String] = []
        risks.reserveCapacity(rawArray.count)
        for item in rawArray {
            guard let text = item as? String else {
                throw AgentToolValidationError(Tokens.invalidOpenRisksTypeError)
            }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                risks.append(trimmed)
            }
        }
        return risks
    }

    private static func formatConfirmation(for envelope: HandoffEnvelope) -> String {
        let recipientSegment = envelope.recipientAgentID.map { " | to: \($0.rawValue)" } ?? ""
        return "Published handoff \(envelope.id.displayTag) [status: \(envelope.status.rawValue)\(recipientSegment) | anchors: \(envelope.exactAnchors.count) | open_risks: \(envelope.openRisks.count)]: \(envelope.headline)"
    }
}
