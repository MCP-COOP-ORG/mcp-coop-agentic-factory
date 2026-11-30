// ABOUTME: EngineRuntime/Execution/Tools/BrowserToolExecutors.swift
// ROLE: Общие хелперы форматирования <browser_host_facts> и исполнители browser_navigate и browser_snapshot.
// BOUNDARIES: Nonisolated-структуры; запрещён прямой импорт WebKit/AppKit и SwiftUI; работа идёт через BrowserSessionRegistry и HardenedWebViewSessionControlling.
// CONTEXT: Регистрируются в AgentToolDispatcher для безопасной навигации и чтения снимков DOM во встроенной браузерной сессии.

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

enum BrowserToolTokens: Sendable {
    static let blockSeparator = "\n\n"
    static let externalWebModeValue = BrowserEnvelopeSyntaxTokens.externalWebLabel
    static let localDevPreviewModePrefix = BrowserEnvelopeSyntaxTokens.localDevPreviewModeValue
    static let minPort = 1
    static let maxPort = Int(UInt16.max)

    static let invalidURLPrefix = "Invalid URL string: '"
    static let invalidURLSuffix = "'."
    static let handoffNoticePrefix = " Sensitive page requires user Interactive Takeover ("
    static let handoffOriginInfix = ") at origin '"
    static let handoffURLOpen = "' ("
    static let handoffSignalInfix = "). Detected signal: "
    static let handoffInstructionSuffix = ". STOP invoking browser tools immediately and report this handoff to [MA] Orchestrator so the user can complete verification and press Resume Agent."

    static let blockedSchemePrefix = "Navigation blocked: scheme '"
    static let blockedSchemeSuffix = "' is forbidden in hardened browser sandbox (only https, http, about:blank are allowed)."
    static let blockedHorizonPrefix = "Navigation blocked by Split-Horizon policy ("
    static let blockedHorizonOriginInfix = "): origin '"
    static let blockedHorizonSuffix = "' is outside the permitted network horizon."
    static let downloadLimitPrefix = "Download aborted and deleted: size ("
    static let downloadLimitBytesInfix = " bytes) exceeds the "
    static let downloadLimitSuffix = "-byte quarantine limit."
    static let invalidRefPrefix = "Invalid or stale interactive element [ref="
    static let invalidRefSuffix = "]. Call 'browser_snapshot' first to refresh current [ref=N] indices."
    static let navigationFailedPrefix = "Browser operation failed: "

    static let missingLocalPortPrefix = "Parameter '"
    static let missingLocalPortInfix = "' (1..65535) is required when '"
    static let missingLocalPortModeInfix = "' is '"
    static let invalidPortRangeInfix = "' must be between 1 and "
    static let unsupportedHorizonPrefix = "Unsupported '"
    static let unsupportedHorizonValueInfix = "' value '"
    static let unsupportedHorizonExpectedInfix = "'. Expected '"
    static let unsupportedHorizonOrInfix = "' or '"

    static let unsupportedActionPrefix = "Unsupported browser action '"
    static let unsupportedActionSuffix = "'. Expected click, fill, select, or scroll."
    static let requiredParamForActionInfix = "' is required for action '"
    static let actionExecutedPrefix = "Executed '"
    static let actionExecutedAtInfix = "' at "
    static let periodSpace = ". "

    static let screenshotCapturedPrefix = "Captured PNG screenshot to quarantined artifacts: "
    static let screenshotBytesOpen = " ("
    static let screenshotPathInfix = " bytes, path: "
    static let screenshotClose = ")."
}

enum BrowserToolExecutionHelper {
    static func appendHostFacts(_ body: String, hostFacts: BrowserHostFactsSnapshot) -> String {
        "\(body)\(BrowserToolTokens.blockSeparator)\(hostFacts.formattedHostFactsBlock())"
    }

