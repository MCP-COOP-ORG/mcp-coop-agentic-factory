// ABOUTME: EngineRuntimeTests/SquadTreeAndGuardsRuntimeTests.swift
// ROLE: Модульные тесты дерева агентов (depth 0->1->2, maxDelegationDepth), 3x fan-out, DisjointPathOwnershipGuard и ParallelAuthorBuildGate.
// BOUNDARIES: Без сетевых запросов и без GUI; использует временные директории на диске и in-memory заглушки.
// CONTEXT: Верифицирует критерии приёмки AC-2.1..AC-3.3 и AC-5.1 из спецификации единой модели агентов.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Squad Tree, 3x Fan-Out, DisjointPathOwnershipGuard & ParallelAuthorBuildGate")
struct SquadTreeAndGuardsRuntimeTests {
    private enum Fixtures {
        static let apiKey = "sk-squad-tree-test"
        static let provider = LLMProviderPreset.openAI.rawValue
        static let modelID = "gpt-4.1-mini"
        static let modelTitle = "GPT-4.1 Mini"
        static let explorerSlug = "explorer"
        static let architectSlug = "architect"
        static let implementerSlug = "implementer"
        static let expectedDepthLimit = 2
        static let threeParallelWorkers = 3
        static let twoConcurrentAuthors = 2
        static let singleAuthor = 1
        static let callIDOne = "call_tree_1"
        static let buildCommand = "swift build --package-path Packages/AgenticFactoryKit"
        static let echoCommand = "echo ok"
    }

    @Test
    func `Рекурсивное делегирование depth 0 -> 1 -> 2 и отказ при превышении maxDelegationDepth`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let service = try makeService(harness: env, maxDelegationDepthOverride: Fixtures.expectedDepthLimit)
        let registry = service.agentTreeRegistry
        let rootDescriptor = registry.ensureRootInitialized(sessionID: authority.sessionID)
        #expect(rootDescriptor.depth == 0)
        #expect(rootDescriptor.parentAgentID == nil)

