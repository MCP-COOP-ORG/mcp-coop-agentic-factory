//
//  BrowserToolExecutors.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Четыре исполнителя инструментов [SA-4] Browser (browser_navigate, browser_snapshot, browser_act, browser_screenshot) с детерминированным блоком <browser_host_facts> и перехватом Human Handoff (con-runtime-hardened-browser AC-1, AC-3, AC-6, AC-7 / SRP / DIP / Sendable)
//

import Foundation

// MARK: - Единое детерминированное форматирование ответов и Human Handoff (100% DRY / AC-6, AC-7)

nonisolated private enum BrowserToolExecutionHelper {
    static let blockSeparator = "\n\n"
    static let externalWebModeValue = BrowserEnvelopeSyntaxTokens.externalWebLabel
    static let localDevPreviewModePrefix = BrowserEnvelopeSyntaxTokens.localDevPreviewModeValue

    static func appendHostFacts(_ body: String, hostFacts: BrowserHostFactsSnapshot) -> String {
        "\(body)\(blockSeparator)\(hostFacts.formattedHostFactsBlock())"
    }

    static func formatHandoffMessage(
        state: BrowserHumanHandoffState,
        hostFacts: BrowserHostFactsSnapshot
    ) -> String {
        let header = "\(AgentToolTokens.browserHumanHandoffRequiredPrefix) Sensitive page requires user Interactive Takeover (\(state.reason.rawValue)) at origin '\(state.origin)' (\(state.url)). Detected signal: \(state.detectedSignal). STOP invoking browser tools immediately and report this handoff to [MA] Orchestrator so the user can complete verification and press Resume Agent."
        return appendHostFacts(header, hostFacts: hostFacts)
    }

    static func formatErrorMessage(_ error: any Error, hostFacts: BrowserHostFactsSnapshot) -> String {
        let detail: String
        if let sandboxError = error as? BrowserSandboxError {
            switch sandboxError {
            case let .blockedScheme(scheme):
                detail = "Navigation blocked: scheme '\(scheme)' is forbidden in hardened browser sandbox (only https, http, about:blank are allowed)."
            case let .blockedHorizonOrigin(origin):
                detail = "Navigation blocked by Split-Horizon policy (\(hostFacts.horizonMode.canonicalIdentifier)): origin '\(origin)' is outside the permitted network horizon."
            case let .downloadExceedsSizeLimit(bytes):
                detail = "Download aborted and deleted: size (\(bytes) bytes) exceeds the \(SandboxTokens.maxBrowserDownloadBytes)-byte quarantine limit."
            case let .invalidElementReference(ref):
                detail = "Invalid or stale interactive element [ref=\(ref)]. Call 'browser_snapshot' first to refresh current [ref=N] indices."
            case let .navigationFailed(reason):
                detail = "Browser operation failed: \(reason)"
            case let .humanHandoffRequired(state):
                return formatHandoffMessage(state: state, hostFacts: hostFacts)
            }
        } else {
            detail = error.localizedDescription
        }
        return appendHostFacts(detail, hostFacts: hostFacts)
    }

    static func parseHorizonMode(from args: [String: Any]) throws(AgentToolValidationError) -> BrowserNetworkHorizonMode? {
        guard let rawMode = AgentToolArgumentDecoder.optionalString(AgentToolTokens.horizonModeParam, in: args)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() else {
            if let explicitPort = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.localPreviewPortParam, in: args) {
                return try makeLocalPreviewMode(rawPort: explicitPort)
            }
            return nil
        }
        if rawMode == externalWebModeValue {
            return .externalWeb
        }
        if rawMode == localDevPreviewModePrefix {
            guard let rawPort = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.localPreviewPortParam, in: args) else {
                throw AgentToolValidationError("Parameter '\(AgentToolTokens.localPreviewPortParam)' (1..65535) is required when '\(AgentToolTokens.horizonModeParam)' is '\(localDevPreviewModePrefix)'.")
            }
            return try makeLocalPreviewMode(rawPort: rawPort)
        }
        throw AgentToolValidationError("Unsupported '\(AgentToolTokens.horizonModeParam)' value '\(rawMode)'. Expected '\(externalWebModeValue)' or '\(localDevPreviewModePrefix)'.")
    }

    private static func makeLocalPreviewMode(rawPort: Int) throws(AgentToolValidationError) -> BrowserNetworkHorizonMode {
        guard (1...Int(UInt16.max)).contains(rawPort) else {
            throw AgentToolValidationError("Parameter '\(AgentToolTokens.localPreviewPortParam)' must be between 1 and \(UInt16.max).")
        }
        return .localDevPreview(port: UInt16(rawPort))
    }
}