    static func formatHandoffMessage(
        state: BrowserHumanHandoffState,
        hostFacts: BrowserHostFactsSnapshot
    ) -> String {
        let resolvedURL = hostFacts.currentURL ?? state.origin
        let header = "\(AgentToolTokens.browserHumanHandoffRequiredPrefix)"
            + "\(BrowserToolTokens.handoffNoticePrefix)\(state.reason.rawValue)"
            + "\(BrowserToolTokens.handoffOriginInfix)\(state.origin)"
            + "\(BrowserToolTokens.handoffURLOpen)\(resolvedURL)"
            + "\(BrowserToolTokens.handoffSignalInfix)\(state.detectedSignal)"
            + "\(BrowserToolTokens.handoffInstructionSuffix)"
        return appendHostFacts(header, hostFacts: hostFacts)
    }

    static func formatErrorMessage(_ error: any Error, hostFacts: BrowserHostFactsSnapshot) -> String {
        let detail: String
        if let sandboxError = error as? BrowserSandboxError {
            switch sandboxError {
            case let .blockedScheme(scheme):
                detail = "\(BrowserToolTokens.blockedSchemePrefix)\(scheme)\(BrowserToolTokens.blockedSchemeSuffix)"
            case let .blockedHorizonOrigin(origin):
                detail = "\(BrowserToolTokens.blockedHorizonPrefix)\(hostFacts.horizonMode.canonicalIdentifier)"
                    + "\(BrowserToolTokens.blockedHorizonOriginInfix)\(origin)\(BrowserToolTokens.blockedHorizonSuffix)"
            case let .downloadExceedsSizeLimit(bytes):
                detail = "\(BrowserToolTokens.downloadLimitPrefix)\(bytes)"
                    + "\(BrowserToolTokens.downloadLimitBytesInfix)\(SandboxTokens.maxBrowserDownloadBytes)"
                    + "\(BrowserToolTokens.downloadLimitSuffix)"
            case let .invalidElementReference(ref):
                detail = "\(BrowserToolTokens.invalidRefPrefix)\(ref)\(BrowserToolTokens.invalidRefSuffix)"
            case let .navigationFailed(reason):
                detail = "\(BrowserToolTokens.navigationFailedPrefix)\(reason)"
            case let .humanHandoffRequired(state):
                return formatHandoffMessage(state: state, hostFacts: hostFacts)
            }
        } else {
            detail = error.localizedDescription
        }
        return appendHostFacts(detail, hostFacts: hostFacts)
    }

