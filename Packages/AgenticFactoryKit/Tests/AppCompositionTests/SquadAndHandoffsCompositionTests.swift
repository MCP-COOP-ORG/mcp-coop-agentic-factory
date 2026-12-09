// ABOUTME: AppCompositionTests/SquadAndHandoffsCompositionTests.swift
// ROLE: Интеграционные тесты склейки живого отряда, пресетов сессии, ленивых хэндоффов #H-N и потока событий.
// BOUNDARIES: Работает строго во временной песочнице без ~/.mcp-coop, системного Keychain и сети.
// CONTEXT: Верифицирует LiveOrchestrationAndInspectorPorts+SquadAndHandoffs, DiagnosticsActionPort и RuntimeEventStreamBinder.

@testable import AppComposition
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState
import Synchronization
import SystemHarness
import Testing

private final class SquadTestKeychainVault: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private let keys = Mutex<[UUID: String]>([:])
    private let secrets = Mutex<[String: String]>([:])

    nonisolated init() {}

    nonisolated func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        keys.withLock { $0[modelID] = apiKey }
    }

    nonisolated func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        keys.withLock { $0[modelID] }
    }

    nonisolated func deleteAPIKey(forModelID modelID: UUID) throws {
        _ = keys.withLock { $0.removeValue(forKey: modelID) }
    }

    nonisolated func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        secrets.withLock { $0["\(serverID):\(keyName)"] = secretValue }
    }

    nonisolated func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        secrets.withLock { $0["\(serverID):\(keyName)"] }
    }

    nonisolated func deleteServerSecret(serverID: String, keyName: String) throws {
        _ = secrets.withLock { $0.removeValue(forKey: "\(serverID):\(keyName)") }
    }
}

@Suite("Squad & Handoffs Live Composition")
@MainActor
struct SquadAndHandoffsCompositionTests {
    private enum TestTokens {
        static let handoffHeadline = "Completed composition wiring"
        static let handoffSummary = "Full handoff body for lazy diagnostics inspection."
        static let childObjective = "Implement SquadAndHandoffs live port helpers."
        static let rosterTitle = "Composition Verification Plan"
        static let pollStepMilliseconds = 20
        static let pollMaxIterations = 50
    }

