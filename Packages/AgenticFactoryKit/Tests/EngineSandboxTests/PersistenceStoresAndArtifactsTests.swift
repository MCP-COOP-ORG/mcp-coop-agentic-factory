// ABOUTME: EngineSandboxTests/PersistenceStoresAndArtifactsTests.swift
// ROLE: Модульные тесты Swift Testing для AppProfileStore, каталогов JSON, AgentEventBus, JSONL-журналов, блобов и карантина SessionArtifactStore.
// BOUNDARIES: Запрещены привязка к @MainActor, диалоги AppKit и запись в реальный пользовательский профиль ~/.mcp-coop.
// CONTEXT: Тестовый сьют EngineSandboxTests пакета AgenticFactoryKit.

import CommonFoundation
import Darwin
import Domain
import EngineSandbox
import Foundation
import Testing

@Suite("EngineSandbox Persistence Stores, JSONL Ledgers & Artifact Quarantine Tests")
struct PersistenceStoresAndArtifactsTests {
    private enum Fixtures {
        static let defaultsSuitePrefix = "com.mcpcoop.afkit.tests.profile"
        static let tempDirPrefix = "afkit-persistence-tests-"
        static let sampleDigestUpper = "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855"
        static let sessionTitle = "Modular Architecture Verification"
        static let sinkID = "afkit.test.kb.sink"
        static let extraBlobBytes = 1024
        static let permissionMask: mode_t = 0o777
        static let executableSourceMode = 0o755
        static let smallMaxAttachmentBytes = 64
        static let oversizedByteCount = 128
        static let pngHeaderBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Fixtures.tempDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. AppProfileStore (nonisolated, Sendable, MutexBox)

    @Test
    func `AppProfileStore persists all preferences thread-safely without @MainActor and resets to defaults`(
    ) async throws {
        let suiteName = "\(Fixtures.defaultsSuitePrefix).\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let store = AppProfileStore(userDefaults: isolatedDefaults)
        #expect(store.themeMode == .system)
        #expect(store.languageCode == .system)
        #expect(store.engineeringMode == .graph)
        #expect(store.contextGraphMode == .enabled)
        #expect(store.apiRateLimitMode == .unlimited)
        #expect(store.sandboxRoutingPolicy == .autoHybrid)
        #expect(store.autoCleanEmptyScratchSessions == AppProfileStore.defaultAutoCleanEmptyScratchSessions)
        #expect(store.lastActiveSessionID == nil)
        #expect(store.externalIDE == nil)

        let sessionID = UUID()
        let cursorIDE = ExternalIDESelection(knownIDE: .cursor)
        store.themeMode = .dark
        store.languageCode = .russian
        store.engineeringMode = .loop
        store.contextGraphMode = .disabled
        store.apiRateLimitMode = .rateLimited
        store.sandboxRoutingPolicy = .preferMicroVM
        store.lastActiveSessionID = sessionID
        store.autoCleanEmptyScratchSessions = false
        store.externalIDE = cursorIDE
        store.trustHookDigest(Fixtures.sampleDigestUpper)

        await withTaskGroup(of: Void.self) { group in
            for idx in 0 ..< 8 {
                group.addTask {
                    store.trustHookDigest("digest-\(idx)")
                }
            }
        }

        let reloaded = AppProfileStore(userDefaults: isolatedDefaults)
        #expect(reloaded.themeMode == .dark)
        #expect(reloaded.themeType == .dark)
        #expect(reloaded.languageCode == .russian)
        #expect(reloaded.language == .russian)
        #expect(reloaded.engineeringMode == .loop)
        #expect(reloaded.contextGraphMode == .disabled)
        #expect(reloaded.apiRateLimitMode == .rateLimited)
        #expect(reloaded.sandboxRoutingPolicy == .preferMicroVM)
        #expect(reloaded.lastActiveSessionID == sessionID)
        #expect(!reloaded.autoCleanEmptyScratchSessions)
        #expect(reloaded.externalIDE == cursorIDE)
        #expect(reloaded.isHookDigestTrusted(Fixtures.sampleDigestUpper))
        #expect(reloaded.trustedHookDigests.count == 9)

        reloaded.resetToDefaults()
        #expect(reloaded.themeMode == .system)
        #expect(reloaded.languageCode == .system)
        #expect(reloaded.engineeringMode == .graph)
        #expect(reloaded.trustedHookDigests.isEmpty)
        #expect(reloaded.lastActiveSessionID == nil)
        #expect(reloaded.externalIDE == nil)
    }

