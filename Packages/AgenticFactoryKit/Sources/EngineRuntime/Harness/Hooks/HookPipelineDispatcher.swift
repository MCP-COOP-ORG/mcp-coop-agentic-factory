// ABOUTME: EngineRuntime/Harness/Hooks/HookPipelineDispatcher.swift
// ROLE: Диспетчер двойного контура хуков жизненного цикла агента с детерминированным порядком и политикой fail-closed.
// BOUNDARIES: Запрещены прямые POSIX-вызовы процессов вне раннеров, обращения к AppStrings и UI-зависимости.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
import EngineSandbox

/// Координатор выполнения цепочки активных хуков жизненного цикла агента:
/// сначала исполняет встроенный Swift-контур (`SessionStart` / `UserPromptSubmit`), затем последовательно запускает
/// включённые пользовательские хуки соответствующего события и немедленно прерывает цепочку (`fail-closed`) при
/// вердикте `.block`.
package struct HookPipelineDispatcher: AgentHookDispatching, Sendable {
    private let builtInSessionStartHook: BuiltInSessionStartHook
    private let externalScriptRunner: ExternalScriptHookRunner
    private let boundaryValidator: any WorkspaceBoundaryValidating

    package init(
        builtInSessionStartHook: BuiltInSessionStartHook = BuiltInSessionStartHook(),
        externalScriptRunner: ExternalScriptHookRunner = ExternalScriptHookRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer()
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

        switch payload.eventKind {
        case .sessionStart:
            let decision = try await builtInSessionStartHook.execute(payload: payload, authority: authority)
            decisions.append(decision)
            if !decision.isAllowed {
                return decisions
            }

        case .userPromptSubmit:
            _ = try boundaryValidator.validatePath(
                authority.rootDirectoryURL,
                intent: .read,
                authority: authority
            )
            decisions.append(
                .allow(
                    hookID: AgentHookTokens.builtInUserPromptSubmitID,
                    eventKind: .userPromptSubmit
                )
            )

        case .preToolUse, .postToolUse, .stop:
            break
        }

        let matchingHooks = customHooks.filter { $0.isEnabled && $0.eventKind == payload.eventKind }
        for descriptor in matchingHooks {
            let decision: AgentHookDecision
            switch descriptor.source {
            case let .builtInSwift(identifier):
                if identifier == AgentHookTokens.builtInSessionStartID {
                    decision = try await builtInSessionStartHook.execute(payload: payload, authority: authority)
                } else {
                    decision = .allow(hookID: descriptor.id, eventKind: payload.eventKind)
                }

            case .externalScript:
                let rawDecision = try await externalScriptRunner.execute(
                    descriptor: descriptor,
                    payload: payload,
                    authority: authority
                )
                let activityLogger = AgentActivityLogger()
                if let hookLog = activityLogger.makeExternalHookRecord(
                    actorTag: payload.actorTag,
                    descriptor: descriptor,
                    decision: rawDecision
                ) {
                    decision = AgentHookDecision(
                        hookID: rawDecision.hookID,
                        eventKind: rawDecision.eventKind,
                        verdict: rawDecision.verdict,
                        reason: rawDecision.reason,
                        contextSummary: rawDecision.contextSummary,
                        emittedLogs: rawDecision.emittedLogs + [hookLog],
                        isExternalScript: rawDecision.isExternalScript
                    )
                } else {
                    decision = rawDecision
                }
            }

            decisions.append(decision)
            if !decision.isAllowed {
                break
            }
        }

        return decisions
    }
}
