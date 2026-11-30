// ABOUTME: EngineRuntime/Execution/Tools/BrowserToolExecutors+Actions.swift
// ROLE: Исполнители интерактивных действий и карантинных скриншотов браузера (browser_act, browser_screenshot).
// BOUNDARIES: Nonisolated-структуры; запрещён прямой импорт WebKit/AppKit и SwiftUI; мутации DOM и сохранение PNG делегируются контроллеру сессии.
// CONTEXT: Регистрируются в AgentToolDispatcher совместно с BrowserToolExecutors для безопасного управления изолированным браузером агента.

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
        await BrowserToolExecutionHelper.executeBrowserOperation(
            toolKind: kind,
            callID: callID,
            registry: registry,
            context: context
        ) { session in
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

            if let handoff = session.hostFacts.pendingHandoff, !session.isInteractiveTakeoverEnabled {
                throw BrowserSandboxError.humanHandoffRequired(handoff)
            }

            let request = BrowserActionRequest(
                kind: actionKind,
                refIndex: refIndex,
                value: value,
                scrollDeltaY: scrollDeltaY
            )
            let outcome = try await session.performAction(request)
            let targetLocation = outcome.resultingURL
                ?? session.hostFacts.currentURL
                ?? BrowserEnvelopeSyntaxTokens.noneLiteral
            return "\(BrowserToolTokens.actionExecutedPrefix)\(outcome.action.rawValue)"
                + "\(BrowserToolTokens.actionExecutedAtInfix)\(targetLocation)"
                + "\(BrowserToolTokens.periodSpace)\(outcome.appliedSummary)"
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
        await BrowserToolExecutionHelper.executeBrowserOperation(
            toolKind: kind,
            callID: callID,
            registry: registry,
            context: context,
            checksPendingHandoff: false
        ) { session in
            _ = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            let artifact = try await session.captureScreenshotToArtifacts(sessionID: context.sessionID)
            if !(session is HardenedWebViewSessionController) {
                registry.notifyArtifactCaptured(
                    sessionID: context.sessionID,
                    item: artifact,
                    actorTag: context.actorTag
                )
            }
            let artifactPath = artifact.artifactFilePath ?? BrowserEnvelopeSyntaxTokens.noneLiteral
            return "\(BrowserToolTokens.screenshotCapturedPrefix)\(artifact.fileName)"
                + "\(BrowserToolTokens.screenshotBytesOpen)\(artifact.byteCount)"
                + "\(BrowserToolTokens.screenshotPathInfix)\(artifactPath)\(BrowserToolTokens.screenshotClose)"
        }
    }
}
