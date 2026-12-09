// ABOUTME: PresentationStateTests/SquadTreeAndHandoffsStoreTests.swift
// ROLE: Модульные тесты дерева нанятых агентов, маршрутизации хэндоффов/плана отряда, S1/S2-изоляции и ленивой загрузки конвертов.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit, Engine* и реальный дисковый ввод-вывод.
// CONTEXT: Верифицирует PipelineAgentTreeProjection, OrchestrationStore, ChatSessionStore, DiagnosticsStore и WorkbenchEventDispatcher.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("Squad Tree & Handoffs PresentationState")
@MainActor
struct SquadTreeAndHandoffsStoreTests {
    private enum TestTokens {
        static let projectID = UUID(uuidString: "11111111-1111-4111-8111-111111111111") ?? UUID()
        static let sessionOneID = UUID(uuidString: "22222222-2222-4222-8222-222222222211") ?? UUID()
        static let sessionTwoID = UUID(uuidString: "22222222-2222-4222-8222-222222222222") ?? UUID()
        static let coordinatorID = AgentInstanceID.defaultRoot
        static let architectID = AgentInstanceID(roleSlug: "architect", ordinal: 1)
        static let implementerID = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        static let dismissedID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        static let handoffOneID = HandoffID(sequenceNumber: 1)
        static let handoffTwoID = HandoffID(sequenceNumber: 2)
    }

    private enum StubPortError: Error {
        case dismissRejected
    }

    private func makeSampleHiredSquad() -> [AgentInstanceDescriptor] {
        [
            AgentInstanceDescriptor(
                id: TestTokens.coordinatorID,
                roleSlug: AgentInstanceID.defaultRootRoleSlug,
                displayName: "Coordinator",
                department: .coordination,
                parentAgentID: nil,
                depth: 0,
                lifecycleState: .working
            ),
            AgentInstanceDescriptor(
                id: TestTokens.architectID,
                roleSlug: "architect",
                displayName: "Architect #1",
                department: .engineering,
                parentAgentID: TestTokens.coordinatorID,
                depth: 1,
                lifecycleState: .standby
            ),
            AgentInstanceDescriptor(
                id: TestTokens.implementerID,
                roleSlug: "implementer",
                displayName: "Implementer #1",
                department: .engineering,
                parentAgentID: TestTokens.architectID,
                depth: 2,
                lifecycleState: .working
            ),
            AgentInstanceDescriptor(
                id: TestTokens.dismissedID,
                roleSlug: "explorer",
                displayName: "Explorer #1",
                department: .researchAndDiscovery,
                parentAgentID: TestTokens.coordinatorID,
                depth: 1,
                lifecycleState: .dismissed
            )
        ]
    }

    private func makeSampleRoster() -> SquadPlanRoster {
        SquadPlanRoster(
            title: "Phase 4 Squad",
            members: [
                SquadPlanMemberSpec(
                    id: TestTokens.implementerID,
                    roleSlug: "implementer",
                    displayName: "Implementer #1",
                    department: .engineering,
                    parentAgentID: TestTokens.coordinatorID,
                    objectiveSummary: "Implement Phase 4 stores"
                )
            ],
            isApprovedByUser: true
        )
    }

    @Test
    func `PipelineAgentTreeProjection строит рекурсивное дерево без ролей-призраков и определяет пустой отряд`() {
        let hiredAgents = makeSampleHiredSquad()
        let emptySquadTree = PipelineAgentTreeProjection.build(hiredAgents: [hiredAgents[0]])
        #expect(emptySquadTree.roots.count == 1)
        #expect(emptySquadTree.roots.first?.children.isEmpty == true)
        #expect(emptySquadTree.hasNonRootHiredAgents == false)

        let chip = HandoffChipProjection(
            id: TestTokens.handoffOneID,
            authorAgentID: TestTokens.architectID,
            authorRoleSlug: "architect",
            recipientAgentID: TestTokens.implementerID,
            status: .completed,
            headline: "Architecture blueprint ready"
        )

        let tree = PipelineAgentTreeProjection.build(hiredAgents: hiredAgents, handoffChips: [chip])
        #expect(tree.hasNonRootHiredAgents == true)
        #expect(tree.roots.count == 1)

        let rootNode = tree.roots[0]
        #expect(rootNode.id == TestTokens.coordinatorID)
        #expect(rootNode.children.map(\.id) == [TestTokens.architectID])

        let architectNode = rootNode.children[0]
        #expect(architectNode.outboundHandoffs.map(\.id) == [TestTokens.handoffOneID])
        #expect(architectNode.children.map(\.id) == [TestTokens.implementerID])

        let implementerNode = architectNode.children[0]
        #expect(implementerNode.inboundHandoffs.map(\.id) == [TestTokens.handoffOneID])
    }