    static func parseHorizonMode(from args: [String: Any]) throws(AgentToolValidationError)
        -> BrowserNetworkHorizonMode? {
        guard let rawMode = AgentToolArgumentDecoder.optionalString(AgentToolTokens.horizonModeParam, in: args)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() else {
            if let explicitPort = AgentToolArgumentDecoder
                .optionalInt(AgentToolTokens.localPreviewPortParam, in: args) {
                return try makeLocalPreviewMode(rawPort: explicitPort)
            }
            return nil
        }
        if rawMode == BrowserToolTokens.externalWebModeValue {
            return .externalWeb
        }
        if rawMode == BrowserToolTokens.localDevPreviewModePrefix {
            guard let rawPort = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.localPreviewPortParam, in: args)
            else {
                throw AgentToolValidationError(
                    "\(BrowserToolTokens.missingLocalPortPrefix)\(AgentToolTokens.localPreviewPortParam)"
                        + "\(BrowserToolTokens.missingLocalPortInfix)\(AgentToolTokens.horizonModeParam)"
                        + "\(BrowserToolTokens.missingLocalPortModeInfix)\(BrowserToolTokens.localDevPreviewModePrefix)\(BrowserToolTokens.invalidURLSuffix)"
                )
            }
            return try makeLocalPreviewMode(rawPort: rawPort)
        }
        throw AgentToolValidationError(
            "\(BrowserToolTokens.unsupportedHorizonPrefix)\(AgentToolTokens.horizonModeParam)"
                + "\(BrowserToolTokens.unsupportedHorizonValueInfix)\(rawMode)"
                + "\(BrowserToolTokens.unsupportedHorizonExpectedInfix)\(BrowserToolTokens.externalWebModeValue)"
                + "\(BrowserToolTokens.unsupportedHorizonOrInfix)\(BrowserToolTokens.localDevPreviewModePrefix)\(BrowserToolTokens.invalidURLSuffix)"
        )
    }

    @MainActor
    static func executeBrowserOperation(
        toolKind: AgentToolKind,
        callID: String,
        registry: BrowserSessionRegistry,
        context: AgentToolExecutionContext,
        requestedHorizonMode: BrowserNetworkHorizonMode? = nil,
        checksPendingHandoff: Bool = true,
        operation: @MainActor (any HardenedWebViewSessionControlling) async throws -> String
    ) async -> AgentToolResult {
        do {
            let session = try await registry.prepareSession(
                sessionID: context.sessionID,
                actorTag: context.actorTag,
                requestedHorizonMode: requestedHorizonMode
            )
            let summary = try await operation(session)
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)
            if checksPendingHandoff, let handoff = session.hostFacts.pendingHandoff,
               !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return AgentToolResult(
                    toolCallID: callID,
                    toolName: toolKind.rawValue,
                    content: formatHandoffMessage(state: handoff, hostFacts: session.hostFacts),
                    isError: false
                )
            }
            return AgentToolResult(
                toolCallID: callID,
                toolName: toolKind.rawValue,
                content: appendHostFacts(summary, hostFacts: session.hostFacts),
                isError: false
            )
        } catch {
            return handleBrowserOperationError(
                error,
                errorContext: BrowserOperationErrorContext(
                    toolKind: toolKind,
                    callID: callID,
                    registry: registry,
                    context: context,
                    requestedHorizonMode: requestedHorizonMode
                )
            )
        }
    }

    private struct BrowserOperationErrorContext {
        let toolKind: AgentToolKind
        let callID: String
        let registry: BrowserSessionRegistry
        let context: AgentToolExecutionContext
        let requestedHorizonMode: BrowserNetworkHorizonMode?
    }

    @MainActor
    private static func handleBrowserOperationError(
        _ error: any Error,
        errorContext: BrowserOperationErrorContext
    ) -> AgentToolResult {
        if let validationError = error as? AgentToolValidationError {
            let facts = errorContext.registry.hostFacts(for: errorContext.context.sessionID)
                ?? BrowserHostFactsSnapshot(horizonMode: errorContext.requestedHorizonMode ?? .externalWeb)
            return AgentToolResult(
                toolCallID: errorContext.callID,
                toolName: errorContext.toolKind.rawValue,
                content: appendHostFacts(validationError.message, hostFacts: facts),
                isError: true
            )
        }
        if case let BrowserSandboxError.humanHandoffRequired(state) = error {
            let session = errorContext.registry.session(for: errorContext.context.sessionID)
            let facts = session?.hostFacts ?? BrowserHostFactsSnapshot(pendingHandoff: state)
            if let session {
                errorContext.registry.notifyHandoffTriggered(
                    sessionID: errorContext.context.sessionID,
                    state: state,
                    session: session
                )
            }
            return AgentToolResult(
                toolCallID: errorContext.callID,
                toolName: errorContext.toolKind.rawValue,
                content: formatHandoffMessage(state: state, hostFacts: facts),
                isError: false
            )
        }
        let facts = errorContext.registry.hostFacts(for: errorContext.context.sessionID)
            ?? BrowserHostFactsSnapshot(horizonMode: errorContext.requestedHorizonMode ?? .externalWeb)
        if let session = errorContext.registry.session(for: errorContext.context.sessionID) {
            errorContext.registry.notifyHostFactsChanged(sessionID: errorContext.context.sessionID, session: session)
        }
        return AgentToolResult(
            toolCallID: errorContext.callID,
            toolName: errorContext.toolKind.rawValue,
            content: formatErrorMessage(error, hostFacts: facts),
            isError: true
        )
    }

    private static func makeLocalPreviewMode(rawPort: Int) throws(AgentToolValidationError)
        -> BrowserNetworkHorizonMode {
        guard (BrowserToolTokens.minPort ... BrowserToolTokens.maxPort).contains(rawPort) else {
            throw AgentToolValidationError(
                "\(BrowserToolTokens.missingLocalPortPrefix)\(AgentToolTokens.localPreviewPortParam)"
                    + "\(BrowserToolTokens.invalidPortRangeInfix)\(BrowserToolTokens.maxPort)."
            )
        }
        return .localDevPreview(port: UInt16(rawPort))
    }
}

