//
//  HookPipelineDispatcher.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Hooks
//  Диспетчер двойного контура хуков жизненного цикла агента (SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop), объединяющий встроенные Swift-проверки и верифицированные по SHA-256 внешние скрипты в песочнице (AC-9, AC-10 / Clean Architecture / Sendable)
//

import Foundation

/// Координатор выполнения цепочки активных хуков (`AC-9`, `AC-10`).
/// Гарантирует детерминированный порядок исполнения:
/// 1. Сначала запускается встроенный системный Swift-контур (`BuiltInSessionStartHook` на `SessionStart` или проверка границы на `UserPromptSubmit`).
/// 2. Затем последовательно выполняются активные пользовательские/проектные хуки (`customHooks`), отфильтрованные по `eventKind`.
/// 3. Если любой хук возвращает вердикт `.block`, выполнение цепочки немедленно прерывается (`fail-closed`).
nonisolated public struct HookPipelineDispatcher: AgentHookDispatching, Sendable {
    private let builtInSessionStartHook: BuiltInSessionStartHook
    private let externalScriptRunner: ExternalScriptHookRunner
    private let boundaryValidator: any WorkspaceBoundaryValidating

    public init(
        builtInSessionStartHook: BuiltInSessionStartHook = BuiltInSessionStartHook(),
        externalScriptRunner: ExternalScriptHookRunner = ExternalScriptHookRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer()
    ) {
        self.builtInSessionStartHook = builtInSessionStartHook
        self.externalScriptRunner = externalScriptRunner
        self.boundaryValidator = boundaryValidator
    }

    public func dispatch(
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
                decision = try await externalScriptRunner.execute(
                    descriptor: descriptor,
                    payload: payload,
                    authority: authority
                )
            }

            decisions.append(decision)
            if !decision.isAllowed {
                break
            }
        }

        return decisions
    }
}
