// ABOUTME: EngineRuntimeTests/SessionCatalogServiceTests.swift
// ROLE: Модульные тесты `SessionCatalogService` и `+Promotion`: проекты, `Scratch`-сессии, промоушен `Scratch -> Project` и Replay `JSONL`.
// BOUNDARIES: Изолированные временные каталоги на диске без изменения `~/.mcp-coop/` пользователя.
// CONTEXT: spec/phase-2-headless-engine-sdd.md (§3.1 п.7, §4 Слайс 2.6b)

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("SessionCatalogService Project CRUD, Scratch Promotion & JSONL Replay")
struct SessionCatalogServiceTests {
    private struct IsolatedCatalogHarness {
        let rootURL: URL
        let service: SessionCatalogService
        let sessionStore: JSONLSessionEventStore

        static func make() throws -> Self {
            let rootURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("session-catalog-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

            let projectsURL = rootURL.appendingPathComponent("projects", isDirectory: true)
            let sessionsURL = rootURL.appendingPathComponent("sessions", isDirectory: true)
            let supportURL = rootURL.appendingPathComponent("support", isDirectory: true)
            let worktreesURL = rootURL.appendingPathComponent("worktrees", isDirectory: true)

            let projectStore = ProjectConfigStore(projectsRootURL: projectsURL)
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsURL)
            let scratchProvider = ScratchWorkspaceProvider(baseSupportDirectoryURL: supportURL)
            let snapshotService = WorkspaceSnapshotService(worktreesRootURL: worktreesURL)

            let service = SessionCatalogService(
                projectConfigStore: projectStore,
                sessionStore: sessionStore,
                scratchProvider: scratchProvider,
                snapshotService: snapshotService
            )
            return Self(rootURL: rootURL, service: service, sessionStore: sessionStore)
        }

        func cleanup() {
            try? FileManager.default.removeItem(at: rootURL)
        }
    }

    @Test("Registers, updates trust, manages allowed domains, lists, and deletes project configs safely")
    func projectCatalogLifecycle() throws {
        let harness = try IsolatedCatalogHarness.make()
        defer { harness.cleanup() }

        let userProjectDir = harness.rootURL.appendingPathComponent("MySwiftApp", isDirectory: true)
        try FileManager.default.createDirectory(at: userProjectDir, withIntermediateDirectories: true)
        let readmeURL = userProjectDir.appendingPathComponent("README.md")
        try "# MySwiftApp".write(to: readmeURL, atomically: true, encoding: .utf8)

        // 1. Первичная регистрация всегда создаёт проект с isTrusted == false
        let created = try harness.service.registerOrUpdateProject(at: userProjectDir)
        #expect(created.isTrusted == false)
        #expect(created.name == "MySwiftApp")

        // 2. Выдача доверия и повторная регистрация сохраняет isTrusted == true
        let trusted = try #require(try harness.service.setProjectTrust(projectID: created.id, isTrusted: true))
        #expect(trusted.isTrusted == true)

        let reRegistered = try harness.service.registerOrUpdateProject(at: userProjectDir)
        #expect(reRegistered.id == created.id)
        #expect(reRegistered.isTrusted == true)

        // 3. Управление белым списком исходящих сетевых доменов
        let withDomain = try #require(
            try harness.service.addAllowedNetworkDomain("  API.OpenRouter.ai ", projectID: created.id)
        )
        #expect(withDomain.allowedNetworkDomains == ["api.openrouter.ai"])

