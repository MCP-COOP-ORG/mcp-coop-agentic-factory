// ABOUTME: Domain/Contracts/RuntimeSandboxAndHookContracts.swift
// ROLE: Контракты изолированного запуска процессов в песочнице и диспетчеризации хуков жизненного цикла агента.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация процессов POSIX и обращение к AppStrings.
// CONTEXT: Протоколы взаимодействия движка выполнения с исполнителями песочницы и диспетчерами хуков.

/// Контракт изолированного запуска дочерних процессов в песочнице.
package protocol SandboxExecuting: Sendable {
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult

    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult
}

package extension SandboxExecuting {
    func execute(
        command: SandboxCommandSpec,
        authority: WorkspaceAuthority,
        egressProxyEndpoint: SandboxEgressProxyEndpoint?
    ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
        try await execute(command: command, authority: authority)
    }
}

/// Контракт выполнения цепочки активных хуков жизненного цикла агента.
package protocol AgentHookDispatching: Sendable {
    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision]
}
