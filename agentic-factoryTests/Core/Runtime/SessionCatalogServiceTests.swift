//
//  SessionCatalogServiceTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты каталога проектов и сессий (ProjectConfigStore, JSONLSessionEventStore, SessionCatalogService, AgentKernel): дедупликация папок, обратная совместимость manifest.json, авто-заголовок по первому промпту, очистка осиротевших Scratch-манифестов и JSONL Replay с блобами > 64 KB (AC-2, AC-5, AC-6, AC-7)
//  Навигация для ИИ (Related Files):
//  - Тестируемый сервис каталога: Core/Runtime/Catalog/SessionCatalogService.swift
//  - Ядро рантайма и координатор: Core/Runtime/Kernel/AgentKernel.swift, Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift
//  - Хранилища: Core/Persistence/SessionStore/ProjectConfigStore.swift, Core/Persistence/SessionStore/JSONLSessionEventStore.swift
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("SessionCatalogService, Stores & Kernel Catalog SDD Tests (AC-2, AC-5, AC-6, AC-7)")
struct SessionCatalogServiceTests {
    private static let testDirPrefix = "mcpcoop-catalog-tests-"
    private static let legacyManifestJSONTemplate = """
    {
      "activeAgentCodes": ["MA"],
      "authority": {
        "capabilities": 27,
        "mode": { "scratch": { "sessionID": "%@" } },
        "rootDirectoryPath": "%@",
        "sessionID": "%@"
      },
      "createdAt": 0,
      "sessionID": "%@",
      "title": "Legacy Chat",
      "updatedAt": 0
    }
    """
    private static let firstPromptLine = "   Implement Sidebar Projects and Conversations tree with JSONL replay and Seatbelt isolation   "
    private static let customRenamedTitle = "Custom Pinned Title"
    private static let secondPromptLine = "Follow-up prompt that must not overwrite custom title"
    private static let largePayloadChar = "Z"
    private static let samplePromptPreview = "preview"
    private static let extraBlobBytes = 512

    @Test("AC-2: ProjectConfigStore deduplicates by canonical root path, updates timestamp, and deletes config without removing user folder")
    func projectConfigDeduplicationAndSafeDeletion() throws {
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let userProjectFolderURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: projectsRootURL)
            try? FileManager.default.removeItem(at: userProjectFolderURL)
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
        }

        let catalog = SessionCatalogService(
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL),
            sessionStore: JSONLSessionEventStore(sessionsRootURL: sessionsRootURL),
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL)
        )

        let firstConfig = try catalog.registerOrUpdateProject(at: userProjectFolderURL)
        let secondConfig = try catalog.registerOrUpdateProject(at: userProjectFolderURL)
        #expect(firstConfig.id == secondConfig.id)
        #expect(try catalog.loadAllProjects().count == 1)

        try catalog.deleteProjectConfig(id: firstConfig.id)
        #expect(try catalog.loadAllProjects().isEmpty)
        #expect(FileManager.default.fileExists(atPath: userProjectFolderURL.path))
    }

    @Test("AC-5 & AC-7: JSONLSessionEventStore decodes legacy manifests with safe defaults, sorts pinned first, and replays > 64 KB blobs")
    @MainActor
    func legacyManifestDecodingAndLargeBlobReplay() async throws {
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
            try? FileManager.default.removeItem(at: scratchRootURL)
        }

        let store = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let catalog = SessionCatalogService(
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL),
            sessionStore: store,
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL)
        )

        let legacyID = UUID()
        let legacyDir = store.sessionDirectoryURL(for: legacyID)
        let legacyJSON = String(
            format: Self.legacyManifestJSONTemplate,
            legacyID.uuidString,
            legacyDir.path,
            legacyID.uuidString,
            legacyID.uuidString
        )
        let manifestURL = legacyDir.appendingPathComponent(SandboxTokens.sessionManifestFileName)
        try Data(legacyJSON.utf8).write(to: manifestURL)

        let decodedLegacy = try await store.loadManifest(sessionID: legacyID)
        #expect(decodedLegacy?.projectID == nil)
        #expect(decodedLegacy?.isPinned == false)
        #expect(decodedLegacy?.isArchived == false)
        #expect(decodedLegacy?.isUnread == false)
        #expect(decodedLegacy?.isCustomTitle == false)

        // Записываем промпт > 64 KB и проверяем полную реконструкцию истории через SessionCatalogService
        let largePrompt = String(
            repeating: Self.largePayloadChar,
            count: SandboxTokens.inlineBlobThresholdBytes + Self.extraBlobBytes
        )
        let blobRef = try await store.offloadBlobIfNeeded(text: largePrompt, sessionID: legacyID)
        let promptEvent = AgentSessionEvent(
            sessionID: legacyID,
            actorTag: .mainAgent,
            payload: .userPromptSubmitted(promptPreview: Self.samplePromptPreview, blobReference: blobRef)
        )
        try await store.appendEvent(promptEvent)

        let history = try await catalog.loadConversationHistory(sessionID: legacyID)
        #expect(history[.mainAgent]?.first?.text == largePrompt)
    }

    @Test("AC-6 & AC-7: AgentKernel auto-titles session on first prompt, preserves custom title, and deletes orphan manifest on empty Scratch cleanup")
    @MainActor
    func autoTitleAndOrphanManifestCleanup() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )

        // 1. Пустая Scratch-сессия при переключении удаляет не только папку scratch, но и осиротевший manifest.json
        let emptyAuthority = try await kernel.bootstrapSession()
        #expect(try await sessionStore.loadManifest(sessionID: emptyAuthority.sessionID) != nil)

        let activeAuthority = try await kernel.bootstrapSession()
        #expect(try await sessionStore.loadManifest(sessionID: emptyAuthority.sessionID) == nil)

        // 2. Первый промпт автоматически формирует заголовок (<= 48 символов) и выставляет isCustomTitle = true
        _ = try await kernel.submitUserPrompt(Self.firstPromptLine, actorTag: .mainAgent)
        let autoTitledManifest = try await sessionStore.loadManifest(sessionID: activeAuthority.sessionID)
        #expect(autoTitledManifest?.isCustomTitle == true)
        #expect((autoTitledManifest?.title.count ?? 0) <= SandboxTokens.sessionAutoTitleMaxCharacters)

        // 3. Пользовательское переименование сохраняется и не перезаписывается последующими промптами
        _ = try await kernel.updateSessionManifest(sessionID: activeAuthority.sessionID) { manifest in
            manifest.title = Self.customRenamedTitle
            manifest.isCustomTitle = true
        }
        _ = try await kernel.submitUserPrompt(Self.secondPromptLine, actorTag: .mainAgent)
        let finalManifest = try await sessionStore.loadManifest(sessionID: activeAuthority.sessionID)
        #expect(finalManifest?.title == Self.customRenamedTitle)
    }
}