// MARK: - 1. browser_navigate (AC-2, AC-3, AC-4, AC-6, AC-7)

nonisolated public struct BrowserNavigateToolExecutor: AgentToolExecuting, Sendable {
    public let kind: AgentToolKind = .browserNavigate
    private let registry: BrowserSessionRegistry
    private let systemHarnessProvider: any SystemHarnessProviding

    public init(
        registry: BrowserSessionRegistry,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.registry = registry
        self.systemHarnessProvider = systemHarnessProvider
    }

    public var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .browserNavigate)
    }

    public func execute(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let rawURL = try AgentToolArgumentDecoder.requireString(AgentToolTokens.urlParam, in: args)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let requestedMode = try BrowserToolExecutionHelper.parseHorizonMode(from: args)
            guard let targetURL = URL(string: rawURL), targetURL.scheme != nil else {
                let facts = await registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
                return errorResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.appendHostFacts("Invalid URL string: '\(rawURL)'.", hostFacts: facts)
                )
            }
            return await performNavigation(callID: callID, targetURL: targetURL, requestedMode: requestedMode, context: context)
        } catch let validationError as AgentToolValidationError {
            let facts = await registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(validationError.message, hostFacts: facts)
            )
        } catch {
            let facts = await registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts))
        }
    }

    @MainActor
    private func performNavigation(
        callID: String,
        targetURL: URL,
        requestedMode: BrowserNetworkHorizonMode?,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        do {
            let session = try await registry.prepareSession(
                sessionID: context.sessionID,
                actorTag: context.actorTag,
                requestedHorizonMode: requestedMode
            )
            let snapshot = try await session.navigate(to: targetURL, horizonMode: requestedMode)
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)
            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return successResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.formatHandoffMessage(state: handoff, hostFacts: session.hostFacts)
                )
            }
            return successResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(snapshot.formattedUntrustedEnvelope(), hostFacts: session.hostFacts)
            )
        } catch BrowserSandboxError.humanHandoffRequired(let state) {
            let session = registry.session(for: context.sessionID)
            let facts = session?.hostFacts ?? BrowserHostFactsSnapshot(pendingHandoff: state)
            if let session {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: state, session: session)
            }
            return successResult(callID: callID, content: BrowserToolExecutionHelper.formatHandoffMessage(state: state, hostFacts: facts))
        } catch {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot(horizonMode: requestedMode ?? .externalWeb)
            if let session = registry.session(for: context.sessionID) {
                registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)
            }
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts))
        }
    }
}

// MARK: - 2. browser_snapshot (AC-4, AC-6, AC-7)

nonisolated public struct BrowserSnapshotToolExecutor: AgentToolExecuting, Sendable {
    public let kind: AgentToolKind = .browserSnapshot
    private let registry: BrowserSessionRegistry
    private let systemHarnessProvider: any SystemHarnessProviding

    public init(
        registry: BrowserSessionRegistry,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.registry = registry
        self.systemHarnessProvider = systemHarnessProvider
    }

    public var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .browserSnapshot)
    }

    public func execute(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        await performSnapshot(callID: callID, argumentsJSON: argumentsJSON, context: context)
    }

    @MainActor
    private func performSnapshot(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        do {
            _ = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let session = try await registry.prepareSession(sessionID: context.sessionID, actorTag: context.actorTag)
            let snapshot = try await session.captureDOMSnapshot()
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)
            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return successResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.formatHandoffMessage(state: handoff, hostFacts: session.hostFacts)
                )
            }
            return successResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(snapshot.formattedUntrustedEnvelope(), hostFacts: session.hostFacts)
            )
        } catch let validationError as AgentToolValidationError {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.appendHostFacts(validationError.message, hostFacts: facts))
        } catch {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts))
        }
    }
}

// MARK: - 3. browser_act (AC-4, AC-6, AC-7)