    @MainActor
    private final class MutableFlag {
        var value = false
    }

    @Test
    func `dismissAgent удаляет агента через порт и откатывает при ошибке`() async {
        var dismissedIDs: [AgentInstanceID] = []
        let failFlag = MutableFlag()
        let port = OrchestrationActionPort(
            pipeline: PipelineActionPort(
                dismissAgent: { _, agentID in
                    if failFlag.value {
                        throw StubPortError.dismissRejected
                    }
                    dismissedIDs.append(agentID)
                }
            )
        )
        let architect = AgentInstanceDescriptor(
            id: TestTokens.architectID,
            roleSlug: "architect",
            displayName: "Architect #1",
            department: .engineering,
            parentAgentID: TestTokens.coordinatorID,
            depth: 1,
            lifecycleState: .standby
        )
        let store = OrchestrationStore(
            activeSessionID: TestTokens.sessionOneID,
            initialSnapshot: OrchestrationSnapshot(hiredAgents: [architect]),
            port: port
        )

        await store.dismissAgent(TestTokens.architectID)
        #expect(dismissedIDs == [TestTokens.architectID])
        #expect(store.hiredAgentsByID[TestTokens.architectID] == nil)

        store.applyAgentSpawned(architect, for: TestTokens.sessionOneID)
        #expect(store.hiredAgentsByID[TestTokens.architectID] == architect)

        failFlag.value = true
        await store.dismissAgent(TestTokens.architectID)
        #expect(store.hiredAgentsByID[TestTokens.architectID] == architect)
        #expect(store.lastErrorMessage != nil)
    }

    @Test
    func `WorkbenchEventDispatcher маршрутизирует agentSpawned, agentDismissed, handoffPublished и squadPlanUpdated`(
    ) async {
        let container = WorkbenchStateContainer.makeNoop()
        container.context.selectSession(TestTokens.sessionOneID, projectID: TestTokens.projectID)
        container.chatSession.prepareForSessionSwitch(TestTokens.sessionOneID)
        await container.orchestration.loadOrchestration(for: TestTokens.sessionOneID)

        let spawned = AgentInstanceDescriptor(
            id: TestTokens.implementerID,
            roleSlug: "implementer",
            displayName: "Implementer #1",
            department: .engineering,
            parentAgentID: TestTokens.coordinatorID,
            depth: 1,
            lifecycleState: .working
        )
        container.dispatcher.reduce(.sessionEvent(AgentSessionEvent(
            sessionID: TestTokens.sessionOneID,
            actorTag: TestTokens.implementerID,
            payload: .agentSpawned(agent: spawned)
        )))
        #expect(container.orchestration.hiredAgentsByID[TestTokens.implementerID] == spawned)

        let chip = HandoffChipProjection(
            id: TestTokens.handoffOneID,
            authorAgentID: TestTokens.implementerID,
            authorRoleSlug: "implementer",
            recipientAgentID: TestTokens.coordinatorID,
            status: .completed,
            headline: "Implemented state stores"
        )
        container.dispatcher.reduce(.sessionEvent(AgentSessionEvent(
            sessionID: TestTokens.sessionOneID,
            actorTag: TestTokens.implementerID,
            payload: .handoffPublished(projection: chip)
        )))
        #expect(container.chatSession.activeHandoffChips == [chip])
        #expect(container.diagnostics.artifacts.contains { $0.kind == .handoff })

        let roster = makeSampleRoster()
        container.dispatcher.reduce(.sessionEvent(AgentSessionEvent(
            sessionID: TestTokens.sessionOneID,
            actorTag: TestTokens.coordinatorID,
            payload: .squadPlanUpdated(roster: roster)
        )))
        #expect(container.chatSession.activeSquadPlanRoster == roster)

        container.dispatcher.reduce(.sessionEvent(AgentSessionEvent(
            sessionID: TestTokens.sessionOneID,
            actorTag: TestTokens.implementerID,
            payload: .agentDismissed(agentID: TestTokens.implementerID)
        )))
        #expect(container.orchestration.hiredAgentsByID[TestTokens.implementerID] == nil)
    }

