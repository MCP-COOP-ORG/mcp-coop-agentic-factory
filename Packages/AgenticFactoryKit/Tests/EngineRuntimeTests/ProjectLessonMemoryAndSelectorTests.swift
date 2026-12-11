// ABOUTME: EngineRuntimeTests/ProjectLessonMemoryAndSelectorTests.swift
// ROLE: Модульные тесты ProjectLessonMemoryStore, ProjectLessonSelector, AuthorVerifierSubgraphRunner и KV-prefix инвариантности RuntimeTurnOrchestrator.
// BOUNDARIES: Изолированные временные директории на диске без сетевых запросов и GUI.
// CONTEXT: Верифицирует DLP-очистку до записи, права 0o600, жёсткое исключение .pendingReview и неизменность systemPrompt.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("ProjectLessonMemoryStore, ProjectLessonSelector & KV-Prefix Invariance")
struct ProjectLessonMemoryAndSelectorTests {
    private enum Fixtures {
        static let leakedGitHubToken = "ghp_1234567890abcdefghijklmnop"
        static let leakedOpenAIKey = "sk-proj1234567890abcdefghijkl"
        static let sessionSecret = "super-secret-value-9911"
        static let ownerOnlyFileMode: Int = 0o600
        static let ownerOnlyDirectoryMode: Int = 0o700
        static let permissionMask: Int = 0o777
        static let pinnedSystemPrompt = "Immutable system prompt prefix for KV-cache."
        static let maxInjected = ProjectLessonSelector.Tokens.maxInjectedLessons
        static let seedLessonsCount = 8
    }

