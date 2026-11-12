//
//  WorkspaceRuntimeCoordinator+DecisionsEngine.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Компактное расширение WorkspaceRuntimeCoordinator для сборки и маршрутизации негенеративного модуля [DEC] (Decisions API) между Loop, Graph, саб-агентами и классификатором разрешений (SDD con-runtime-decisions-api AC-1..AC-7 / SRP / 100% DRY)
//

import Foundation

extension WorkspaceRuntimeCoordinator {
    /// Разрешает активную цепочку негенеративных моделей `.decision` (`[DEC]`) для указанного агента (`AC-2`, `AC-6`, `AC-7`):
    /// - для `.mainAgent` возвращает строго активную цепочку `.decision` (`[]`, если модели с тегом `[DEC]` не настроены — без подстановки `Default` чат-модели);
    /// - для резидентных саб-агентов (`.subAgent`) наследует активную цепочку `.decision` от `.mainAgent`, если у саб-агента не задана собственная цепочка `.decision` (для работы `Foreman` и `StatelessCommandSafetyClassifier`).
    func resolvedActiveDecisionChain(for actorTag: AgentActorTag) -> [LLMModelDescriptor] {
        let directChain = modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .decision)
        if !directChain.isEmpty || actorTag == .mainAgent {
            return directChain
        }
        return modelCatalogConfiguration.resolvedActiveChain(for: .mainAgent, module: .decision)
    }

    /// Конструирует раннер `Loop Engineering` с подключённым `decisionsClient` и общими координаторами кэша/лимитов сессии (`100% DRY`).
    func makeLoopRunnerForActiveTurn(rateLimitMode: AgentAPIRateLimitMode) -> AgentReActLoopRunner {
        AgentReActLoopRunner(
            keychainStore: keychainStore,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            toolDispatcher: toolDispatcher,
            systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: kernel.promptCacheCoordinator,
            readCacheStore: kernel.readCacheStore,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: rateLimitMode
        )
    }

    /// Конструирует раннер `Graph Engineering` с подключённым `decisionsClient` и общими координаторами кэша/лимитов сессии (`100% DRY`).
    func makeGraphRunnerForActiveTurn(rateLimitMode: AgentAPIRateLimitMode) -> AgentCognitiveGraphRunner {
        AgentCognitiveGraphRunner(
            keychainStore: keychainStore,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            toolDispatcher: toolDispatcher,
            systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: kernel.promptCacheCoordinator,
            readCacheStore: kernel.readCacheStore,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: rateLimitMode
        )
    }
}