    @Test
    func `AppProfileStore persists and resets light and dark theme variants`() throws {
        let suiteName = "\(Fixtures.defaultsSuitePrefix).themeVariants.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let store = AppProfileStore(userDefaults: isolatedDefaults)
        #expect(store.lightThemeVariant == .classic)
        #expect(store.darkThemeVariant == .warmGraphite)

        store.lightThemeVariant = .parchment
        store.darkThemeVariant = .blueprint

        let reloaded = AppProfileStore(userDefaults: isolatedDefaults)
        #expect(reloaded.lightThemeVariant == .parchment)
        #expect(reloaded.darkThemeVariant == .blueprint)

        reloaded.resetToDefaults()
        #expect(reloaded.lightThemeVariant == .classic)
        #expect(reloaded.darkThemeVariant == .warmGraphite)
    }

    // MARK: - 2. AgentCatalogStore, ModelCatalogStore, ProjectConfigStore

    @Test
    func `AgentCatalogStore, ModelCatalogStore, and ProjectConfigStore persist JSON with 0o700 directory permissions`(
    ) throws {
        let tempHomeURL = try Self.makeTempDir()
        let workspaceDirURL = try Self.makeTempDir()
        defer {
            try? FileManager.default.removeItem(at: tempHomeURL)
            try? FileManager.default.removeItem(at: workspaceDirURL)
        }

        let agentStore = AgentCatalogStore(homeDirectoryURL: tempHomeURL)
        var agentConfig = try agentStore.loadCatalogConfiguration()
        #expect(agentConfig.manifest(for: .defaultRoot) != nil)
        var customCoordinator = try #require(agentConfig.manifest(for: .defaultRoot))
        customCoordinator.systemPrompt = "Custom Coordinator Prompt"
        agentConfig.upsertAgent(customCoordinator)
        try agentStore.saveCatalogConfiguration(agentConfig)

        let reloadedAgents = try agentStore.loadCatalogConfiguration()
        #expect(reloadedAgents.manifest(for: .defaultRoot)?.systemPrompt == "Custom Coordinator Prompt")
        #expect(reloadedAgents.manifest(for: .defaultRoot)?.isCustomSystemPrompt == true)

        let modelStore = ModelCatalogStore(homeDirectoryURL: tempHomeURL)
        let fixedTimestamp = Date(timeIntervalSince1970: 1_763_134_500)
        let sampleModel = LLMModelDescriptor(
            title: "Claude Sonnet 4.5",
            provider: "Anthropic",
            modelIdentifier: "claude-sonnet-4-5",
            createdAt: fixedTimestamp,
            updatedAt: fixedTimestamp
        )
        let modelConfig = LLMModelCatalogConfiguration(models: [sampleModel])
        try modelStore.saveCatalogConfiguration(modelConfig)
        let reloadedModels = try modelStore.loadCatalogConfiguration()
        #expect(reloadedModels.models == [sampleModel])

        let projectsRoot = SandboxTokens.projectsConfigRootURL(homeDirectoryURL: tempHomeURL)
        let projectStore = ProjectConfigStore(projectsRootURL: projectsRoot)
        let projectConfig = ProjectResourceConfig(
            name: "AgenticFactoryKit",
            rootDirectoryURL: workspaceDirURL
        )
        try projectStore.saveProjectConfig(projectConfig)

        var dirStat = Darwin.stat()
        #expect(unsafe Darwin.lstat(projectsRoot.path, &dirStat) == 0)
        #expect((dirStat.st_mode & Fixtures.permissionMask) == mode_t(SandboxTokens.ownerOnlyDirectoryPermissions))

        let matched = try projectStore.findProjectConfig(matchingRootPath: workspaceDirURL.path)
        #expect(matched?.id == projectConfig.id)
        try projectStore.deleteProjectConfig(id: projectConfig.id)
        #expect(try projectStore.loadProjectConfig(id: projectConfig.id) == nil)
    }

    // MARK: - 3. JSONLSessionEventStore, SessionBlobStore & AgentEventBus

    @Test
    func `JSONLSessionEventStore isolates per-agent JSONL files, offloads >64KB blobs with SHA-256 tamper check, and truncates Undo events`(
    ) async throws {
        let sessionsRootURL = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: sessionsRootURL) }