    @Test
    func `ChatSessionStore строго изолирует handoffChips и squadPlanRoster между сессиями S1 и S2`() {
        let store = ChatSessionStore()
        store.prepareForSessionSwitch(TestTokens.sessionOneID)

        let chipOne = HandoffChipProjection(
            id: TestTokens.handoffOneID,
            authorAgentID: TestTokens.architectID,
            authorRoleSlug: "architect",
            status: .completed,
            headline: "S1 handoff"
        )
        let chipTwo = HandoffChipProjection(
            id: TestTokens.handoffTwoID,
            authorAgentID: TestTokens.implementerID,
            authorRoleSlug: "implementer",
            status: .partial,
            headline: "S2 handoff"
        )
        let rosterOne = SquadPlanRoster(title: "S1 Plan", isApprovedByUser: true)
        let rosterTwo = SquadPlanRoster(title: "S2 Plan", isApprovedByUser: false)

        store.applyHandoffPublished(chipTwo, sessionID: TestTokens.sessionTwoID)
        store.applySquadPlanUpdated(rosterTwo, sessionID: TestTokens.sessionTwoID)
        #expect(store.activeHandoffChips.isEmpty)
        #expect(store.activeSquadPlanRoster == nil)

        store.applyHandoffPublished(chipOne, sessionID: TestTokens.sessionOneID)
        store.applySquadPlanUpdated(rosterOne, sessionID: TestTokens.sessionOneID)
        #expect(store.activeHandoffChips == [chipOne])
        #expect(store.activeSquadPlanRoster == rosterOne)

        store.prepareForSessionSwitch(TestTokens.sessionTwoID)
        #expect(store.activeHandoffChips == [chipTwo])
        #expect(store.activeSquadPlanRoster == rosterTwo)
    }

    @Test
    func `DiagnosticsStore лениво загружает HandoffEnvelope, кэширует и очищает при смене сессии`() async {
        var loadCallCount = 0
        let expectedEnvelope = HandoffEnvelope(
            id: TestTokens.handoffOneID,
            sessionID: TestTokens.sessionOneID,
            authorAgentID: TestTokens.architectID,
            authorRoleSlug: "architect",
            recipientAgentID: TestTokens.implementerID,
            status: .completed,
            headline: "Design complete",
            summary: "Full handoff body"
        )
        let store = DiagnosticsStore(
            activeSessionID: TestTokens.sessionOneID,
            port: DiagnosticsActionPort(
                loadFullHandoffEnvelope: { _, handoffID in
                    loadCallCount += 1
                    return handoffID == TestTokens.handoffOneID ? expectedEnvelope : nil
                }
            )
        )

        let firstLoad = await store.loadHandoffEnvelopeIfNeeded(
            handoffID: TestTokens.handoffOneID,
            sessionID: TestTokens.sessionOneID
        )
        let secondLoad = await store.loadHandoffEnvelopeIfNeeded(
            handoffID: TestTokens.handoffOneID,
            sessionID: TestTokens.sessionOneID
        )
        #expect(firstLoad == expectedEnvelope)
        #expect(secondLoad == expectedEnvelope)
        #expect(loadCallCount == 1)
        #expect(store.loadedHandoffEnvelopesByID[TestTokens.handoffOneID] == expectedEnvelope)

        await store.loadDiagnostics(sessionID: TestTokens.sessionTwoID)
        #expect(store.loadedHandoffEnvelopesByID.isEmpty)
        #expect(store.loadingHandoffIDs.isEmpty)
    }

    @Test
    func `OrchestrationStore группирует чертежи ролей по департаментам и переключает sessionPreset`() async {
        var selectedPresets: [SystemHarnessSessionPreset] = []
        let store = OrchestrationStore(
            activeSessionID: TestTokens.sessionOneID,
            initialSnapshot: .previewSample,
            port: OrchestrationActionPort(
                harness: HarnessActionPort(
                    selectSessionPreset: { _, preset in
                        selectedPresets.append(preset)
                    }
                )
            )
        )

        let groups = store.roleBlueprintsByDepartment
        #expect(groups.contains { $0.department == .coordination })
        #expect(groups.contains { $0.department == .engineering })
        #expect(groups.contains { $0.department == .qaAndAudit })

        let customPreset = SystemHarnessSessionPreset(
            id: "compact-engineering",
            displayName: "Compact Engineering",
            rootRoleSlug: "coordinator",
            availableRoleSlugs: ["coordinator", "implementer"],
            maxDelegationDepth: 2
        )
        await store.selectSessionPreset(customPreset)
        #expect(selectedPresets == [customPreset])
        #expect(store.sessionPreset == customPreset)
    }
}