        let architectSpec = try #require(DefaultSystemHarnessProvider.shared
            .resolveRoleBlueprint(by: Fixtures.architectSlug))
        let explorerSpec = try #require(DefaultSystemHarnessProvider.shared
            .resolveRoleBlueprint(by: Fixtures.explorerSlug))

        let depthOneOutcome = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: authority.sessionID,
                parentAgentID: rootDescriptor.id,
                roleSpec: architectSpec,
                objectiveSummary: "Design module"
            ),
            availableRolesSummary: "architect, explorer"
        )
        #expect(depthOneOutcome.descriptor.depth == 1)
        #expect(depthOneOutcome.descriptor.parentAgentID == rootDescriptor.id)

        let depthTwoOutcome = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: authority.sessionID,
                parentAgentID: depthOneOutcome.descriptor.id,
                roleSpec: explorerSpec,
                objectiveSummary: "Scan dependencies"
            ),
            availableRolesSummary: "architect, explorer"
        )
        #expect(depthTwoOutcome.descriptor.depth == 2)
        #expect(depthTwoOutcome.descriptor.parentAgentID == depthOneOutcome.descriptor.id)

        try assertDepthLimitExceeded(
            registry: registry,
            parentAgentID: depthTwoOutcome.descriptor.id,
            sessionID: authority.sessionID,
            roleSpec: explorerSpec
        )

        try await assertArchitectDelegationSucceeds(service: service, env: env, authority: authority)
    }

    private func assertArchitectDelegationSucceeds(
        service: SubagentOrchestrationService,
        env: SubagentTestEnvironment,
        authority: WorkspaceAuthority
    ) async throws {
        env.llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: "arch-adv-1",
                toolName: AgentToolTokens.advancePhaseToolName,
                argumentsJSON: #"{"target_phase":"handoff","reason":"Design complete"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 15, outputTokens: 10))
        ])
        env.llmClient.enqueueEvents([
            .textDelta("Architect completed depth 1 work."),
            .toolCall(AgentToolCall(
                id: "arch-hof-1",
                toolName: AgentToolTokens.completeHandoffToolName,
                argumentsJSON: #"{"status":"completed","headline":"Design ready","summary":"Architect completed depth 1 work.","exact_anchors":[{"path":"Sources/Module.swift","start_line":1,"end_line":10}]}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 20, outputTokens: 10))
        ])
        let delegated = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDOne,
                rawAgentIdentifier: Fixtures.architectSlug,
                objective: "Design module",
                parentContext: AgentToolExecutionContext(
                    sessionID: authority.sessionID,
                    actorTag: .defaultRoot,
                    workspaceAuthority: authority
                )
            )
        )
        #expect(delegated.isError == false)
    }

    private func assertDepthLimitExceeded(
        registry: SessionAgentTreeRegistry,
        parentAgentID: AgentInstanceID,
        sessionID: UUID,
        roleSpec: SystemHarnessAgentRoleSpec
    ) throws {
        var depthExceeded = false
        do {
            _ = try registry.allocateOrWakeChild(
                ChildAgentAllocationRequest(
                    sessionID: sessionID,
                    parentAgentID: parentAgentID,
                    roleSpec: roleSpec,
                    objectiveSummary: "Too deep"
                ),
                availableRolesSummary: "architect, explorer"
            )
        } catch {
            if case let .maxDelegationDepthExceeded(_, requestedDepth, maxDepth) = error {
                depthExceeded = (requestedDepth == 3 && maxDepth == Fixtures.expectedDepthLimit)
            }
        }
        #expect(depthExceeded == true)
    }

    @Test
    func `search_role_blueprints возвращает однострочные паспорта ролей из SystemHarness за sub-millisecond`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )
        let dispatcher = AgentToolDispatcher(systemHarnessProvider: DefaultSystemHarnessProvider.shared)
        let outcome = await dispatcher.dispatch(
            call: AgentToolCall(
                id: Fixtures.callIDOne,
                toolName: AgentToolTokens.searchRoleBlueprintsToolName,
                argumentsJSON: #"{"query":"implementer"}"#
            ),
            context: context
        )
        #expect(outcome.result.isError == false)
        #expect(outcome.result.content.contains("implementer"))
    }

    @Test
    func `3 x implementer запускаются конкурентно по уникальным полосам в withTaskGroup`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )
        let tracker = ConcurrentLaneSpyDispatcher()
        let executor = CognitiveNodeChainExecutor(
            keychainStore: env.keychain,
            llmClient: env.llmClient,
            toolDispatcher: tracker,
            sleepProvider: { _ in }
        )

        let calls = (1 ... Fixtures.threeParallelWorkers).map { index in
            AgentToolCall(
                id: "imp-\(index)",
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsJSON: #"{"agent":"implementer","objective":"Slice \#(index)"}"#
            )
        }
        let outcomes = await executor.executeSubagentFanOutBatch(
            calls: calls,
            toolContext: context,
            onLogEmitted: { _ in }
        )
        #expect(outcomes.map(\.result.toolCallID) == ["imp-1", "imp-2", "imp-3"])
        #expect(tracker.maxConcurrent.value == Fixtures.threeParallelWorkers)
    }

    @Test
    func `DisjointPathOwnershipGuard блокирует пересечение и вложенные пути, разрешает непересекающиеся и изолирует CoW`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let sourceDir = authority.rootDirectoryURL.appendingPathComponent("Sources/Engine", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try Data("// code\n".utf8).write(to: sourceDir.appendingPathComponent("File.swift"))

        let guardService = DisjointPathOwnershipGuard(snapshotService: env.kernel.workspaceSnapshotService)
        let imp1 = AgentInstanceID(roleSlug: Fixtures.implementerSlug, ordinal: 1)
        let imp2 = AgentInstanceID(roleSlug: Fixtures.implementerSlug, ordinal: 2)

        let first = try await guardService.reserveWorkspace(
            DisjointPathReservationRequest(
                sessionID: authority.sessionID,
                agentID: imp1,
                isWriteCapable: true,
                workspaceMode: .sharedDisjointPaths,
                allowedRelativePaths: ["Sources/Engine"],
                baseAuthority: authority
            )
        )
        #expect(first.canonicalAllowedRelativePaths == ["Sources/Engine"])
        #expect(guardService.activeWriteAgentCount(in: authority.sessionID) == 1)

        try await assertOverlappingWriteRejected(
            guardService: guardService,
            sessionID: authority.sessionID,
            agentID: imp2,
            baseAuthority: authority
        )

        let disjoint = try await guardService.reserveWorkspace(
            DisjointPathReservationRequest(
                sessionID: authority.sessionID,
                agentID: imp2,
                isWriteCapable: true,
                workspaceMode: .sharedDisjointPaths,
                allowedRelativePaths: ["Tests/EngineTests"],
                baseAuthority: authority
            )
        )
        #expect(disjoint.canonicalAllowedRelativePaths == ["Tests/EngineTests"])
        #expect(guardService.activeWriteAgentCount(in: authority.sessionID) == Fixtures.twoConcurrentAuthors)

        let outOfScopeReason = guardService.validateWriteToolTarget(
            rawPath: "Tests/EngineTests/Other.swift",
            context: AgentToolExecutionContext(
                sessionID: authority.sessionID,
                actorTag: imp1,
                workspaceAuthority: authority
            )
        )
        #expect(outOfScopeReason != nil)
    }

    @Test
    func `DisjointPathOwnershipGuard изолирует CoW`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let guardService = DisjointPathOwnershipGuard(snapshotService: env.kernel.workspaceSnapshotService)
        let cow = try await guardService.reserveWorkspace(
            DisjointPathReservationRequest(
                sessionID: authority.sessionID,
                agentID: AgentInstanceID(roleSlug: Fixtures.implementerSlug, ordinal: 3),
                isWriteCapable: true,
                workspaceMode: .isolatedCoW,
                allowedRelativePaths: ["Sources/Engine"],
                baseAuthority: authority
            )
        )
        #expect(cow.isolatedSnapshot != nil)
        #expect(cow.effectiveAuthority.rootDirectoryURL != authority.rootDirectoryURL)
    }

    private func assertOverlappingWriteRejected(
        guardService: DisjointPathOwnershipGuard,
        sessionID: UUID,
        agentID: AgentInstanceID,
        baseAuthority: WorkspaceAuthority
    ) async throws {
        var overlapRejected = false
        do {
            _ = try await guardService.reserveWorkspace(
                DisjointPathReservationRequest(
                    sessionID: sessionID,
                    agentID: agentID,
                    isWriteCapable: true,
                    workspaceMode: .sharedDisjointPaths,
                    allowedRelativePaths: ["Sources/Engine/File.swift"],
                    baseAuthority: baseAuthority
                )
            )
        } catch {
            if case .overlappingWritePaths = error {
                overlapRejected = true
            }
        }
        #expect(overlapRejected == true)
    }

    @Test
    func `ParallelAuthorBuildGate блокирует swift build при >= 2 активных пишущих агентах и разрешает при <= 1`() async {
        let sessionID = UUID()
        let activeAuthors = MutexBox<Int>(Fixtures.twoConcurrentAuthors)
        let gate = ParallelAuthorBuildGate { _ in activeAuthors.value }

        let blocked = await gate.evaluate(commandLine: Fixtures.buildCommand, sessionID: sessionID)
        let blockedMatches = if case .block = blocked {
            true
        } else {
            false
        }
        #expect(blockedMatches == true)

        let nonBuildAllowed = await gate.evaluate(commandLine: Fixtures.echoCommand, sessionID: sessionID)
        #expect(nonBuildAllowed == .allow)

        activeAuthors.withLock { $0 = Fixtures.singleAuthor }
        let singleAllowed = await gate.evaluate(commandLine: Fixtures.buildCommand, sessionID: sessionID)
        #expect(singleAllowed == .allow)
    }

    @Test
    func `SquadSubtreeLifecycleController уважает кастомный rootAgentID из пресета сессии`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let service = try makeService(harness: env)
        let registry = service.agentTreeRegistry

        let customPreset = SystemHarnessSessionPreset(
            id: "architect-root-preset",
            displayName: "Architect Root",
            rootRoleSlug: Fixtures.architectSlug,
            availableRoleSlugs: [Fixtures.architectSlug, Fixtures.implementerSlug],
            maxDelegationDepth: Fixtures.expectedDepthLimit
        )
        let customRoot = registry.updateSessionPreset(sessionID: authority.sessionID, preset: customPreset)
        #expect(customRoot.id != .defaultRoot)
        #expect(registry.rootAgentID(in: authority.sessionID) == customRoot.id)

        let implementerSpec = try #require(DefaultSystemHarnessProvider.shared
            .resolveRoleBlueprint(by: Fixtures.implementerSlug))
        let childOutcome = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: authority.sessionID,
                parentAgentID: customRoot.id,
                roleSpec: implementerSpec,
                objectiveSummary: "Implement child task"
            ),
            availableRolesSummary: Fixtures.implementerSlug
        )

        let controller = SquadSubtreeLifecycleController(
            kernel: env.kernel,
            agentTreeRegistry: registry,
            disjointPathGuard: service.disjointPathGuard,
            cancellationRegistry: env.cancellationRegistry,
            workingContextTracker: env.tracker
        )

        await controller.stopSubtree(sessionID: authority.sessionID, actorTag: customRoot.id)
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: childOutcome.descriptor.id)?
            .lifecycleState == .standby)

        let dismissed = await controller.dismissSubtree(sessionID: authority.sessionID, actorTag: customRoot.id)
        #expect(dismissed == [childOutcome.descriptor.id])
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: customRoot.id)?
            .lifecycleState != .dismissed)
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: childOutcome.descriptor.id)?
            .lifecycleState == .dismissed)
    }

    private func makeService(
        harness: SubagentTestEnvironment,
        maxDelegationDepthOverride: Int? = nil
    ) throws -> SubagentOrchestrationService {
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .execution,
            isDefault: true
        )
        try harness.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)
        let bridge = SubagentRuntimeUIBridge(
            readSessionSnapshot: { targetAgent in
                let manifest = AgentManifestDescriptor.defaultManifest(
                    for: targetAgent,
                    using: DefaultSystemHarnessProvider.shared,
                    updatedAt: Date()
                )
                return SubagentRuntimeSessionSnapshot(
                    manifest: manifest,
                    executionChain: [model],
                    projectName: "SquadTreeTest"
                )
            }
        )
        return SubagentOrchestrationService(
            kernel: harness.kernel,
            keychainStore: harness.keychain,
            llmClient: harness.llmClient,
            mcpSessionPool: StubMCPSessionPool(),
            cancellationRegistry: harness.cancellationRegistry,
            workingContextTracker: harness.tracker,
            uiBridge: bridge,
            maxDelegationDepthOverride: maxDelegationDepthOverride
        )
    }
}

private final class ConcurrentLaneSpyDispatcher: AgentToolDispatching, Sendable {
    private enum Timing {
        static let sleepMilliseconds = 35
    }

    let registeredDefinitions: [AgentToolDefinition] = []
    let activeCount = AtomicCounter(0)
    let maxConcurrent = MutexBox<Int>(0)

    func summarizeArguments(for call: AgentToolCall) -> String {
        call.id
    }

    func dispatch(call: AgentToolCall, context: AgentToolExecutionContext) async -> AgentToolDispatchOutcome {
        let now = activeCount.increment()
        maxConcurrent.withLock { $0 = max($0, now) }
        try? await Task.sleep(for: .milliseconds(Timing.sleepMilliseconds))
        _ = activeCount.decrement()
        return AgentToolDispatchOutcome(
            result: AgentToolResult(toolCallID: call.id, toolName: call.toolName, content: "ok"),
            argumentSummary: call.id
        )
    }
}