package extension BrowserSessionRegistry {
    /// Создаёт полный набор из 4 браузерных исполнителей для регистрации в `AgentToolDispatcher`.
    nonisolated func makeToolExecutors(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> [any AgentToolExecuting] {
        [
            BrowserNavigateToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider),
            BrowserSnapshotToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider),
            BrowserActToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider),
            BrowserScreenshotToolExecutor(registry: self, systemHarnessProvider: systemHarnessProvider)
        ]
    }
}

/// Исполнитель навигации изолированного браузера (`browser_navigate`).
package struct BrowserNavigateToolExecutor: AgentToolExecuting, Sendable {
    package let kind: AgentToolKind = .browserNavigate
    private let registry: BrowserSessionRegistry
    private let systemHarnessProvider: any SystemHarnessProviding

    package init(
        registry: BrowserSessionRegistry,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.registry = registry
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .browserNavigate)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let rawURL = try AgentToolArgumentDecoder.requireString(AgentToolTokens.urlParam, in: args)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let requestedMode = try BrowserToolExecutionHelper.parseHorizonMode(from: args)
            guard let targetURL = URL(string: rawURL), targetURL.scheme != nil else {
                let facts = await registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
                return errorResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.appendHostFacts(
                        "\(BrowserToolTokens.invalidURLPrefix)\(rawURL)\(BrowserToolTokens.invalidURLSuffix)",
                        hostFacts: facts
                    )
                )
            }
            return await performNavigation(
                callID: callID,
                targetURL: targetURL,
                requestedMode: requestedMode,
                context: context
            )
        } catch {
            let facts = await registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(error.message, hostFacts: facts)
            )
        }
    }

    @MainActor
    private func performNavigation(
        callID: String,
        targetURL: URL,
        requestedMode: BrowserNetworkHorizonMode?,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await BrowserToolExecutionHelper.executeBrowserOperation(
            toolKind: kind,
            callID: callID,
            registry: registry,
            context: context,
            requestedHorizonMode: requestedMode
        ) { session in
            let snapshot = try await session.navigate(to: targetURL, horizonMode: requestedMode)
            return snapshot.formattedUntrustedEnvelope()
        }
    }
}

/// Исполнитель снятия санитизированного снимка DOM (`browser_snapshot`).
struct BrowserSnapshotToolExecutor: AgentToolExecuting, Sendable {
    let kind: AgentToolKind = .browserSnapshot
    private let registry: BrowserSessionRegistry
    private let systemHarnessProvider: any SystemHarnessProviding

    init(
        registry: BrowserSessionRegistry,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        self.registry = registry
        self.systemHarnessProvider = systemHarnessProvider
    }

    var definition: AgentToolDefinition {
        systemHarnessProvider.toolDefinition(for: .browserSnapshot)
    }

    func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await performSnapshot(callID: callID, argumentsJSON: argumentsJSON, context: context)
    }

    @MainActor
    private func performSnapshot(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await BrowserToolExecutionHelper.executeBrowserOperation(
            toolKind: kind,
            callID: callID,
            registry: registry,
            context: context
        ) { session in
            _ = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let snapshot = try await session.captureDOMSnapshot()
            return snapshot.formattedUntrustedEnvelope()
        }
    }
}