        let store = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: sessionsRootURL
        )
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: Fixtures.sessionTitle,
            authority: authority
        )
        try await store.saveManifest(manifest)
        #expect(try await store.loadManifest(sessionID: sessionID)?.title == Fixtures.sessionTitle)

        let largeText = String(repeating: "X", count: SandboxTokens.inlineBlobThresholdBytes + Fixtures.extraBlobBytes)
        let blobRef = try #require(try await store.offloadBlobIfNeeded(text: largeText, sessionID: sessionID))
        #expect(try await store.loadBlobText(reference: blobRef, sessionID: sessionID) == largeText)

        let firstEvent = try await verifyEventStoreMutationAndTruncation(
            store: store,
            sessionID: sessionID,
            blobRef: blobRef
        )

        // Проверка детекции подмены .blob файла
        let sessionDir = store.sessionDirectoryURL(for: sessionID)
        let blobFileURL = try store.blobStore.blobFileURL(for: blobRef.sha256Hex, sessionDirectoryURL: sessionDir)
        try Data("TAMPERED_BLOB".utf8).write(to: blobFileURL, options: .atomic)
        await #expect(throws: SessionBlobStoreError.self) {
            _ = try await store.loadBlobText(reference: blobRef, sessionID: sessionID)
        }

        // Проверка шины AgentEventBus поверх MutexBox
        let bus = AgentEventBus()
        let capturedIDs = MutexBox<[UUID]>([])
        bus.registerKnowledgeBaseSink(KnowledgeBaseIndexingSink(id: Fixtures.sinkID) { event in
            capturedIDs.withLock { $0.append(event.id) }
        })
        #expect(bus.registeredSinkIDs == [Fixtures.sinkID])

        let stream = bus.subscribe()
        #expect(bus.activeSubscriberCount == 1)
        await bus.publish(firstEvent)

        var iterator = stream.makeAsyncIterator()
        let received = await iterator.next()
        #expect(received?.id == firstEvent.id)
        #expect(capturedIDs.value == [firstEvent.id])

        bus.unregisterKnowledgeBaseSink(id: Fixtures.sinkID)
        #expect(bus.registeredSinkIDs.isEmpty)
    }

    // MARK: - 4. JSONLTelemetryStore

    @Test
    func `JSONLTelemetryStore performs 0o600 dual-write to session and global ledger and supports Undo truncation`(
    ) async throws {
        let tempRoot = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sessionsURL = tempRoot.appendingPathComponent("sessions", isDirectory: true)
        let telemetryURL = tempRoot.appendingPathComponent("telemetry", isDirectory: true)
        let store = JSONLTelemetryStore(sessionsRootURL: sessionsURL, telemetryRootURL: telemetryURL)

        let sessionID = UUID()
        let otherSessionID = UUID()
        let turn1ID = UUID()
        let turn2ID = UUID()

        func makeRecord(sid: UUID, tid: UUID, turnIdx: Int) -> AgentTelemetryStepRecord {
            AgentTelemetryStepRecord(
                projectName: "AgenticFactory",
                sessionID: sid,
                turnID: tid,
                turnIndex: turnIdx,
                promptPreview: "Telemetry test",
                stepIndex: 1,
                agentActor: .defaultRoot,
                engineeringMode: .graph,
                moduleKind: .thinking,
                providerKind: "Anthropic",
                modelID: "claude-sonnet-4-5",
                modelDisplayName: "Claude Sonnet 4.5",
                usage: LLMTokenUsage(inputTokens: 1000, outputTokens: 250, cacheReadInputTokens: 600),
                systemPromptTokens: 400,
                declaredToolCount: 5,
                toolCallsEmittedCount: 1,
                ttftMilliseconds: 150,
                durationMilliseconds: 800,
                finishStatus: .completed
            )
        }

        let r1 = makeRecord(sid: sessionID, tid: turn1ID, turnIdx: 1)
        let r2 = makeRecord(sid: sessionID, tid: turn2ID, turnIdx: 2)
        let rOther = makeRecord(sid: otherSessionID, tid: UUID(), turnIdx: 1)

        try await store.appendStepRecord(r1)
        try await store.appendStepRecord(r2)
        try await store.appendStepRecord(rOther)

        let sessionFileURL = store.sessionTelemetryFileURL(for: sessionID, agentActor: .defaultRoot)
        var fileStat = Darwin.stat()
        #expect(unsafe Darwin.lstat(sessionFileURL.path, &fileStat) == 0)
        #expect((fileStat.st_mode & Fixtures.permissionMask) == mode_t(SandboxTokens.ownerOnlyFilePermissions))

        try await store.truncateStepRecords(sessionID: sessionID, agentActor: .defaultRoot, removingTurnIDs: [turn2ID])
        let remaining = try await store.loadStepRecords(sessionID: sessionID, agentActor: .defaultRoot)
        #expect(remaining.map(\.id) == [r1.id])

        let ledgerText = try String(decoding: Data(contentsOf: store.globalTelemetryLedgerFileURL()), as: UTF8.self)
        #expect(ledgerText.contains(r1.id.uuidString))
        #expect(!ledgerText.contains(r2.id.uuidString))
        #expect(ledgerText.contains(rOther.id.uuidString))
    }

    // MARK: - 5. SessionArtifactStore + PromptAttachments

    @Test
    func `SessionArtifactStore enforces 0o700/0o600 quarantine, rejects symlinks/secrets/oversized files, extracts plans, and builds prompt context`(
    ) throws {
        let sessionsRootURL = try Self.makeTempDir()
        let externalDirURL = try Self.makeTempDir()
        defer {
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: externalDirURL)
        }

        let schemaURL = externalDirURL.appendingPathComponent("schema.json")
        try Data("{\"v\":1}\n".utf8).write(to: schemaURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: Fixtures.executableSourceMode],
            ofItemAtPath: schemaURL.path
        )

        let imageURL = externalDirURL.appendingPathComponent("diagram.png")
        try Data(Fixtures.pngHeaderBytes).write(to: imageURL)

        let store = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
        let sessionID = UUID()
        let ingest = store.ingestExternalFiles([schemaURL, imageURL], sessionID: sessionID, actorTag: .defaultRoot)
        #expect(ingest.securityWarnings.isEmpty)
        #expect(ingest.acceptedArtifacts.map(\.kind) == [.image, .attachment])

        for item in ingest.acceptedArtifacts {
            let path = try #require(item.artifactFilePath)
            var fStat = Darwin.stat()
            #expect(unsafe Darwin.lstat(path, &fStat) == 0)
            #expect((fStat.st_mode & Fixtures.permissionMask) == mode_t(SandboxTokens.ownerOnlyFilePermissions))
        }

        // Проверка отклонения симлинков, секретов и превышения размера
        try verifyBlockedIngestArtifacts(
            sessionsRootURL: sessionsRootURL,
            externalDirURL: externalDirURL,
            schemaURL: schemaURL
        )

        // Извлечение планов/отчётов из Markdown ответа и сборка промпт-контекста
        let extracted = store.extractAndStoreResponseArtifacts(
            from: "# Implementation Plan\n1. Slice 2.2a\n\n## Walkthrough\nAll green.",
            sessionID: sessionID,
            actorTag: .defaultRoot
        )
        #expect(extracted.map(\.kind) == [.plan, .walkthrough])

        let supplement = store.buildPromptContextSupplement(for: ingest.acceptedArtifacts)
        #expect(supplement.contains("schema.json"))
        #expect(supplement.contains("diagram.png"))
        let images = store.loadImageAttachments(for: ingest.acceptedArtifacts)
        #expect(images.count == 1)
        #expect(images.first?.mimeType == SessionArtifactPromptSyntaxTokens.mimeTypePNG)

        #expect(store.removeArtifact(fileName: "schema.json", kind: .attachment, sessionID: sessionID))
    }

    private func verifyEventStoreMutationAndTruncation(
        store: JSONLSessionEventStore,
        sessionID: UUID,
        blobRef: SessionBlobReference
    ) async throws -> AgentSessionEvent {
        let firstEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .userPromptSubmitted(promptPreview: "Step 1", blobReference: blobRef)
        )
        let secondEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            payload: .agentResponseEmitted(responsePreview: "Initial answer", blobReference: nil)
        )
        let subAgentTag = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let subAgentEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: subAgentTag,
            payload: .logEmitted(record: AgentRuntimeLogRecord(
                level: .info,
                actorTag: subAgentTag,
                message: "Explorer started"
            ))
        )

        try await store.appendEvent(firstEvent)
        try await store.appendEvent(secondEvent)
        try await store.appendEvent(subAgentEvent)

        let updatedSecond = AgentSessionEvent(
            id: secondEvent.id,
            sessionID: sessionID,
            actorTag: .defaultRoot,
            timestamp: secondEvent.timestamp,
            payload: .agentResponseEmitted(responsePreview: "Updated answer", blobReference: nil)
        )
        try await store.upsertEvent(updatedSecond)

        #expect(try await store.loadEvents(sessionID: sessionID, actorTag: .defaultRoot).count == 2)
        #expect(try await store.loadEvents(sessionID: sessionID, actorTag: subAgentTag).count == 1)

        let removed = try await store.truncateEventsFrom(
            eventID: secondEvent.id,
            sessionID: sessionID,
            actorTag: .defaultRoot
        )
        #expect(removed.count == 1)
        #expect(try await store.loadEvents(sessionID: sessionID, actorTag: .defaultRoot).count == 1)
        return firstEvent
    }

    private func verifyBlockedIngestArtifacts(
        sessionsRootURL: URL,
        externalDirURL: URL,
        schemaURL: URL
    ) throws {
        let symlinkURL = externalDirURL.appendingPathComponent("escape.json")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: schemaURL)
        let dotenvURL = externalDirURL.appendingPathComponent(".env.local")
        try Data("SECRET=1".utf8).write(to: dotenvURL)
        let pemURL = externalDirURL.appendingPathComponent("cert.pem")
        try Data("PRIVATE KEY".utf8).write(to: pemURL)
        let oversizedURL = externalDirURL.appendingPathComponent("big.bin")
        try Data(repeating: 0x42, count: Fixtures.oversizedByteCount).write(to: oversizedURL)

        let cappedStore = SessionArtifactStore(
            sessionsRootURL: sessionsRootURL,
            maxAttachmentBytes: Fixtures.smallMaxAttachmentBytes
        )
        let blockedResult = cappedStore.ingestExternalFiles(
            [symlinkURL, dotenvURL, pemURL, oversizedURL],
            sessionID: UUID(),
            actorTag: .defaultRoot
        )
        #expect(blockedResult.acceptedArtifacts.isEmpty)
        #expect(blockedResult.securityWarnings.count == 4)
    }

    @Test
    func `SessionBlobStore rejects invalid sha256Hex digests and enforces 0o600 after atomic writes`() throws {
        let rootURL = try Self.makeTempDir()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let blobStore = SessionBlobStore(thresholdBytes: 4)
        #expect(throws: SessionBlobStoreError.invalidDigestFormat(sha256Hex: "../escape")) {
            _ = try blobStore.blobFileURL(for: "../escape", sessionDirectoryURL: rootURL)
        }
        let nonHex = String(repeating: "g", count: 64)
        #expect(throws: SessionBlobStoreError.invalidDigestFormat(sha256Hex: nonHex)) {
            _ = try blobStore.blobFileURL(for: nonHex, sessionDirectoryURL: rootURL)
        }

        let offloaded = try #require(try blobStore.offloadIfNeeded(
            text: "payload-exceeding-threshold",
            sessionDirectoryURL: rootURL
        ))
        let blobURL = try blobStore.blobFileURL(for: offloaded.sha256Hex, sessionDirectoryURL: rootURL)
        var blobStat = Darwin.stat()
        #expect(unsafe Darwin.lstat(blobURL.path, &blobStat) == 0)
        #expect((blobStat.st_mode & Fixtures.permissionMask) == mode_t(SandboxTokens.ownerOnlyFilePermissions))

        let projectStore = ProjectConfigStore(projectsRootURL: rootURL.appendingPathComponent(
            "projects",
            isDirectory: true
        ))
        let project = ProjectResourceConfig(name: "PermCheck", rootDirectoryURL: rootURL)
        try projectStore.saveProjectConfig(project)
        let projectFile = rootURL
            .appendingPathComponent("projects", isDirectory: true)
            .appendingPathComponent("\(project.id.uuidString).json")
        var projectStat = Darwin.stat()
        #expect(unsafe Darwin.lstat(projectFile.path, &projectStat) == 0)
        #expect((projectStat.st_mode & Fixtures.permissionMask) == mode_t(SandboxTokens.ownerOnlyFilePermissions))
    }
}
