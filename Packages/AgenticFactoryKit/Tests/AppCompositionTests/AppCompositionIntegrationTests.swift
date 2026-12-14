// ABOUTME: AppCompositionTests/AppCompositionIntegrationTests.swift
// ROLE: Интеграционные тесты боевых гексагональных адаптеров AppComposition во временной песочнице без ~/.mcp-coop.
// BOUNDARIES: Запрещены обращения к реальному домашнему каталогу пользователя, системному Keychain и сетевым API.
// CONTEXT: Тестовый сьют AppCompositionTests пакета AgenticFactoryKit.

@testable import AppComposition
import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState
import Synchronization
import Testing

/// Потокобезопасный тестовый двойник `Keychain` в памяти для изоляции интеграционных проверок.
private final class TestKeychainVault: LLMKeychainStoring, MCPKeychainStoring, Sendable {
    private struct Storage {
        var llmKeysByModelID: [UUID: String] = [:]
        var mcpSecretsByCompositeKey: [String: String] = [:]
    }

    private enum KeyTokens {
        static let separator = ":"
    }

    private let storage = Mutex(Storage())

    nonisolated init() {}

    nonisolated func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {
        storage.withLock { $0.llmKeysByModelID[modelID] = apiKey }
    }

    nonisolated func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        storage.withLock { $0.llmKeysByModelID[modelID] }
    }

    nonisolated func deleteAPIKey(forModelID modelID: UUID) throws {
        _ = storage.withLock { $0.llmKeysByModelID.removeValue(forKey: modelID) }
    }

    nonisolated func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        let composite = serverID + KeyTokens.separator + keyName
        storage.withLock { $0.mcpSecretsByCompositeKey[composite] = secretValue }
    }

    nonisolated func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        let composite = serverID + KeyTokens.separator + keyName
        return storage.withLock { $0.mcpSecretsByCompositeKey[composite] }
    }

    nonisolated func deleteServerSecret(serverID: String, keyName: String) throws {
        let composite = serverID + KeyTokens.separator + keyName
        _ = storage.withLock { $0.mcpSecretsByCompositeKey.removeValue(forKey: composite) }
    }
}

/// Изолированная временная среда для каждого интеграционного теста `AppComposition`.
private struct IsolatedCompositionHarness {
    private enum HarnessTokens {
        static let tempFolderPrefix = "af-appcomposition-tests-"
        static let defaultsSuitePrefix = "ai.mcpcoop.tests.appcomposition."
    }

    let rootURL: URL
    let defaultsSuiteName: String
    let userDefaults: UserDefaults
    let keychain: TestKeychainVault

    init() throws {
        let uniqueID = UUID().uuidString
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(HarnessTokens.tempFolderPrefix + uniqueID, isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let suiteName = HarnessTokens.defaultsSuitePrefix + uniqueID
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            throw CocoaError(.fileWriteUnknown)
        }
        defaults.removePersistentDomain(forName: suiteName)

        self.rootURL = rootURL
        self.defaultsSuiteName = suiteName
        self.userDefaults = defaults
        self.keychain = TestKeychainVault()
    }

    func makeContainer() -> AppEnvironmentContainer {
        AppEnvironmentContainer(
            profileRootURL: rootURL,
            userDefaults: userDefaults,
            llmKeychainStore: keychain,
            mcpKeychainStore: keychain,
            environmentOverride: [:]
        )
    }

    func tearDown() {
        userDefaults.removePersistentDomain(forName: defaultsSuiteName)
        try? FileManager.default.removeItem(at: rootURL)
    }
}