    private static func makeTempProjectRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectLessons-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func makeNode(id: String) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: id,
            kind: .module,
            layer: .domain,
            title: id,
            summaryText: "",
            markdownBody: "",
            updatedAt: "2026-12-11",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            testFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/repo/.context/entities/modules/\(id).md",
            relativeDisplayPath: ".context/entities/modules/\(id).md"
        )
    }

    @Test
    func `DLP скраббит секреты ДО записи на диск, выставляет права 0o600 и поддерживает updateStatus/delete`(
    ) async throws {
        let projectRoot = try Self.makeTempProjectRoot()
        let memoryRoot = try Self.makeTempProjectRoot()
        defer {
            try? FileManager.default.removeItem(at: projectRoot)
            try? FileManager.default.removeItem(at: memoryRoot)
        }

        let store = ProjectLessonMemoryStore(memoryRootURL: memoryRoot)
        let candidate = ProjectLessonRecord(
            title: "Token leak with \(Fixtures.leakedGitHubToken)",
            symptom: "Exposed \(Fixtures.sessionSecret)",
            guardrailRule: "Never log \(Fixtures.leakedOpenAIKey) in tool output",
            scopedModuleIDs: ["mod-engine-runtime"],
            source: .foremanAbort,
            status: .active
        )

        let decision = try await store.proposeLesson(
            candidate,
            projectRootURL: projectRoot,
            sessionSecrets: [Fixtures.sessionSecret]
        )
        guard case let .admitted(admitted) = decision else {
            Issue.record("Expected candidate admission")
            return
        }
        #expect(admitted.status == .pendingReview)
        #expect(!admitted.title.contains(Fixtures.leakedGitHubToken))
        #expect(!admitted.symptom.contains(Fixtures.sessionSecret))
        #expect(!admitted.guardrailRule.contains(Fixtures.leakedOpenAIKey))

        let fileURL = ProjectLessonMemoryStore.lessonsFileURL(
            memoryRootURL: memoryRoot,
            projectRootURL: projectRoot
        )
        #expect(!FileManager.default.fileExists(atPath: projectRoot.appendingPathComponent(".mcp-coop").path))
        try Self.assertRedactedAndOwnerOnly(fileURL: fileURL)

        let activated = try await store.updateStatus(
            lessonID: admitted.id,
            status: .active,
            projectRootURL: projectRoot
        )
        #expect(activated.first?.status == .active)

        let reloaded = await store.loadLessons(projectRootURL: projectRoot)
        #expect(reloaded.count == 1)
        #expect(reloaded.first?.id == admitted.id)

        let afterDelete = try await store.deleteLesson(lessonID: admitted.id, projectRootURL: projectRoot)
        #expect(afterDelete.isEmpty)
    }

    @Test
    func `Повторное proposeLesson возрождает .dismissed урок в .pendingReview, но отклоняет дубликат .pendingReview/.active`(
    ) async throws {
        let projectRoot = try Self.makeTempProjectRoot()
        let memoryRoot = try Self.makeTempProjectRoot()
        defer {
            try? FileManager.default.removeItem(at: projectRoot)
            try? FileManager.default.removeItem(at: memoryRoot)
        }

        let store = ProjectLessonMemoryStore(memoryRootURL: memoryRoot)
        let first = ProjectLessonRecord(
            title: "Avoid raw shell",
            guardrailRule: "Always run swift test via package-path",
            scopedModuleIDs: ["mod-runtime"],
            source: .userFlagged
        )

        guard case let .admitted(admitted) = try await store.proposeLesson(first, projectRootURL: projectRoot) else {
            Issue.record("Expected initial admission")
            return
        }

        let dupPending = try await store.proposeLesson(first, projectRootURL: projectRoot)
        #expect(dupPending == .rejected(.duplicateSignature))

        _ = try await store.updateStatus(lessonID: admitted.id, status: .dismissed, projectRootURL: projectRoot)

        let revivedDecision = try await store.proposeLesson(first, projectRootURL: projectRoot)
        guard case let .admitted(revived) = revivedDecision else {
            Issue.record("Expected dismissed lesson to be restored to .pendingReview")
            return
        }
        #expect(revived.id == admitted.id)
        #expect(revived.status == .pendingReview)

        let loaded = await store.loadLessons(projectRootURL: projectRoot)
        #expect(loaded.count == 1)
        #expect(loaded.first?.status == .pendingReview)
    }

    private static func assertRedactedAndOwnerOnly(fileURL: URL) throws {
        let rawContent = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(!rawContent.contains(Fixtures.leakedGitHubToken))
        #expect(!rawContent.contains(Fixtures.leakedOpenAIKey))
        #expect(!rawContent.contains(Fixtures.sessionSecret))
        #expect(rawContent.contains(SandboxTokens.dlpRedactedPrefix))

        let fileAttrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let fileMode = (fileAttrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((fileMode & Fixtures.permissionMask) == Fixtures.ownerOnlyFileMode)

        let dirAttrs = try FileManager.default.attributesOfItem(
            atPath: fileURL.deletingLastPathComponent().path
        )
        let dirMode = (dirAttrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        #expect((dirMode & Fixtures.permissionMask) == Fixtures.ownerOnlyDirectoryMode)
    }

    @Test
    func `ProjectLessonSelector исключает pendingReview и dismissed, приоритизирует steeringScope и соблюдает лимит 6`() {
        let setup = Self.makeSelectorTestFixture()
        let graph = ContextGraphSnapshot(
            nodesByID: [
                "mod-pinned": Self.makeNode(id: "mod-pinned"),
                "mod-graph": Self.makeNode(id: "mod-graph")
            ],
            orderedNodes: [Self.makeNode(id: "mod-pinned"), Self.makeNode(id: "mod-graph")]
        )
        let scope = ContextSteeringScope(nodePolicies: ["mod-pinned": .writable])
        let selector = ProjectLessonSelector()
        let selected = selector.selectActiveLessons(
            from: setup.pool,
            steeringScope: scope,
            contextGraph: graph
        )

        #expect(selected.count == Fixtures.maxInjected)
        #expect(selected.allSatisfy { $0.status == .active })
        #expect(!selected.contains(where: { $0.id == setup.pendingID || $0.id == setup.dismissedID }))
        #expect(selected.first?.id == setup.pinnedID)
        #expect(selected.dropFirst().first?.id == setup.graphID)

        let xml = selector.renderTailXML(for: selected)
        #expect(xml?.contains("<project_learned_guardrails>") == true)
        #expect(xml?.contains("&lt;alpha&gt; &amp; beta") == true)
        #expect(xml?.contains("Pending rule") == false)
    }

    private struct SelectorTestFixture {
        let pool: [ProjectLessonRecord]
        let pendingID: UUID
        let dismissedID: UUID
        let pinnedID: UUID
        let graphID: UUID
    }

    private static func makeSelectorTestFixture() -> SelectorTestFixture {
        let now = Date()
        let pending = ProjectLessonRecord(
            title: "Pending",
            guardrailRule: "Pending rule must never inject",
            scopedModuleIDs: ["mod-pinned"],
            source: .foremanAbort,
            status: .pendingReview,
            createdAt: now
        )
        let dismissed = ProjectLessonRecord(
            title: "Dismissed",
            guardrailRule: "Dismissed rule must never inject",
            scopedModuleIDs: ["mod-pinned"],
            source: .userFlagged,
            status: .dismissed,
            createdAt: now
        )
        var pool: [ProjectLessonRecord] = [pending, dismissed]
        for index in 0 ..< Fixtures.seedLessonsCount {
            pool.append(ProjectLessonRecord(
                title: "Global \(index)",
                guardrailRule: "Global rule \(index)",
                scopedModuleIDs: [],
                source: .userFlagged,
                status: .active,
                createdAt: now.addingTimeInterval(TimeInterval(-index))
            ))
        }
        let pinnedLesson = ProjectLessonRecord(
            title: "Pinned",
            guardrailRule: "Pinned module rule <alpha> & beta",
            scopedModuleIDs: ["mod-pinned"],
            source: .verifierReject,
            status: .active,
            createdAt: now.addingTimeInterval(-100)
        )
        let graphLesson = ProjectLessonRecord(
            title: "Graph",
            guardrailRule: "Graph module rule",
            scopedModuleIDs: ["mod-graph"],
            source: .foremanAbort,
            status: .active,
            createdAt: now.addingTimeInterval(-90)
        )
        pool.append(contentsOf: [pinnedLesson, graphLesson])
        return SelectorTestFixture(
            pool: pool,
            pendingID: pending.id,
            dismissedID: dismissed.id,
            pinnedID: pinnedLesson.id,
            graphID: graphLesson.id
        )
    }

    @Test
    func `RuntimeTurnOrchestrator добавляет <project_learned_guardrails> в tail contextSupplement без мутации systemPrompt`() {
        let manifest = AgentManifestDescriptor(
            id: "main",
            actorTag: .defaultRoot,
            name: "Main",
            description: "Coordinator",
            systemPrompt: Fixtures.pinnedSystemPrompt
        )
        let activeLesson = ProjectLessonRecord(
            title: "Active",
            guardrailRule: "Run swift test after modifying Domain",
            scopedModuleIDs: ["mod-domain"],
            source: .verifierReject,
            status: .active
        )
        let pendingLesson = ProjectLessonRecord(
            title: "Pending",
            guardrailRule: "Unapproved rule must stay hidden",
            scopedModuleIDs: ["mod-domain"],
            source: .foremanAbort,
            status: .pendingReview
        )
        let input = RuntimeTurnOrchestrationInput(
            sessionID: UUID(),
            prompt: "Refactor",
            agentCatalog: AgentCatalogConfiguration(agents: [manifest]),
            modelCatalog: LLMModelCatalogConfiguration(),
            contextSupplement: "Base supplement",
            steeringScope: ContextSteeringScope(nodePolicies: ["mod-domain": .writable]),
            activeProjectLessons: [activeLesson, pendingLesson]
        )

        let supplement = RuntimeTurnOrchestrator.effectiveContextSupplement(for: input)
        #expect(supplement.hasPrefix("Base supplement"))
        #expect(supplement.contains("<mission_steering_scope>"))
        #expect(supplement.contains("<project_learned_guardrails>"))
        #expect(supplement.contains("Run swift test after modifying Domain"))
        #expect(!supplement.contains("Unapproved rule must stay hidden"))
        #expect(manifest.systemPrompt == Fixtures.pinnedSystemPrompt)
    }

    @Test
    func `AuthorVerifierSubgraphRunner эмитит кандидата урока при отклонении патча верификатором`() async {
        let proposed = MutexBox<[ProjectLessonRecord]>([])
        let bridge = Self.makeVerifierRejectBridge(proposed: proposed)
        let runner = AuthorVerifierSubgraphRunner(maxVerificationRounds: 2)
        let outcome = await runner.run(
            callID: "call-1",
            initialObjective: "Add feature",
            initialInboundHandoffs: [],
            initialResetContext: false,
            bridge: bridge
        )

        #expect(outcome.finalStatus == .architecturalBlocker)
        let captured = proposed.withLock { $0 }
        #expect(captured.count == 1)
        #expect(captured.first?.source == .verifierReject)
        #expect(captured.first?.status == .pendingReview)
        #expect(captured.first?.guardrailRule == "PresentationState must not import EngineRuntime")
    }

    private static func makeVerifierRejectBridge(
        proposed: MutexBox<[ProjectLessonRecord]>
    ) -> AuthorVerifierRoundBridge {
        let sessionID = UUID()
        let authorEnv = HandoffEnvelope(
            id: HandoffID(sequenceNumber: 1),
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "implementer"),
            authorRoleSlug: "implementer",
            status: .completed,
            headline: "Impl",
            summary: "Implemented patch",
            modifiedRelativePaths: ["Sources/Domain/Model.swift"]
        )
        let verifierEnv = HandoffEnvelope(
            id: HandoffID(sequenceNumber: 2),
            sessionID: sessionID,
            authorAgentID: AgentInstanceID(roleSlug: "reviewer"),
            authorRoleSlug: "reviewer",
            status: .architecturalBlocker,
            headline: "Layer violation",
            summary: "PresentationState must not import EngineRuntime",
            openRisks: ["Horizontal dependency detected"]
        )
        return AuthorVerifierRoundBridge(
            executeAuthorRound: { _, _, _ in
                AuthorVerifierTurnStep(
                    toolResult: AgentToolResult(toolCallID: "a1", toolName: "delegate", content: "ok", isError: false),
                    envelope: authorEnv
                )
            },
            executeVerifierRound: { _, _, _ in
                AuthorVerifierTurnStep(
                    toolResult: AgentToolResult(
                        toolCallID: "v1",
                        toolName: "verify",
                        content: "reject",
                        isError: false
                    ),
                    envelope: verifierEnv
                )
            },
            publishMaxRoundsBlockerEnvelope: { _, _, _ in nil },
            onLessonCandidateProposed: { candidate in
                proposed.withLock { $0.append(candidate) }
            }
        )
    }
}
