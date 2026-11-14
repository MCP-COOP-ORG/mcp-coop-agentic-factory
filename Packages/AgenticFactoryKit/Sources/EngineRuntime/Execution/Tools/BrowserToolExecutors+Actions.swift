// ABOUTME: EngineRuntime/Execution/Tools/BrowserToolExecutors+Actions.swift
// ROLE: Исполнители интерактивных действий и карантинных скриншотов браузера (browser_act, browser_screenshot).
// BOUNDARIES: Без прямого импорта WebKit/AppKit; мутации DOM и сохранение PNG делегируются контроллеру сессии.
// CONTEXT: .context/entities/modules/mod-core-runtime.md, spec/phase-2-headless-engine-sdd.md (§4 Slice 2.6a).

package import Domain
package import EngineSandbox
import Foundation
import SystemHarness

/// Исполнитель интерактивных действий над элементами по индексу `[ref=N]` (`browser_act`).
package struct BrowserActToolExecutor: AgentToolExecuting, Sendable {
    package let kind: AgentToolKind = .browserAct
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
        systemHarnessProvider.toolDefinition(for: .browserAct)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await performAction(callID: callID, argumentsJSON: argumentsJSON, context: context)
    }

    @MainActor
    private func performAction(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let rawAction = try AgentToolArgumentDecoder.requireString(AgentToolTokens.actionParam, in: args)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard let actionKind = BrowserActionKind(rawValue: rawAction) else {
                throw AgentToolValidationError(
                    "\(BrowserToolTokens.unsupportedActionPrefix)\(rawAction)\(BrowserToolTokens.unsupportedActionSuffix)"
                )
            }
            let refIndex = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.refParam, in: args)
            let value = args[AgentToolTokens.valueParam] as? String
            let scrollDeltaY = AgentToolArgumentDecoder.optionalInt(AgentToolTokens.scrollDeltaYParam, in: args)
                ?? SandboxTokens.browserDefaultScrollDeltaY

            if actionKind != .scroll && refIndex == nil {
                throw AgentToolValidationError(
                    "\(BrowserToolTokens.missingLocalPortPrefix)\(AgentToolTokens.refParam)"
                        + "\(BrowserToolTokens.requiredParamForActionInfix)\(actionKind.rawValue)\(BrowserToolTokens.invalidURLSuffix)"
                )
            }
            if (actionKind == .fill || actionKind == .select) && value == nil {
                throw AgentToolValidationError(
                    "\(BrowserToolTokens.missingLocalPortPrefix)\(AgentToolTokens.valueParam)"
                        + "\(BrowserToolTokens.requiredParamForActionInfix)\(actionKind.rawValue)\(BrowserToolTokens.invalidURLSuffix)"
                )
            }

            let session = try await registry.prepareSession(sessionID: context.sessionID, actorTag: context.actorTag)
            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return successResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.formatHandoffMessage(
                        state: handoff,
                        hostFacts: session.hostFacts
                    )
                )
            }

            let request = BrowserActionRequest(
                kind: actionKind,
                refIndex: refIndex,
                value: value,
                scrollDeltaY: scrollDeltaY
            )
            let outcome = try await session.performAction(request)
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)

            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                registry.notifyHandoffTriggered(sessionID: context.sessionID, state: handoff, session: session)
                return successResult(
                    callID: callID,
                    content: BrowserToolExecutionHelper.formatHandoffMessage(
                        state: handoff,
                        hostFacts: session.hostFacts
                    )
                )
            }

            let targetLocation = outcome.resultingURL
                ?? session.hostFacts.currentURL
                ?? BrowserEnvelopeSyntaxTokens.noneLiteral
            let summary = "\(BrowserToolTokens.actionExecutedPrefix)\(outcome.action.rawValue)"
                + "\(BrowserToolTokens.actionExecutedAtInfix)\(targetLocation)"
                + "\(BrowserToolTokens.periodSpace)\(outcome.appliedSummary)"
            return successResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(summary, hostFacts: session.hostFacts)
            )
        } catch let validationError as AgentToolValidationError {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(validationError.message, hostFacts: facts)
            )
        } catch {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(
                callID: callID,
                content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts)
            )
        }
    }
}

/// Исполнитель сохранения PNG-скриншота страницы в карантин артефактов (`browser_screenshot`).
package struct BrowserScreenshotToolExecutor: AgentToolExecuting, Sendable {
    package let kind: AgentToolKind = .browserScreenshot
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
        systemHarnessProvider.toolDefinition(for: .browserScreenshot)
    }

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await performScreenshot(callID: callID, argumentsJSON: argumentsJSON, context: context)
    }

    @MainActor
    private func performScreenshot(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        do {
            _ = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let session = try await registry.prepareSession(sessionID: context.sessionID, actorTag: context.actorTag)
            let artifact = try await session.captureScreenshotToArtifacts(sessionID: context.sessionID)
            if !(session is HardenedWebViewSessionController) {
                registry.notifyArtifactCaptured(
                    sessionID: context.sessionID,
                    item: artifact,
                    actorTag: context.actorTag
                )
            }
            registry.notifyHostFactsChanged(sessionID: context.sessionID, session: session)
            let artifactPath = artifact.artifactFilePath ?? BrowserEnvelopeSyntaxTokens.noneLiteral
            let summary = "\(BrowserToolTokens.screenshotCapturedPrefix)\(artifact.fileName)"
                + "\(BrowserToolTokens.screenshotBytesOpen)\(artifact.byteCount)"
                + "\(BrowserToolTokens.screenshotPathInfix)\(artifactPath)\(BrowserToolTokens.screenshotClose)"
            return successResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(summary, hostFacts: session.hostFacts)
            )
        } catch let validationError as AgentToolValidationError {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(
                callID: callID,
                content: BrowserToolExecutionHelper.appendHostFacts(validationError.message, hostFacts: facts)
            )
        } catch {
            let facts = registry.hostFacts(for: context.sessionID) ?? BrowserHostFactsSnapshot()
            return errorResult(
                callID: callID,
                content: BrowserToolExecutionHelper.formatErrorMessage(error, hostFacts: facts)
            )
        }
    }
}
