// ABOUTME: EngineRuntime/Kernel/Subagents/RuntimeTurnOrchestrator+SpeculativeRace.swift
// ROLE: Изолированный запуск хода кандидата спекулятивной гонки в отдельном APFS CoW-клоне через AgentReActLoopRunner.
// BOUNDARIES: nonisolated; запрещены @MainActor, SwiftUI, запись в живой воркспейс и обход Zero-Trust политик песочницы.
// CONTEXT: Выделенное расширение RuntimeTurnOrchestrator, вызываемое из AppComposition для каждого кандидата гонки.

package import Domain
package import Foundation
import CommonFoundation
import EngineSandbox
import SystemHarness

package extension RuntimeTurnOrchestrator {
    /// Запускает изолированный ход кандидата спекулятивной гонки строго в переданном APFS CoW-клоне.
    func executeSpeculativeCandidateTurn(
        input: RuntimeTurnOrchestrationInput,
        shadowRootURL: URL,
        baseAuthority: WorkspaceAuthority,
        activeShadowRootsProvider: @escaping @Sendable (UUID) async -> [String]
    ) async throws -> SpeculativeRaceCandidateExecutionResult {
        let shadowAuthority = baseAuthority.replacingRootDirectory(shadowRootURL, preserveCheckoutContext: false)
        let thinkingChain = input.modelCatalog.resolvedActiveChain(for: input.actorTag, module: .thinking)
        guard !thinkingChain.isEmpty else {
            throw SpeculativeRaceError.emptyCandidateResults
        }
        let decisionChain = Self.resolveDecisionChain(for: input.actorTag, in: input.modelCatalog)
        let executionChain = Self.resolveExecutionChain(
            for: input.actorTag,
            engineeringMode: input.engineeringMode,
            thinkingChain: thinkingChain,
            in: input.modelCatalog
        )
        let manifest = Self.resolveManifest(for: input.actorTag, in: input.agentCatalog, using: systemHarnessProvider)
        let disabledIDs = Self.resolveDisabledHarnessIDs(
            for: input.actorTag,
            explicitOverrides: input.disabledHarnessIDsByAgentCode,
            in: input.agentCatalog
        )
        let compiled = compileSpeculativePrompt(input: input, manifest: manifest, disabledIDs: disabledIDs)
        let dispatcher = makeSpeculativeCandidateDispatcher(
            permissionGate: makePermissionGate(for: input, decisionChain: decisionChain),
            activeShadowRootsProvider: activeShadowRootsProvider
        )
        let toolContext = makeSpeculativeToolContext(
            input: input,
            shadowAuthority: shadowAuthority,
            allowedSkillDirs: compiled.allowedSkillDirs
        )
        let chains = AgentReActLoopRunner.LoopModelChains(
            thinkingChain: thinkingChain,
            executionChain: executionChain,
            decisionChain: decisionChain,
            systemPrompt: compiled.thinkingPrompt,
            decisionSystemPrompt: compiled.decisionPrompt
        )
        return try await runSpeculativeCandidateLoop(
            input: input,
            chains: chains,
            compiled: compiled,
            dispatcher: dispatcher,
            toolContext: toolContext
        )
    }

    private func runSpeculativeCandidateLoop(
        input: RuntimeTurnOrchestrationInput,
        chains: AgentReActLoopRunner.LoopModelChains,
        compiled: SpeculativeCompiledPrompts,
        dispatcher: AgentToolDispatcher,
        toolContext: AgentToolExecutionContext
    ) async throws -> SpeculativeRaceCandidateExecutionResult {
        let modelDisplayName = chains.thinkingChain.first?.title ?? ""
        let tokenTotalBox = MutexBox<Int>(0)
        let runner = AgentReActLoopRunner(
            keychainStore: keychainStore,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            toolDispatcher: dispatcher,
            systemHarnessProvider: systemHarnessProvider,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: input.rateLimitMode
        )
        let userBody = (input.parsedSlashInvocation?.outboundUserMessageBody ?? input.prompt)
            + Self.effectiveContextSupplement(for: input)
        try Task.checkCancellation()
        let loopOutcome = await runner.run(
            actorTag: input.actorTag,
            initialMessages: [LLMChatMessage(role: .user, content: userBody)],
            chains: chains,
            toolContext: toolContext,
            mcpToolsByModule: [.thinking: compiled.thinkingTools, .execution: compiled.executionTools],
            slashCommandDirectiveXML: input.parsedSlashInvocation?.renderedDirectiveXML,
            blocksMutatingTools: input.parsedSlashInvocation?.blocksMutatingToolsInTurn ?? false,
            callbacks: makeCandidateLoopCallbacks(tokenTotalBox: tokenTotalBox)
        )
        return buildCandidateExecutionResult(
            loopOutcome: loopOutcome,
            modelDisplayName: modelDisplayName,
            totalTokens: tokenTotalBox.read { $0 }
        )
    }

    private func makeSpeculativeCandidateDispatcher(
        permissionGate: CommandPermissionExecutionGate,
        activeShadowRootsProvider: @escaping @Sendable (UUID) async -> [String]
    ) -> AgentToolDispatcher {
        let buildGate = ParallelAuthorBuildGate(
            activeWriteAgentCountProvider: { [disjointPathGuard] sessionID in
                disjointPathGuard.activeWriteAgentCount(in: sessionID)
            },
            activeWriteWorkspaceRootsProvider: activeShadowRootsProvider
        )
        return AgentToolDispatcher(
            hookDispatcher: hookDispatcher,
            mcpToolExecutor: MCPToolCallExecutor(
                sessionPool: mcpSessionPool,
                disclosureCompiler: mcpDisclosureCompiler,
                dlpScrubber: zeroTrustDependencies.dlpScrubber ?? OutputDLPScrubber()
            ),
            subagentOrchestrator: nil,
            systemHarnessProvider: systemHarnessProvider,
            permissionGate: permissionGate,
            egressProxyEndpointProvider: egressProxyEndpointProvider,
            tierRouter: tierRouter,
            routingContextProvider: routingContextProvider,
            shadowDryRunService: nil,
            browserSessionRegistry: browserSessionRegistry,
            zeroTrustDependencies: zeroTrustDependencies,
            squadOptions: SquadToolDispatcherOptions(parallelAuthorBuildGate: buildGate),
            readCacheStore: nil
        )
    }

    private struct SpeculativeCompiledPrompts {
        let thinkingPrompt: String?
        let decisionPrompt: String?
        let allowedSkillDirs: [String]
        let thinkingTools: [AgentToolDefinition]
        let executionTools: [AgentToolDefinition]
    }

    private func compileSpeculativePrompt(
        input: RuntimeTurnOrchestrationInput,
        manifest: AgentManifestDescriptor,
        disabledIDs: Set<String>
    ) -> SpeculativeCompiledPrompts {
        let effectiveGraph = input.contextGraphMode.isEnabled ? input.contextGraph : .empty
        let boundMCPNames = input.harnessCatalog.effectiveMCPServers
            .filter { !disabledIDs.contains($0.id) }
            .map(\.id)
        let thinkingMCP = mcpDisclosureCompiler.compileTools(
            from: input.mcpSnapshots,
            boundServerNames: boundMCPNames,
            moduleKind: .thinking,
            isExecutionModuleActive: false
        )
        let executionMCP = mcpDisclosureCompiler.compileTools(
            from: input.mcpSnapshots,
            boundServerNames: boundMCPNames,
            moduleKind: .execution,
            isExecutionModuleActive: false
        )
        let builder = HarnessSystemPromptBuilder(systemHarnessProvider: systemHarnessProvider)
        let thinkingOutput = builder.build(
            manifest: manifest,
            harnessCatalog: input.harnessCatalog,
            disabledHarnessIDs: disabledIDs,
            includeToolGuidelines: true,
            contextGraph: effectiveGraph,
            contextGraphMode: input.contextGraphMode,
            moduleKind: .thinking,
            engineeringMode: input.engineeringMode,
            mcpLazyToolsXMLSection: thinkingMCP.availableToolsXML
        )
        let decisionPrompt = input.modelCatalog.resolvedActiveChain(for: input.actorTag, module: .decision).isEmpty
            ? nil
            : builder.build(
                manifest: manifest,
                harnessCatalog: input.harnessCatalog,
                disabledHarnessIDs: disabledIDs,
                includeToolGuidelines: false,
                contextGraph: effectiveGraph,
                contextGraphMode: input.contextGraphMode,
                moduleKind: .decision,
                engineeringMode: input.engineeringMode,
                mcpLazyToolsXMLSection: nil
            ).systemPrompt.trimmedNonEmpty
        return SpeculativeCompiledPrompts(
            thinkingPrompt: thinkingOutput.systemPrompt.trimmedNonEmpty,
            decisionPrompt: decisionPrompt,
            allowedSkillDirs: thinkingOutput.allowedReadOnlySkillDirectoryPaths,
            thinkingTools: thinkingMCP.tools,
            executionTools: executionMCP.tools
        )
    }

    private func makeSpeculativeToolContext(
        input: RuntimeTurnOrchestrationInput,
        shadowAuthority: WorkspaceAuthority,
        allowedSkillDirs: [String]
    ) -> AgentToolExecutionContext {
        let effectiveGraph = input.contextGraphMode.isEnabled ? input.contextGraph : .empty
        return AgentToolExecutionContext(
            sessionID: input.sessionID,
            actorTag: input.actorTag,
            workspaceAuthority: shadowAuthority,
            allowedReadOnlySkillDirectoryPaths: allowedSkillDirs,
            activeHookTileIDs: input.activeHookTileIDs,
            customHooks: input.customHooks,
            contextGraphSnapshot: effectiveGraph,
            contextGraphMode: input.contextGraphMode,
            localPermissionMode: input.localPermissionMode,
            blocksMutatingTools: input.parsedSlashInvocation?.blocksMutatingToolsInTurn ?? false,
            userGoalSummary: input.parsedSlashInvocation?.visibleUserPrompt ?? input.prompt,
            steeringScope: input.steeringScope
        )
    }

    private func makeCandidateLoopCallbacks(
        tokenTotalBox: MutexBox<Int>
    ) -> AgentReActLoopRunner.LoopCallbacks {
        AgentReActLoopRunner.LoopCallbacks(
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in },
            onStepTelemetryEmitted: { report in
                tokenTotalBox.withLock { total in
                    total += report.usage.totalTokens
                }
            }
        )
    }

    private func buildCandidateExecutionResult(
        loopOutcome: AgentReActLoopOutcome,
        modelDisplayName: String,
        totalTokens: Int
    ) -> SpeculativeRaceCandidateExecutionResult {
        switch loopOutcome {
        case let .succeeded(response, _, _, _):
            SpeculativeRaceCandidateExecutionResult(
                modelDisplayName: modelDisplayName,
                executedTier: .seatbeltProcess,
                totalTokens: totalTokens,
                summaryText: response
            )
        case let .failed(errorMessage):
            SpeculativeRaceCandidateExecutionResult(
                modelDisplayName: modelDisplayName,
                executedTier: .seatbeltProcess,
                totalTokens: totalTokens,
                summaryText: errorMessage
            )
        }
    }
}