        let withoutDomain = try #require(
            try harness.service.removeAllowedNetworkDomain("api.openrouter.ai", projectID: created.id)
        )
        #expect(withoutDomain.allowedNetworkDomains.isEmpty)

        #expect(try harness.service.loadAllProjects().count == 1)

        // 4. Удаление паспорта проекта не трогает файлы пользователя на диске
        try harness.service.deleteProjectConfig(id: created.id)
        #expect(try harness.service.loadAllProjects().isEmpty)
        #expect(FileManager.default.fileExists(atPath: readmeURL.path))
    }

    @Test("Creates Scratch session with default diagnostic title, promotes Scratch -> Project, and cleans up safely")
    func scratchCreationAndPromotionToProject() async throws {
        let harness = try IsolatedCatalogHarness.make()
        defer { harness.cleanup() }

        // 1. Создание Scratch-сессии использует RuntimeDiagnosticCode.defaultUntitledSessionTitle
        let scratchManifest = try await harness.service.createScratchSession()
        #expect(
            scratchManifest.title == RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage
        )
        #expect(scratchManifest.isCustomTitle == false)
        #expect(scratchManifest.authority.mode.isScratch == true)

        let scratchRootURL = scratchManifest.authority.rootDirectoryURL
        let draftFileURL = scratchRootURL.appendingPathComponent("DraftPrototype.swift")
        try "struct DraftPrototype {}".write(to: draftFileURL, atomically: true, encoding: .utf8)

        // 2. Подготовка целевой папки проекта и промоушен Scratch -> Project
        let targetProjectURL = harness.rootURL.appendingPathComponent("PromotedProject", isDirectory: true)
        try FileManager.default.createDirectory(at: targetProjectURL, withIntermediateDirectories: true)

        var projectConfig = try harness.service.registerOrUpdateProject(at: targetProjectURL)
        projectConfig = try #require(
            try harness.service.setProjectTrust(projectID: projectConfig.id, isTrusted: true)
        )

        let promotedManifest = try #require(
            try await harness.service.promoteStoredSessionToProject(
                sessionID: scratchManifest.sessionID,
                targetProject: projectConfig
            )
        )
        #expect(promotedManifest.projectID == projectConfig.id)
        #expect(promotedManifest.authority.mode.isScratch == false)
        #expect(promotedManifest.authority.isWorkspaceTrusted == true)

        let migratedFileURL = targetProjectURL.appendingPathComponent("DraftPrototype.swift")
        #expect(FileManager.default.fileExists(atPath: migratedFileURL.path))

        // 3. Удаление промоутированной проектной сессии удаляет манифест, но НЕ удаляет папку проекта пользователя
        try await harness.service.deleteSessionFromDisk(sessionID: promotedManifest.sessionID)
        #expect(try await harness.service.loadAllSessionManifests().isEmpty)
        #expect(FileManager.default.fileExists(atPath: migratedFileURL.path))

        // 4. Удаление эфемерной Scratch-сессии удаляет и её временную Scratch-директорию
        let disposableScratch = try await harness.service.createScratchSession(title: "Temp Scratch")
        #expect(disposableScratch.title == "Temp Scratch")
        #expect(disposableScratch.isCustomTitle == true)
        let disposableDir = disposableScratch.authority.rootDirectoryURL
        #expect(FileManager.default.fileExists(atPath: disposableDir.path))

        try await harness.service.deleteSessionFromDisk(sessionID: disposableScratch.sessionID)
        #expect(!FileManager.default.fileExists(atPath: disposableDir.path))
    }

    @Test("Replays JSONL conversation history, grill selection, compaction checkpoints, and subagent memory resets")
    func jsonlHistoryReplayAndCompactionWindow() async throws {
        let harness = try IsolatedCatalogHarness.make()
        defer { harness.cleanup() }

        let manifest = try await harness.service.createScratchSession()
        let sessionID = manifest.sessionID

        let grillPayload = InteractiveGrillQuestionPayload(
            question: "Choose transport?",
            options: [
                InteractiveGrillOption(id: "stdio", title: "Stdio", isRecommended: true),
                InteractiveGrillOption(id: "http", title: "Streamable HTTP")
            ]
        )
        let responseMessageID = UUID()

        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .userPromptSubmitted(
                    promptPreview: "Design MCP connector",
                    blobReference: nil,
                    slashCommandSlug: "grill-me"
                )
            )
        )
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                id: responseMessageID,
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .agentResponseEmitted(
                    responsePreview: "Please pick transport.",
                    blobReference: nil,
                    grillQuestion: grillPayload
                )
            )
        )

        try await harness.service.updateSelectedGrillOption(
            sessionID: sessionID,
            actorTag: .mainAgent,
            messageID: responseMessageID,
            selectedOptionID: "http"
        )

        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .contextCompacted(
                    summary: ContextCompactionSummaryMetadata(
                        summaryMarkdown: "Selected Streamable HTTP transport.",
                        estimatedTokensBefore: 100,
                        estimatedTokensAfter: 20,
                        compactedTurnCount: 1
                    )
                )
            )
        )
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .userPromptSubmitted(
                    promptPreview: "Now implement OAuth PKCE",
                    blobReference: nil
                )
            )
        )

        // Проверка артефактов (создание + удаление) и изменений файлов
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .fileChanged(
                    directoryPath: "Sources",
                    fileName: "OAuth.swift",
                    kind: .added,
                    addedLines: 45,
                    deletedLines: 0
                )
            )
        )
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .artifactProduced(fileName: "plan.md", kind: .plan, byteCount: 64)
            )
        )
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .mainAgent,
                payload: .artifactRemoved(fileName: "plan.md", kind: .plan)
            )
        )

        // Проверка отсечения памяти сабагента после resetMemory: true
        let subAgent = AgentActorTag.subAgent(index: 1)
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: subAgent,
                payload: .userPromptSubmitted(promptPreview: "Old task before reset", blobReference: nil)
            )
        )
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: subAgent,
                payload: .subagentStateChanged(state: .sleeping, resetMemory: true)
            )
        )
        try await harness.sessionStore.appendEvent(
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: subAgent,
                payload: .userPromptSubmitted(promptPreview: "Fresh task after reset", blobReference: nil)
            )
        )

        let history = try await harness.service.loadConversationHistory(
            sessionID: sessionID,
            agents: [.mainAgent, subAgent]
        )
        let mainTimeline = try #require(history[.mainAgent])
        #expect(mainTimeline.count == 4)
        #expect(mainTimeline[1].grillQuestionPayload?.selectedOptionID == "http")
        #expect(mainTimeline[2].compactionSummary?.summaryMarkdown == "Selected Streamable HTTP transport.")

        let subTimeline = try #require(history[subAgent])
        #expect(subTimeline.count == 1)
        #expect(subTimeline.first?.text == "Fresh task after reset")

        let activeMessages = try await harness.service.loadActiveLLMConversationMessages(
            sessionID: sessionID,
            actorTag: .mainAgent,
            artifactStore: NoopArtifactStore()
        )
        #expect(activeMessages.count == 3)
        #expect(activeMessages[0].role == .user)
        #expect(activeMessages[0].content.contains("Selected Streamable HTTP transport."))
        #expect(activeMessages[1].role == .agent)
        #expect(activeMessages[2].content == "Now implement OAuth PKCE")

        let changedFiles = try await harness.service.loadSessionChangedFiles(
            sessionID: sessionID,
            agents: [.mainAgent]
        )
        #expect(changedFiles.map(\.relativePath) == ["Sources/OAuth.swift"])

        let remainingArtifacts = try await harness.service.loadSessionArtifacts(
            sessionID: sessionID,
            agents: [.mainAgent]
        )
        #expect(remainingArtifacts.isEmpty)
    }
}

private struct NoopArtifactStore: SessionArtifactStoring {
    func ingestExternalFiles(
        _ fileURLs: [URL],
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult {
        SessionArtifactIngestResult()
    }

    func storeGeneratedArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        data: Data,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) throws -> AgentArtifactItem {
        AgentArtifactItem(fileName: fileName, kind: kind, actorTag: actorTag, byteCount: data.count)
    }

    func extractAndStoreResponseArtifacts(
        from responseText: String,
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> [AgentArtifactItem] {
        []
    }

    func removeArtifact(fileName: String, kind: AgentArtifactKind, sessionID: UUID) -> Bool {
        false
    }

    func scanSessionArtifacts(
        sessionID: UUID,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag
    ) -> SessionArtifactIngestResult {
        SessionArtifactIngestResult()
    }

    func buildPromptContextSupplement(for attachments: [AgentArtifactItem]) -> String {
        ""
    }

    func loadImageAttachments(for attachments: [AgentArtifactItem]) -> [LLMChatImageAttachment] {
        []
    }
}