nonisolated public struct BrowserActToolExecutor: AgentToolExecuting, Sendable {
    public let kind: AgentToolKind = .browserAct
    private let registry: BrowserSessionRegistry
    private let systemHarnessProvider: any SystemHarnessProviding

    public init(
        registry: BrowserSessionRegistry,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.registry = registry
        self.systemHarnessProvider = systemHarnessProvider
    }

    public var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .browserAct)
    }

    public func execute(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        await performAction(callID: callID, argumentsJSON: argumentsJSON, context: context)
    }

    @MainActor
    private func performAction(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let rawAction = try AgentToolArgumentDecoder.requireString(AgentToolTokens.actionParam, in: args)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard let actionKind = BrowserActionKind(rawValue: rawAction) else {
                throw AgentToolValidationError("Unsupported browser action '\(rawAction)'. Expected click, fill, select, or scroll.")
            }
            let refIndex = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.refParam, in: args)
            let value = args[AgentToolTokens.valueParam] as? String
            let scrollDeltaY = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.scrollDeltaYParam, in: args)
                ?? SandboxTokens.browserDefaultScrollDeltaY

            if actionKind != .scroll && refIndex == nil {
                throw AgentToolValidationError("Parameter '\(AgentToolTokens.refParam)' is required for action '\(actionKind.rawValue)'.")
            }
            if (actionKind == .fill || actionKind == .select) && value == nil {
                throw AgentToolValidationError("Parameter '\(AgentToolTokens.valueParam)' is required for action '\(actionKind.rawValue)'.")
            }

            let session = try await registry.prepareSession(sessionID: context.sessionID, actorTag: context.actorTag)
            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return successResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.formatHandoffMessage(state: handoff, hostFacts: session.hostFacts)
                )
            }

            let request = BrowserActionRequest(kind: actionKind, refIndex: refIndex, value: value, scrollDeltaY: scrollDeltaY)
            let outcome = try await session.performAction(request)
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)

            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return successResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.formatHandoffMessage(state: handoff, hostFacts: session.hostFacts)
                )
            }

            let targetLocation = outcome.resultingURL ?? session.hostFacts.currentURL ?? BrowserEnvelopeSyntaxTokens.noneLiteral
            let summary = "Executed '\(outcome.action.rawValue)' at \(targetLocation). \(outcome.appliedSummary)"
            return successResult(callID: callID, content: BrowserToolExecutionHelper.appendHostFacts(summary, hostFacts: session.hostFacts))
        } catch let validationError as AgentToolValidationError {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.appendHostFacts(validationError.message, hostFacts: facts))
        } catch {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts))
        }
    }
}

// MARK: - 4. browser_screenshot (AC-6, AC-8)

nonisolated public struct BrowserScreenshotToolExecutor: AgentToolExecuting, Sendable {
    public let kind: AgentToolKind = .browserScreenshot
    private let registry: BrowserSessionRegistry
    private let systemHarnessProvider: any SystemHarnessProviding

    public init(
        registry: BrowserSessionRegistry,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.registry = registry
        self.systemHarnessProvider = systemHarnessProvider
    }

    public var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .browserScreenshot)
    }

    public func execute(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        await performScreenshot(callID: callID, argumentsJSON: argumentsJSON, context: context)
    }

    @MainActor
    private func performScreenshot(callID: String, argumentsJSON: String, context: AgentToolExecutionContext) async -> AgentToolResult {
        do {
            _ = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let session = try await registry.prepareSession(sessionID: context.sessionID, actorTag: context.actorTag)
            let artifact = try await session.captureScreenshotToArtifacts(sessionID: context.sessionID)
            if !(session is HardenedWebViewSessionController) {
                registry.notifyArtifactCaptured(sessionID: context.sessionID, item: artifact, actorTag: context.actorTag)
            }
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)
            let summary = "Captured PNG screenshot to quarantined artifacts: \(artifact.fileName) (\(artifact.byteCount) bytes, path: \(artifact.artifactFilePath ?? BrowserEnvelopeSyntaxTokens.noneLiteral))."
            return successResult(callID: callID, content: BrowserToolExecutionHelper.appendHostFacts(summary, hostFacts: session.hostFacts))
        } catch let validationError as AgentToolValidationError {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.appendHostFacts(validationError.message, hostFacts: facts))
        } catch {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(callID: callID, content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts))
        }
    }
}
