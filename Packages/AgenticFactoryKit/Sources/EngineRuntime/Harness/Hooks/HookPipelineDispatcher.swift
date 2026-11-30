// ABOUTME: EngineRuntime/Harness/Hooks/HookPipelineDispatcher.swift
// ROLE: Диспетчер двойного контура хуков жизненного цикла агента с детерминированным порядком и политикой fail-closed.
// BOUNDARIES: Nonisolated Sendable-диспетчер; запрещены прямые POSIX-вызовы процессов вне раннеров, AppStrings и UI-зависимости.
// CONTEXT: Реализует AgentHookDispatching, объединяя BuiltInSessionStartHook и ExternalScriptHookRunner для раннеров и оркестратора.

package import Domain
package import EngineSandbox

/// Координатор выполнения цепочки активных хуков жизненного цикла агента:
/// сначала исполняет встроенный Swift-контур (`SessionStart` / `UserPromptSubmit`), затем последовательно запускает
/// включённые пользовательские хуки соответствующего события и немедленно прерывает цепочку (`fail-closed`) при
/// вердикте `.block`.
package struct HookPipelineDispatcher: AgentHookDispatching, Sendable {
    private let builtInSessionStartHook: BuiltInSessionStartHook
    private let externalScriptRunner: ExternalScriptHookRunner
    private let boundaryValidator: PathCanonicalizer

    package init(
        builtInSessionStartHook: BuiltInSessionStartHook = BuiltInSessionStartHook(),
        externalScriptRunner: ExternalScriptHookRunner = ExternalScriptHookRunner(),
        boundaryValidator: PathCanonicalizer = PathCanonicalizer()
    ) {
        self.builtInSessionStartHook = builtInSessionStartHook
        self.externalScriptRunner = externalScriptRunner
        self.boundaryValidator = boundaryValidator
    }

    package func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor] = []
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        var decisions: [AgentHookDecision] = []

        if let builtInDecision = try await executeBuiltInDecision(payload: payload, authority: authority) {
            decisions.append(builtInDecision)
            if !builtInDecision.isAllowed {
                return decisions
            }
        }

        let matchingHooks = customHooks.filter { $0.isEnabled && $0.eventKind == payload.eventKind }
        for descriptor in matchingHooks {
            let decision = try await executeCustomHook(descriptor, payload: payload, authority: authority)
            decisions.append(decision)
            if !decision.isAllowed {
                break
            }
        }

        return decisions
    }

    private func executeBuiltInDecision(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> AgentHookDecision? {
        switch payload.eventKind {
        case .sessionStart:
            return try await builtInSessionStartHook.execute(payload: payload, authority: authority)

        case .userPromptSubmit:
            _ = try boundaryValidator.validatePath(
                authority.rootDirectoryURL,
                intent: .read,
                authority: authority
            )
            return .allow(
                hookID: AgentHookTokens.builtInUserPromptSubmitID,
                eventKind: .userPromptSubmit
            )

        case .preToolUse, .postToolUse, .stop:
            return nil
        }
    }

    private func executeCustomHook(
        _ descriptor: AgentHookDescriptor,
        payload: AgentHookPayload,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> AgentHookDecision {
        switch descriptor.source {
        case let .builtInSwift(identifier):
            if identifier == AgentHookTokens.builtInSessionStartID {
                return try await builtInSessionStartHook.execute(payload: payload, authority: authority)
            }
            return .allow(hookID: descriptor.id, eventKind: payload.eventKind)

        case .externalScript:
            let rawDecision = try await externalScriptRunner.execute(
                descriptor: descriptor,
                payload: payload,
                authority: authority
            )
            let activityLogger = AgentActivityLogger()
            guard let hookLog = activityLogger.makeExternalHookRecord(
                actorTag: payload.actorTag,
                descriptor: descriptor,
                decision: rawDecision
            ) else {
                return rawDecision
            }
            return AgentHookDecision(
                hookID: rawDecision.hookID,
                eventKind: rawDecision.eventKind,
                verdict: rawDecision.verdict,
                reason: rawDecision.reason,
                contextSummary: rawDecision.contextSummary,
                emittedLogs: rawDecision.emittedLogs + [hookLog],
                isExternalScript: rawDecision.isExternalScript
            )
        }
    }
}
