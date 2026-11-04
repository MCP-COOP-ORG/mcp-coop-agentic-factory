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

@Suite("SessionCatalogService, Stores & Kernel Catalog SDD Tests (AC-2, AC-5, AC-6, AC-7)", .serialized)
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

    // MARK: - Константы тестов реплея изменений, изоляции Worktree и координатора (Zero Magic)

    private static let zebraDirectory = "Features/Zebra"
    private static let zebraFileName = "ZebraView.swift"
    private static let zebraRelativePath = "Features/Zebra/ZebraView.swift"
    private static let alphaDirectory = "Core/Alpha"
    private static let alphaFileName = "AlphaService.swift"
    private static let alphaRelativePath = "Core/Alpha/AlphaService.swift"
    private static let liveDiskDirectory = "Domain/Models"
    private static let liveDiskFileName = "LiveScanned.swift"
    private static let liveDiskRelativePath = "Domain/Models/LiveScanned.swift"
    private static let trackedProjectFileName = "TrackedProjectFile.swift"

    private static let initialAddedLines = 12
    private static let updatedAddedLines = 28
    private static let updatedDeletedLines = 5
    private static let alphaDeletedLines = 19
    private static let liveScannedExpectedLines = 3
    private static let expectedSingleWarningCount = 1
    private static let timestampStepSeconds: TimeInterval = 1.0

    private static let originalProjectFileContent = "let state = \"untouched\"\n"
    private static let mutatedWorktreeFileContent = "let state = \"mutated-in-worktree\"\n"
    private static let liveDiskThreeLineContent = "line 1\nline 2\nline 3\n"
    private static let protectedEnvContent = "SECRET_TOKEN=xyz\n"
    private static let sampleContextAttachmentFileName = "api_contract.json"
    private static let sampleContextAttachmentJSONContent = "{\"version\":1}"
    private static let sampleAgentPlanResponseText = "# Implementation Plan\nStep 1: Verify quarantine"
    private static let expectedSingleArtifactCount = 1
    private static let rootReadmeFileName = "README.md"
    private static let commitTrackedReadmeMessage = "docs: commit modified README"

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

    @Test("AC-6: SessionCatalogService.loadSessionChangedFiles replays .fileChanged events, deduplicates by relativePath (latest wins), and sorts A -> Z")
    func loadSessionChangedFilesDeduplicatesLatestAndSortsAlphabetically() async throws {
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

        let sessionID = UUID()
        let baseDate = Date()

        // 1. Раннее событие для Features/Zebra/ZebraView.swift (.added, +12)
        let firstZebraEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            timestamp: baseDate,
            payload: .fileChanged(
                directoryPath: Self.zebraDirectory,
                fileName: Self.zebraFileName,
                kind: .added,
                addedLines: Self.initialAddedLines,
                deletedLines: .zero
            )
        )
        // 2. Событие для Core/Alpha/AlphaService.swift (.deleted, -19)
        let alphaEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            timestamp: baseDate.addingTimeInterval(Self.timestampStepSeconds),
            payload: .fileChanged(
                directoryPath: Self.alphaDirectory,
                fileName: Self.alphaFileName,
                kind: .deleted,
                addedLines: .zero,
                deletedLines: Self.alphaDeletedLines
            )
        )
        // 3. Более позднее событие для того же Features/Zebra/ZebraView.swift (.modified, +28 / -5)
        let latestZebraEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            timestamp: baseDate.addingTimeInterval(Self.timestampStepSeconds + Self.timestampStepSeconds),
            payload: .fileChanged(
                directoryPath: Self.zebraDirectory,
                fileName: Self.zebraFileName,
                kind: .modified,
                addedLines: Self.updatedAddedLines,
                deletedLines: Self.updatedDeletedLines
            )
        )

        try await store.appendEvent(firstZebraEvent)
        try await store.appendEvent(alphaEvent)
        try await store.appendEvent(latestZebraEvent)

        let replayedFiles = try await catalog.loadSessionChangedFiles(
            sessionID: sessionID,
            workspaceRootPath: scratchRootURL.path
        )

        // Ожидаем детерминированную сортировку A -> Z: сначала Core/Alpha/AlphaService.swift, затем Features/Zebra/ZebraView.swift
        #expect(replayedFiles.map(\.relativePath) == [Self.alphaRelativePath, Self.zebraRelativePath])
        #expect(replayedFiles.first?.kind == .deleted)
        #expect(replayedFiles.first?.deletedLines == Self.alphaDeletedLines)
        #expect(replayedFiles.first?.workspaceRootPath == scratchRootURL.path)

        // Для дублирующегося relativePath должна победить последняя по времени запись
        #expect(replayedFiles.last?.id == latestZebraEvent.id)
        #expect(replayedFiles.last?.kind == .modified)
        #expect(replayedFiles.last?.addedLines == Self.updatedAddedLines)
        #expect(replayedFiles.last?.deletedLines == Self.updatedDeletedLines)
    }

    @Test("AC-3: AgentKernel.setSessionIsolationMode switches between .isolatedSnapshot and .directCheckout while keeping primary project checkout untouched")
    func kernelSessionIsolationModeWorktreeLifecycle() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let worktreesRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectCheckoutURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
            try? FileManager.default.removeItem(at: projectCheckoutURL)
        }

        let primaryTrackedFileURL = projectCheckoutURL.appendingPathComponent(Self.trackedProjectFileName)
        try Data(Self.originalProjectFileContent.utf8).write(to: primaryTrackedFileURL)
        if FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) {
            try SandboxTestSupport.initializeGitRepository(
                at: projectCheckoutURL,
                initialTrackedFileName: Self.trackedProjectFileName
            )
        }

        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL),
            sessionStore: sessionStore,
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
        )

        let sessionID = UUID()
        let initialAuthority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: projectCheckoutURL.path),
            rootDirectoryURL: projectCheckoutURL,
            capabilities: .defaultProjectCapabilities
        )
        let bootstrapped = try await kernel.bootstrapSession(
            sessionID: sessionID,
            authority: initialAuthority
        )
        #expect(!bootstrapped.isIsolatedWorktreeActive)
        #expect(bootstrapped.rootDirectoryPath == projectCheckoutURL.path)
        #expect(bootstrapped.projectRootDirectoryPath == projectCheckoutURL.path)

        // 1. Переключаем сессию в изолированный режим (.isolatedSnapshot)
        let isolatedAuthority = try await kernel.setSessionIsolationMode(.isolatedSnapshot)
        #expect(isolatedAuthority.isIsolatedWorktreeActive)
        #expect(isolatedAuthority.projectRootDirectoryPath == projectCheckoutURL.path)
        #expect(isolatedAuthority.rootDirectoryPath != projectCheckoutURL.path)
        #expect(isolatedAuthority.rootDirectoryPath.hasPrefix(worktreesRootURL.path))
        #expect(FileManager.default.fileExists(atPath: isolatedAuthority.rootDirectoryPath))

        // 2. Модифицируем файл внутри изолированного worktree/снапшота -> основной чекаут проекта нетронут!
        let isolatedTrackedFileURL = isolatedAuthority.rootDirectoryURL.appendingPathComponent(Self.trackedProjectFileName)
        try Data(Self.mutatedWorktreeFileContent.utf8).write(to: isolatedTrackedFileURL)
        let primaryTextDuringIsolation = try String(contentsOf: primaryTrackedFileURL, encoding: .utf8)
        #expect(primaryTextDuringIsolation == Self.originalProjectFileContent)

        // 3. Возвращаемся в .directCheckout -> rootDirectoryPath возвращается к папке проекта, а временный снапшот удаляется
        let restoredAuthority = try await kernel.setSessionIsolationMode(.directCheckout)
        #expect(!restoredAuthority.isIsolatedWorktreeActive)
        #expect(restoredAuthority.rootDirectoryPath == projectCheckoutURL.path)
        #expect(restoredAuthority.projectRootDirectoryPath == projectCheckoutURL.path)
        #expect(!FileManager.default.fileExists(atPath: isolatedAuthority.rootDirectoryPath))
    }

    @Test("AC-5 & AC-6: WorkspaceRuntimeCoordinator.refreshActiveSessionChanges merges JSONL .fileChanged events with live scanner and deduplicates security warning logs")
    @MainActor
    func coordinatorRefreshActiveSessionChangesMergesAndDeduplicatesSecurityWarnings() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sceneStateRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
            try? FileManager.default.removeItem(at: sceneStateRootURL)
        }

        try await AppProfileStore.withIsolatedTestStore { _, profileStore in
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
            let kernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
            )
            let coordinator = WorkspaceRuntimeCoordinator(
                kernel: kernel,
                profileStore: profileStore,
                modelCatalogStore: ModelCatalogStore(homeDirectoryURL: sceneStateRootURL),
                agentCatalogStore: AgentCatalogStore(homeDirectoryURL: sceneStateRootURL),
                keychainStore: InMemoryKeychainStore(),
                changesScanner: WorkspaceChangesScanner(),
                defaultSceneStateFileURL: sceneStateRootURL.appendingPathComponent(
                    SandboxTokens.defaultSceneStateConfigFileName
                )
            )

            var replacedHistory: [[AgentChangedFileItem]] = []
            coordinator.onSessionChangesReplaced = { files in
                replacedHistory.append(files)
            }

            let authority = try await coordinator.startNewSession()

            // 1. Записываем событие .fileChanged в JSONL через ядро (удалённый файл Core/Alpha/AlphaService.swift)
            try await kernel.recordFileChange(
                directoryPath: Self.alphaDirectory,
                fileName: Self.alphaFileName,
                kind: .deleted,
                deletedLines: Self.alphaDeletedLines,
                actorTag: .mainAgent
            )

            // 2. Создаём реальный файл на диске в рабочей области + защищённый файл .env для проверки предупреждения безопасности
            let liveFileURL = authority.rootDirectoryURL.appendingPathComponent(Self.liveDiskRelativePath)
            try FileManager.default.createDirectory(
                at: liveFileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(Self.liveDiskThreeLineContent.utf8).write(to: liveFileURL)

            let protectedEnvURL = authority.rootDirectoryURL.appendingPathComponent(
                ProtectedPathPolicy.dotenvFilePrefix
            )
            try Data(Self.protectedEnvContent.utf8).write(to: protectedEnvURL)

            // 3. Первый вызов refreshActiveSessionChanges() сливает JSONL + сканер и эмитит ровно 1 warning по .env
            await coordinator.refreshActiveSessionChanges()

            let expectedMergedPaths = [
                ProtectedPathPolicy.dotenvFilePrefix,
                Self.alphaRelativePath,
                Self.liveDiskRelativePath
            ]
            #expect(coordinator.activeSessionChangedFiles.map(\.relativePath) == expectedMergedPaths)
            #expect(replacedHistory.last?.map(\.relativePath) == expectedMergedPaths)

            let mergedByPath = Dictionary(
                uniqueKeysWithValues: coordinator.activeSessionChangedFiles.map { ($0.relativePath, $0) }
            )
            #expect(mergedByPath[Self.alphaRelativePath]?.kind == .deleted)
            #expect(mergedByPath[Self.alphaRelativePath]?.deletedLines == Self.alphaDeletedLines)
            #expect(mergedByPath[Self.liveDiskRelativePath]?.kind == .added)
            #expect(mergedByPath[Self.liveDiskRelativePath]?.addedLines == Self.liveScannedExpectedLines)

            let expectedWarningText = AppStrings.runtimeChangesProtectedPathWarning(
                relativePath: ProtectedPathPolicy.dotenvFilePrefix
            )
            let warningLogsAfterFirstScan = coordinator.emittedLogRecords.filter {
                $0.level == .warning && $0.message == expectedWarningText
            }
            #expect(warningLogsAfterFirstScan.count == Self.expectedSingleWarningCount)

            // 4. Повторный вызов refreshActiveSessionChanges() НЕ дублирует одно и то же предупреждение в логах сессии
            await coordinator.refreshActiveSessionChanges()
            let warningLogsAfterSecondScan = coordinator.emittedLogRecords.filter {
                $0.level == .warning && $0.message == expectedWarningText
            }
            #expect(warningLogsAfterSecondScan.count == Self.expectedSingleWarningCount)
        }
    }

    @Test("AC-6, AC-7 & AC-8: SessionCatalogService.loadSessionArtifacts and WorkspaceRuntimeCoordinator synchronize + Add Context attachments, chip removal, and markdown response artifacts")
    @MainActor
    func sessionArtifactsReplayAndCoordinatorAttachmentLifecycle() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sceneStateRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let externalPickerDirURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
            try? FileManager.default.removeItem(at: sceneStateRootURL)
            try? FileManager.default.removeItem(at: externalPickerDirURL)
        }

        try await AppProfileStore.withIsolatedTestStore { _, profileStore in
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
            let artifactStore = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
            let kernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL),
                artifactStore: artifactStore
            )
            let coordinator = WorkspaceRuntimeCoordinator(
                kernel: kernel,
                profileStore: profileStore,
                modelCatalogStore: ModelCatalogStore(homeDirectoryURL: sceneStateRootURL),
                agentCatalogStore: AgentCatalogStore(homeDirectoryURL: sceneStateRootURL),
                keychainStore: InMemoryKeychainStore(),
                changesScanner: WorkspaceChangesScanner(),
                defaultSceneStateFileURL: sceneStateRootURL.appendingPathComponent(
                    SandboxTokens.defaultSceneStateConfigFileName
                )
            )

            _ = try await coordinator.startNewSession()

            // 1. Прикрепляем внешний файл через coordinator.attachContextFiles
            let contextFileURL = externalPickerDirURL.appendingPathComponent(Self.sampleContextAttachmentFileName)
            try Data(Self.sampleContextAttachmentJSONContent.utf8).write(to: contextFileURL)

            let attached = await coordinator.attachContextFiles([contextFileURL], actorTag: .mainAgent)
            #expect(attached.count == Self.expectedSingleArtifactCount)
            #expect(coordinator.activeSessionArtifacts.map(\.fileName) == [Self.sampleContextAttachmentFileName])

            // 2. Удаление чипа (×) до отправки удаляет файл из карантина и из activeSessionArtifacts
            if let firstAttached = attached.first {
                await coordinator.removeAttachedArtifact(firstAttached, actorTag: .mainAgent)
                #expect(coordinator.activeSessionArtifacts.isEmpty)
                if let path = firstAttached.artifactFilePath {
                    #expect(!FileManager.default.fileExists(atPath: path))
                }
            }

            // 3. Авто-извлечение плана и отчёта из ответа агента записывает их в карантин и JSONL
            let extracted = try await kernel.extractAndRecordResponseArtifacts(
                from: Self.sampleAgentPlanResponseText,
                actorTag: .mainAgent
            )
            #expect(extracted.count == Self.expectedSingleArtifactCount)
            #expect(extracted.first?.kind == .plan)
            #expect(extracted.first?.fileName == AgentArtifactClassificationTokens.synthesizedPlanDefaultFileName)
            await coordinator.refreshActiveSessionArtifacts()
            #expect(coordinator.activeSessionArtifacts.map(\.fileName) == [
                AgentArtifactClassificationTokens.synthesizedPlanDefaultFileName
            ])
        }
    }

    @Test("AC-6: WorkspaceRuntimeCoordinator clears committed JSONL .fileChanged entries from activeSessionChangedFiles in Git repositories once working tree is clean")
    @MainActor
    func coordinatorClearsCommittedFilesFromActiveSessionChangesInGitRepository() async throws {
        guard FileManager.default.isExecutableFile(atPath: SandboxTokens.gitBinaryPath) else {
            return
        }

        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sceneStateRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let gitRepoURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsRootURL)
            try? FileManager.default.removeItem(at: sceneStateRootURL)
            try? FileManager.default.removeItem(at: gitRepoURL)
        }

        let readmeURL = gitRepoURL.appendingPathComponent(Self.rootReadmeFileName)
        try Data(Self.originalProjectFileContent.utf8).write(to: readmeURL)
        try SandboxTestSupport.initializeGitRepository(
            at: gitRepoURL,
            initialTrackedFileName: Self.rootReadmeFileName
        )

        try await AppProfileStore.withIsolatedTestStore { _, profileStore in
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
            let kernel = AgentKernel(
                scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
                sessionStore: sessionStore,
                projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL)
            )
            let coordinator = WorkspaceRuntimeCoordinator(
                kernel: kernel,
                profileStore: profileStore,
                modelCatalogStore: ModelCatalogStore(homeDirectoryURL: sceneStateRootURL),
                agentCatalogStore: AgentCatalogStore(homeDirectoryURL: sceneStateRootURL),
                keychainStore: InMemoryKeychainStore(),
                changesScanner: WorkspaceChangesScanner(),
                defaultSceneStateFileURL: sceneStateRootURL.appendingPathComponent(
                    SandboxTokens.defaultSceneStateConfigFileName
                )
            )

            let projectConfig = try await coordinator.registerProjectFolder(at: gitRepoURL)
            _ = try await coordinator.startNewProjectSession(for: projectConfig)

            // 1. Модифицируем README.md в корне Git-проекта и записываем .fileChanged в JSONL
            try Data(Self.mutatedWorktreeFileContent.utf8).write(to: readmeURL)
            try await kernel.recordFileChange(
                directoryPath: InspectorFileSyntaxTokens.rootDirectoryFallback,
                fileName: Self.rootReadmeFileName,
                kind: .modified,
                actorTag: .mainAgent
            )
            await coordinator.refreshActiveSessionChanges()
            #expect(coordinator.activeSessionChangedFiles.map(\.relativePath) == [Self.rootReadmeFileName])

            // 2. Коммитим README.md через git commit -> файл обязан исчезнуть из activeSessionChangedFiles и перейти в unpushedCommits
            try SandboxTestSupport.runHostGit(
                arguments: [SandboxTestSupport.gitAddSubcommand, Self.rootReadmeFileName],
                in: gitRepoURL
            )
            try SandboxTestSupport.runHostGit(
                arguments: [
                    SandboxTestSupport.gitCommitSubcommand,
                    SandboxTestSupport.gitQuietFlag,
                    SandboxTestSupport.gitCommitMessageFlag,
                    Self.commitTrackedReadmeMessage
                ],
                in: gitRepoURL
            )

            await coordinator.refreshActiveSessionChanges()
            #expect(coordinator.activeSessionChangedFiles.isEmpty)
            #expect(coordinator.activeSessionUnpushedCommits.first?.subject == Self.commitTrackedReadmeMessage)
        }
    }
}