@Suite("AppComposition Hexagonal Adapters Integration")
struct AppCompositionIntegrationTests {
    private enum TestTokens {
        static let sampleLogMessage = "Live event bus routed runtime log to DiagnosticsStore"
        static let postShutdownLogMessage = "Post-shutdown log must not arrive"
        static let sampleModelTitle = "Test Sonnet 4.5"
        static let sampleModelIdentifier = "anthropic/claude-sonnet-4.5-test"
        static let sampleAPIKey = "sk-test-isolated-key-9912"
        static let sampleProjectFolderName = "SampleSwiftProject"
        static let renamedSessionTitle = "Promoted Architecture Session"
        static let pollIntervalMilliseconds = 10
        static let maxPollAttempts = 80
    }

    @Test
    func `Bootstraps isolated profile hierarchy without touching user home directory`() async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let container = harness.makeContainer()
        #expect(!container.isBootstrapped)

        await container.bootstrap()
        #expect(container.isBootstrapped)

        let expectedProfileDir = harness.rootURL
            .appendingPathComponent(SandboxTokens.userProfileRootFolderName, isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: expectedProfileDir.path))
        #expect(container.services.homeDirectoryURL.standardizedFileURL == harness.rootURL.standardizedFileURL)
        #expect(container.workbench.projects.projects.isEmpty)
        #expect(container.workbench.projects.sessions.isEmpty)
        #expect(!container.workbench.promptComposer.slashCatalog.isEmpty)
        #expect(!container.workbench.orchestration.agentCatalog.agents.isEmpty)

        await container.shutdown()
        #expect(!container.isBootstrapped)
    }

    @Test
    func `Creates live scratch session on disk, syncs active stores, and restores on relaunch`() async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let firstContainer = harness.makeContainer()
        await firstContainer.bootstrap()
        await firstContainer.workbench.settings.setAutoCleanScratch(false)

        let created = try #require(await firstContainer.workbench.projects.createScratchSession())
        #expect(firstContainer.workbench.projects.selectedSessionID == created.sessionID)
        #expect(firstContainer.services.profileStore.lastActiveSessionID == created.sessionID)

        let sessionReady = await waitUntil {
            firstContainer.workbench.chatSession.activeManifest?.sessionID == created.sessionID
                && firstContainer.workbench.orchestration.activeSessionID == created.sessionID
        }
        #expect(sessionReady)

        let manifestOnDisk = try await firstContainer.services.sessionEventStore.loadManifest(
            sessionID: created.sessionID
        )
        #expect(manifestOnDisk?.sessionID == created.sessionID)
        #expect(FileManager.default.fileExists(atPath: created.authority.rootDirectoryURL.path))

        await firstContainer.shutdown()

        let secondContainer = harness.makeContainer()
        await secondContainer.bootstrap()

        #expect(secondContainer.workbench.projects.selectedSessionID == nil)
        #expect(secondContainer.workbench.projects.sessions.contains(where: { $0.sessionID == created.sessionID }))
        #expect(secondContainer.workbench.chatSession.activeManifest == nil)

        secondContainer.workbench.projects.selectSession(created.sessionID)
        await secondContainer.waitForPendingSessionHydration()
        #expect(secondContainer.workbench.chatSession.activeManifest?.sessionID == created.sessionID)
        #expect(secondContainer.workbench.diagnostics.activeSessionID == created.sessionID)

        await secondContainer.shutdown()
    }

    @Test
    func `Propagates live AgentEventBus events from AgentKernel to DiagnosticsStore and OrchestrationStore`(
    ) async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let container = harness.makeContainer()
        await container.bootstrap()

        let session = try #require(await container.workbench.projects.createScratchSession())
        await container.eventBinder.reloadSessionNow(session.sessionID)

        try await container.services.kernel.emitRuntimeLog(
            sessionID: session.sessionID,
            level: .info,
            actorTag: .defaultRoot,
            message: TestTokens.sampleLogMessage
        )
        let subagentTag = AgentInstanceID(roleSlug: "explorer")
        _ = try await container.services.kernel.recordSubagentLifecycleTransition(
            sessionID: session.sessionID,
            actorTag: subagentTag,
            state: .working
        )

        let propagated = await waitUntil {
            let hasLog = container.workbench.diagnostics.logs.contains {
                $0.message == TestTokens.sampleLogMessage && $0.actorTag == .defaultRoot
            }
            let isWorking = container.workbench.orchestration.lifecycleState(for: subagentTag) == .working
            return hasLog && isWorking
        }
        #expect(propagated)

        await container.shutdown()

        let postShutdownEvent = AgentSessionEvent(
            sessionID: session.sessionID,
            actorTag: .defaultRoot,
            payload: .logEmitted(
                record: AgentRuntimeLogRecord(
                    level: .warning,
                    actorTag: .defaultRoot,
                    message: TestTokens.postShutdownLogMessage
                )
            )
        )
        await container.services.eventBus.publish(postShutdownEvent)
        try await Task.sleep(for: .milliseconds(30))
        #expect(!container.workbench.diagnostics.logs.contains {
            $0.message == TestTokens.postShutdownLogMessage
        })
    }

    @Test
    func `Synchronizes SettingsStore language with LanguageManager and persists models and API keys`() async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let container = harness.makeContainer()
        await container.bootstrap()

        await container.workbench.settings.setLanguageCode(.english)
        #expect(container.languageManager.currentLanguage == .english)
        #expect(container.languageManager.resolvedLanguageCode == AppLanguageCode.english.rawValue)
        let englishTitle = AppStrings.centerMainTabTitle(.chat, manager: container.languageManager)

        await container.workbench.settings.setLanguageCode(.russian)
        #expect(container.languageManager.currentLanguage == .russian)
        #expect(container.languageManager.resolvedLanguageCode == AppLanguageCode.russian.rawValue)
        let russianTitle = AppStrings.centerMainTabTitle(.chat, manager: container.languageManager)
        #expect(russianTitle != englishTitle)

        let customModel = LLMModelDescriptor(
            title: TestTokens.sampleModelTitle,
            provider: LLMProviderPreset.openRouter.rawValue,
            modelIdentifier: TestTokens.sampleModelIdentifier,
            recommendedTag: .thinking,
            isDefault: true
        )
        await container.workbench.settings.upsertModel(customModel, apiKey: TestTokens.sampleAPIKey)

        #expect(container.workbench.settings.models.contains { $0.id == customModel.id })
        #expect(container.workbench.settings.configuredAPIKeyModelIDs.contains(customModel.id))
        #expect(try harness.keychain.loadAPIKey(forModelID: customModel.id) == TestTokens.sampleAPIKey)
        #expect(FileManager.default.fileExists(atPath: container.services.modelCatalogStore.configFileURL.path))

        let session = try #require(await container.workbench.projects.createScratchSession())
        container.workbench.projects.selectSession(session.sessionID)
        await container.waitForPendingSessionHydration()

        await container.workbench.orchestration.assignModelToSlot(
            modelID: customModel.id,
            slot: .thinking,
            for: .defaultRoot
        )
        let persistedManifest = try await container.services.sessionEventStore
            .loadManifest(sessionID: session.sessionID)
        let savedSessionThinkingChain = persistedManifest?.workspaceSnapshot?
            .moduleChainsByAgent?[AgentActorTag.defaultRoot.code]?[AgentModelModuleKind.thinking.rawValue]
        #expect(savedSessionThinkingChain == [customModel.id])
        let persistedCatalog = try container.services.modelCatalogStore.loadCatalogConfiguration()
        #expect(persistedCatalog.moduleChainsByAgent.isEmpty)

        await container.shutdown()
    }

    @Test
    func `Registers project folder and promotes scratch session to project mode`() async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let projectDir = harness.rootURL
            .appendingPathComponent(TestTokens.sampleProjectFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)

        let container = harness.makeContainer()
        await container.bootstrap()

        await container.workbench.projects.addProject(at: projectDir)
        let registeredProject = try #require(container.workbench.projects.projects.first)
        #expect(registeredProject.name == TestTokens.sampleProjectFolderName)

        let scratch = try #require(await container.workbench.projects.createScratchSession())
        await container.workbench.projects.renameSession(
            id: scratch.sessionID,
            newTitle: TestTokens.renamedSessionTitle
        )
        await container.workbench.projects.promoteScratchToProject(
            sessionID: scratch.sessionID,
            projectID: registeredProject.id
        )

        let updatedSession = try #require(container.workbench.projects.selectedSession)
        #expect(updatedSession.title == TestTokens.renamedSessionTitle)
        #expect(updatedSession.projectID == registeredProject.id)

        await container.shutdown()
    }

    @Test
    func `Progressive non-blocking bootstrap immediately restores sidebar selection and hydrates session in background`(
    ) async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let firstContainer = harness.makeContainer()
        await firstContainer.bootstrap()
        await firstContainer.workbench.settings.setThemeMode(.dark)
        await firstContainer.workbench.settings.setLanguageCode(.russian)
        await firstContainer.workbench.settings.setAutoCleanScratch(false)
        let savedSession = try #require(await firstContainer.workbench.projects.createScratchSession())
        await firstContainer.eventBinder.waitForPendingSessionReload()
        await firstContainer.shutdown()

        let relaunched = harness.makeContainer()
        #expect(relaunched.workbench.settings.themeMode == .dark)
        #expect(relaunched.workbench.settings.languageCode == .russian)

        await relaunched.bootstrap(awaitSessionHydration: false)
        #expect(relaunched.isBootstrapped)
        #expect(relaunched.workbench.projects.selectedSessionID == nil)
        #expect(relaunched.workbench.projects.sessions.contains(where: { $0.sessionID == savedSession.sessionID }))

        await relaunched.waitForPendingSessionHydration()
        #expect(relaunched.workbench.chatSession.activeManifest == nil)
        #expect(!relaunched.workbench.promptComposer.slashCatalog.isEmpty)

        relaunched.workbench.projects.selectSession(savedSession.sessionID)
        await relaunched.waitForPendingSessionHydration()
        #expect(relaunched.workbench.chatSession.activeManifest?.sessionID == savedSession.sessionID)
        #expect(relaunched.workbench.orchestration.activeSessionID == savedSession.sessionID)
        #expect(relaunched.workbench.diagnostics.activeSessionID == savedSession.sessionID)

        await relaunched.shutdown()
    }

    @Test
    func `LiveProjectsAndSettingsPorts persists project allowedNetworkDomains and honors autoCleanEmptyScratch`(
    ) async throws {
        let harness = try IsolatedCompositionHarness()
        defer { harness.tearDown() }

        let projectDir = harness.rootURL.appendingPathComponent("workspace-proj", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)

        let container = harness.makeContainer()
        await container.bootstrap()

        await container.workbench.projects.addProject(at: projectDir)
        let project = try #require(container.workbench.projects.projects.first)

        await container.workbench.projects.addAllowedNetworkDomain("api.anthropic.com", projectID: project.id)
        #expect(
            container.workbench.projects.projects.first(where: { $0.id == project.id })?.allowedNetworkDomains
                == ["api.anthropic.com"]
        )

        await container.workbench.projects.removeAllowedNetworkDomain("api.anthropic.com", projectID: project.id)
        #expect(
            container.workbench.projects.projects.first(where: { $0.id == project.id })?.allowedNetworkDomains.isEmpty
                == true
        )

        await container.workbench.settings.setAutoCleanScratch(true)
        let firstScratch = try #require(await container.workbench.projects.createScratchSession())
        let reusedScratch = try #require(await container.workbench.projects.createScratchSession())
        #expect(firstScratch.sessionID == reusedScratch.sessionID)
        #expect(container.workbench.projects.selectedSessionID == firstScratch.sessionID)

        let projectChat = try #require(await container.workbench.projects.createProjectSession(projectID: project.id))
        #expect(projectChat.sessionID != firstScratch.sessionID)
        #expect(container.workbench.projects.selectedSessionID == projectChat.sessionID)
        #expect(!container.workbench.projects.sessions.contains(where: { $0.sessionID == firstScratch.sessionID }))

        let reusedProjectChat = try #require(await container.workbench.projects
            .createProjectSession(projectID: project.id))
        #expect(reusedProjectChat.sessionID == projectChat.sessionID)

        await container.workbench.projects.removeProject(id: project.id)
        #expect(!container.workbench.projects.sessions.contains(where: { $0.sessionID == projectChat.sessionID }))
        #expect(container.workbench.projects.standaloneActiveSessions.isEmpty)

        await container.shutdown()
    }

    @Test
    func `Кнопка очистки логов (clearLogsPersisting) не восстанавливает старые логи после переключения чата и возврата, но показывает новые`(
    ) async throws {
        let harness = try IsolatedCompositionHarness()

        let container = harness.makeContainer()
        await container.bootstrap()

        let sessionA = try #require(await container.workbench.projects.createScratchSession())
        await container.workbench.diagnostics.loadDiagnostics(sessionID: sessionA.sessionID)

        try await container.services.kernel.emitRuntimeLog(
            AgentActivityLogger().makeToolExecutionRecord(
                actorTag: .defaultRoot,
                toolName: "read_file",
                target: "BeforeClear.swift",
                isError: false,
                details: "BeforeClear.swift",
                durationMilliseconds: 25
            ),
            sessionID: sessionA.sessionID
        )
        _ = await waitUntil { container.workbench.diagnostics.logs.count == 1 }
        await container.workbench.diagnostics.loadDiagnostics(sessionID: sessionA.sessionID)
        #expect(container.workbench.diagnostics.logs.count == 1)

        // Действие кнопки очистки логов
        await container.workbench.diagnostics.clearLogsPersisting()
        #expect(container.workbench.diagnostics.logs.isEmpty)

        // Переключаемся в другой чат и возвращаемся обратно в sessionA (перезапускает bootstrapSession +
        // loadDiagnostics)
        await container.workbench.settings.setAutoCleanScratch(false)
        let sessionB = try #require(await container.workbench.projects.createScratchSession())
        container.workbench.projects.selectSession(sessionB.sessionID)
        await container.waitForPendingSessionHydration()

        container.workbench.projects.selectSession(sessionA.sessionID)
        await container.waitForPendingSessionHydration()
        await container.workbench.diagnostics.loadDiagnostics(sessionID: sessionA.sessionID)
        #expect(container.workbench.diagnostics.logs.isEmpty)

        // Новые логи после очистки должны отображаться штатно
        try await Task.sleep(for: .milliseconds(10))
        try await container.services.kernel.emitRuntimeLog(
            AgentActivityLogger().makeToolExecutionRecord(
                actorTag: .defaultRoot,
                toolName: "read_file",
                target: "AfterClear.swift",
                isError: false,
                details: "AfterClear.swift",
                durationMilliseconds: 18
            ),
            sessionID: sessionA.sessionID
        )
        await container.workbench.diagnostics.loadDiagnostics(sessionID: sessionA.sessionID)
        #expect(container.workbench.diagnostics.logs.count == 1)
        #expect(container.workbench.diagnostics.logs.first?.details == "AfterClear.swift")

        await container.shutdown()
    }

    @Test
    @MainActor
    func `HIG menu bar registers every shortcut command exactly once`() {
        let registered = WorkbenchSidebarCommands.registeredMenuCommands
        #expect(registered.count == AppShortcutCommandID.allCases.count)
        #expect(Set(registered) == Set(AppShortcutCommandID.allCases))
    }

    private func waitUntil(condition: () -> Bool) async -> Bool {
        for _ in 0 ..< TestTokens.maxPollAttempts {
            if condition() {
                return true
            }
            try? await Task.sleep(for: .milliseconds(TestTokens.pollIntervalMilliseconds))
        }
        return condition()
    }
}