    private func makeIsolatedContainer() throws -> (container: AppEnvironmentContainer, cleanup: () -> Void) {
        let uniqueID = UUID().uuidString
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-squad-tests-\(uniqueID)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let suiteName = "ai.mcpcoop.tests.squad.\(uniqueID)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        let keychain = SquadTestKeychainVault()

        let container = AppEnvironmentContainer(
            profileRootURL: rootURL,
            userDefaults: defaults,
            llmKeychainStore: keychain,
            mcpKeychainStore: keychain,
            environmentOverride: [:]
        )
        return (container, {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: rootURL)
        })
    }

    @Test
    func `loadOrchestration гидратирует нанятых агентов и чипы #H-N, а dismissAgent распускает субагента`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        let treeRegistry = container.services.turnOrchestrator.agentTreeRegistry
        _ = treeRegistry.ensureRootInitialized(sessionID: sessionID)
        let implementerSpec = DefaultSystemHarnessProvider.shared.roleSpec(forRoleSlug: "implementer")
        let allocation = try treeRegistry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: sessionID,
                parentAgentID: .defaultRoot,
                roleSpec: implementerSpec,
                objectiveSummary: TestTokens.childObjective
            ),
            availableRolesSummary: "implementer"
        )
        let published = container.services.kernel.handoffBlackboard.publish(
            HandoffPublishRequest(
                sessionID: sessionID,
                authorAgentID: allocation.descriptor.id,
                recipientAgentID: .defaultRoot,
                headline: TestTokens.handoffHeadline,
                summary: TestTokens.handoffSummary
            )
        )

        await container.workbench.orchestration.loadOrchestration(for: sessionID)

        #expect(container.workbench.orchestration.hiredAgentsByID[allocation.descriptor.id] != nil)
        let tree = container.workbench.orchestration.pipelineAgentTree(
            handoffChips: [published.makeChipProjection()]
        )
        #expect(tree.hasNonRootHiredAgents)

        await container.workbench.orchestration.dismissAgent(allocation.descriptor.id)
        #expect(container.workbench.orchestration.hiredAgentsByID[allocation.descriptor.id] == nil)
        let remainingActive = treeRegistry.activeAgents(in: sessionID).map(\.id)
        #expect(!remainingActive.contains(allocation.descriptor.id))
    }

    @Test
    func `loadFullHandoffEnvelope работает через боевые порты`() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        await container.workbench.orchestration.loadOrchestration(for: sessionID)

        let envelope = container.services.kernel.handoffBlackboard.publish(
            HandoffPublishRequest(
                sessionID: sessionID,
                authorAgentID: .defaultRoot,
                headline: TestTokens.handoffHeadline,
                summary: TestTokens.handoffSummary
            )
        )

        await container.workbench.diagnostics.loadHandoffEnvelopeIfNeeded(
            handoffID: envelope.id,
            sessionID: sessionID
        )
        let cached = container.workbench.diagnostics.loadedHandoffEnvelopesByID[envelope.id]
        #expect(cached?.id == envelope.id)
        #expect(cached?.summary == TestTokens.handoffSummary)
    }

    private func makeBinderFixtures(
        architectID: AgentInstanceID
    ) -> (AgentInstanceDescriptor, HandoffChipProjection, SquadPlanRoster) {
        let descriptor = AgentInstanceDescriptor(
            id: architectID,
            roleSlug: "architect",
            displayName: "Architect #1",
            department: .engineering,
            parentAgentID: .defaultRoot,
            depth: 1,
            lifecycleState: .working
        )
        let chip = HandoffChipProjection(
            id: HandoffID(sequenceNumber: 1),
            authorAgentID: architectID,
            authorRoleSlug: "architect",
            recipientAgentID: .defaultRoot,
            status: .completed,
            headline: TestTokens.handoffHeadline
        )
        let roster = SquadPlanRoster(
            title: TestTokens.rosterTitle,
            members: [
                SquadPlanMemberSpec(
                    id: architectID,
                    roleSlug: "architect",
                    displayName: "Architect #1",
                    department: .engineering,
                    parentAgentID: .defaultRoot,
                    objectiveSummary: TestTokens.childObjective
                )
            ]
        )
        return (descriptor, chip, roster)
    }

    @Test
    func `RuntimeEventStreamBinder транслирует события отряда и хэндоффов без фильтрации`() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()

        let sessionID = try #require(container.workbench.projects.selectedSessionID)
        let architectID = AgentInstanceID(roleSlug: "architect")
        let (spawnedDescriptor, handoffProjection, roster) = makeBinderFixtures(architectID: architectID)

        await container.services.eventBus.publish(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: architectID,
                payload: .agentSpawned(agent: spawnedDescriptor)
            )
        )
        await container.services.eventBus.publish(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: architectID,
                payload: .handoffPublished(projection: handoffProjection)
            )
        )
        await container.services.eventBus.publish(
            AgentSessionEvent(sessionID: sessionID, actorTag: .defaultRoot, payload: .squadPlanUpdated(roster: roster))
        )

        for _ in 0 ..< TestTokens.pollMaxIterations {
            if container.workbench.orchestration.hiredAgentsByID[architectID] != nil,
               container.workbench.chatSession.activeHandoffChips.contains(where: { $0.id == handoffProjection.id }),
               container.workbench.chatSession.activeSquadPlanRoster?.title == TestTokens.rosterTitle {
                break
            }
            try await Task.sleep(for: .milliseconds(TestTokens.pollStepMilliseconds))
        }

        #expect(container.workbench.orchestration.hiredAgentsByID[architectID] != nil)
        #expect(container.workbench.chatSession.activeHandoffChips.contains(where: { $0.id == handoffProjection.id }))
        #expect(container.workbench.chatSession.activeSquadPlanRoster?.title == TestTokens.rosterTitle)

        await container.services.eventBus.publish(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: architectID,
                payload: .agentDismissed(agentID: architectID)
            )
        )
        for _ in 0 ..< TestTokens.pollMaxIterations {
            if container.workbench.orchestration.hiredAgentsByID[architectID] == nil {
                break
            }
            try await Task.sleep(for: .milliseconds(TestTokens.pollStepMilliseconds))
        }
        #expect(container.workbench.orchestration.hiredAgentsByID[architectID] == nil)
    }

    @Test
    func `loadOrchestration выполняет холодную гидратацию handoffChips и squadPlanRoster строго для активной сессии`(
    ) async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        await container.bootstrap()
        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()
        let firstSessionID = try #require(container.workbench.projects.selectedSessionID)
        try await seedNonEmptySession(firstSessionID, in: container)

        let treeRegistry = container.services.turnOrchestrator.agentTreeRegistry
        _ = treeRegistry.ensureRootInitialized(sessionID: firstSessionID)
        let implementerSpec = DefaultSystemHarnessProvider.shared.roleSpec(forRoleSlug: "implementer")
        let childAllocation = try treeRegistry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: firstSessionID,
                parentAgentID: .defaultRoot,
                roleSpec: implementerSpec,
                objectiveSummary: TestTokens.childObjective
            ),
            availableRolesSummary: "implementer"
        )
        let published = try await container.services.kernel.handoffBlackboard.publishAndPersist(
            HandoffPublishRequest(
                sessionID: firstSessionID,
                authorAgentID: childAllocation.descriptor.id,
                recipientAgentID: .defaultRoot,
                headline: TestTokens.handoffHeadline,
                summary: TestTokens.handoffSummary
            )
        )
        container.services.kernel.handoffBlackboard.evictSession(firstSessionID)

        await container.workbench.projects.createScratchSession()
        await container.eventBinder.waitForPendingSessionReload()
        let secondSessionID = try #require(container.workbench.projects.selectedSessionID)
        #expect(secondSessionID != firstSessionID)
        #expect(container.workbench.chatSession.activeHandoffChips.isEmpty)
        #expect(container.workbench.chatSession.activeSquadPlanRoster == nil)

        container.workbench.projects.selectSession(firstSessionID)
        await container.workbench.orchestration.loadOrchestration(for: firstSessionID)

        #expect(container.workbench.chatSession.activeHandoffChips.contains(where: { $0.id == published.id }))
        #expect(
            container.workbench.chatSession.activeSquadPlanRoster?.members.contains(where: {
                $0.id == childAllocation.descriptor.id
            }) == true
        )

        container.workbench.projects.selectSession(secondSessionID)
        await container.workbench.orchestration.loadOrchestration(for: secondSessionID)
        #expect(container.workbench.chatSession.activeHandoffChips.isEmpty)
        #expect(container.workbench.chatSession.activeSquadPlanRoster == nil)
    }

    @Test
    func `setProjectMaxDelegationDepth persists to ProjectConfigStore and reloads`() async throws {
        let (container, cleanup) = try makeIsolatedContainer()
        defer { cleanup() }

        let projectDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-depth-proj-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectDir) }

        await container.bootstrap()
        let added = try container.services.catalogService.registerOrUpdateProject(at: projectDir)
        await container.workbench.projects.loadCatalog()
        #expect(container.workbench.projects.projects.first(where: { $0.id == added.id })?.maxDelegationDepth == 1)

        await container.workbench.projects.setProjectMaxDelegationDepth(id: added.id, maxDelegationDepth: 2)
        #expect(container.workbench.projects.projects.first(where: { $0.id == added.id })?.maxDelegationDepth == 2)

        let persisted = try container.services.projectConfigStore.loadProjectConfig(id: added.id)
        #expect(persisted?.maxDelegationDepth == 2)

        await container.workbench.projects.setProjectMaxDelegationDepth(id: added.id, maxDelegationDepth: 0)
        let persistedZero = try container.services.projectConfigStore.loadProjectConfig(id: added.id)
        #expect(persistedZero?.maxDelegationDepth == 0)
    }

    private func seedNonEmptySession(
        _ sessionID: UUID,
        in container: AppEnvironmentContainer
    ) async throws {
        try await container.services.sessionEventStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .userPromptSubmitted(
                    promptPreview: TestTokens.childObjective,
                    blobReference: nil,
                    attachments: [],
                    slashCommandSlug: nil,
                    mentions: []
                )
            )
        )
    }
}
