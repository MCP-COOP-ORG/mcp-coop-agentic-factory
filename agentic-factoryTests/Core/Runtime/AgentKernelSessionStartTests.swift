//
//  AgentKernelSessionStartTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Боевые модульные и интеграционные SDD-тесты двойного контура хуков (Built-in SessionStart + реальный запуск внешних скриптов с проверкой SHA-256, stdin JSON и кодами возврата 0 / 2), конечного автомата AgentKernel, инкапсуляции SubagentContextSlice и трансляции логов в AgentLogsViewModel (AC-1, AC-8, AC-9, AC-10)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AgentKernel & Dual-Contour Hooks SDD Tests (AC-1, AC-8, AC-9, AC-10)", .serialized)
struct AgentKernelSessionStartTests {
    private static let testDirPrefix = "mcpcoop-kernel-tests-"
    private static let allowHookID = "custom.hook.allow"
    private static let blockHookID = "custom.hook.block"
    private static let allowHookTitle = "Allow External Hook"
    private static let blockHookTitle = "Block External Hook"
    private static let allowScriptName = "allow-hook.sh"
    private static let blockScriptName = "block-hook.sh"
    private static let allowScriptContents = """
    #!/bin/sh
    INPUT_JSON=$(cat)
    echo "HOOK_OK:$MCP_COOP_AGENT_TAG"
    exit 0
    """
    private static let blockReasonText = "Policy blocked unsafe prompt"
    private static let blockScriptContents = """
    #!/bin/sh
    cat >/dev/null
    echo "\(blockReasonText)" >&2
    exit 2
    """
    private static let samplePrompt = "Verify offline AgentKernel prompt pipeline"
    private static let subagentGoal = "Audit SandboxBoundary module"
    private static let subagentAllowedPath = "agentic-factory/Core/Sandbox"
    private static let expectedInitialLogCount = 1
    private static let expectedAfterPromptLogCount = 2
    private static let expectedPersistedEventsCount = 6

    @Test("AC-9: ExternalScriptHookRunner blocks untrusted scripts, executes trusted exit-0 script with stdin JSON, and blocks on exit-2 script")
    func externalScriptHookExecutesTrustedScriptsAndHonorsExitCodes() async throws {
        let workspaceURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceURL) }

        let allowScriptURL = workspaceURL.appendingPathComponent(Self.allowScriptName)
        let allowScriptData = Data(Self.allowScriptContents.utf8)
        try allowScriptData.write(to: allowScriptURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions],
            ofItemAtPath: allowScriptURL.path
        )
        let allowDigest = SandboxTokens.sha256Hex(for: allowScriptData)

        let blockScriptURL = workspaceURL.appendingPathComponent(Self.blockScriptName)
        let blockScriptData = Data(Self.blockScriptContents.utf8)
        try blockScriptData.write(to: blockScriptURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: SandboxTokens.ownerOnlyDirectoryPermissions],
            ofItemAtPath: blockScriptURL.path
        )
        let blockDigest = SandboxTokens.sha256Hex(for: blockScriptData)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: workspaceURL.path),
            rootDirectoryURL: workspaceURL
        )
        let allowDescriptor = AgentHookDescriptor(
            id: Self.allowHookID,
            eventKind: .sessionStart,
            title: Self.allowHookTitle,
            source: .externalScript(scriptPath: allowScriptURL.path, expectedSHA256: allowDigest)
        )
        let blockDescriptor = AgentHookDescriptor(
            id: Self.blockHookID,
            eventKind: .userPromptSubmit,
            title: Self.blockHookTitle,
            source: .externalScript(scriptPath: blockScriptURL.path, expectedSHA256: blockDigest)
        )
        let sessionStartPayload = AgentHookPayload(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            eventKind: .sessionStart,
            workspaceAuthority: authority
        )

        let processRunner = SandboxProcessRunner(useSeatbeltWrapper: true)

        // 1. Недоверенный скрипт блокируется ДО запуска процесса
        let untrustedRunner = ExternalScriptHookRunner(
            sandboxExecutor: processRunner,
            trustedDigests: []
        )
        let untrustedDecision = try await untrustedRunner.execute(
            descriptor: allowDescriptor,
            payload: sessionStartPayload,
            authority: authority
        )
        #expect(!untrustedDecision.isAllowed)
        #expect(untrustedDecision.verdict == .block)
        #expect(untrustedDecision.emittedLogs.first?.level == .warning)

        // 2. Доверенный скрипт с кодом возврата 0 реально исполняется, читает stdin и возвращает stdout в contextSummary
        let trustedRunner = ExternalScriptHookRunner(
            sandboxExecutor: processRunner,
            trustedDigests: [allowDigest, blockDigest]
        )
        let allowDecision = try await trustedRunner.execute(
            descriptor: allowDescriptor,
            payload: sessionStartPayload,
            authority: authority
        )
        #expect(allowDecision.isAllowed)
        #expect(allowDecision.verdict == .allow)
        #expect(allowDecision.contextSummary == "HOOK_OK:\(AgentActorTag.mainAgent.code)")

        // 3. Доверенный скрипт с кодом возврата 2 реально исполняется и блокирует действие с причиной из stderr
        let promptPayload = AgentHookPayload(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            eventKind: .userPromptSubmit,
            workspaceAuthority: authority,
            userPrompt: Self.samplePrompt
        )
        let blockDecision = try await trustedRunner.execute(
            descriptor: blockDescriptor,
            payload: promptPayload,
            authority: authority
        )
        #expect(!blockDecision.isAllowed)
        #expect(blockDecision.verdict == .block)
        #expect(blockDecision.reason == Self.blockReasonText)
    }

    @Test("AC-10: AgentKernel transitions uninitialized -> ready, executes SessionStart hook, and streams logs into AgentLogsViewModel")
    @MainActor
    func kernelBootstrapsSessionAndStreamsLogsToInspector() async throws {
        let tempHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempHomeURL)
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
        }

        let scratchProvider = ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL)
        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let kernel = AgentKernel(
            scratchProvider: scratchProvider,
            sessionStore: sessionStore
        )

        let initialKernelState = await kernel.state
        #expect(initialKernelState == .uninitialized)

        let logsViewModel = AgentLogsViewModel(initialEntries: [])
        let coordinator = WorkspaceRuntimeCoordinator(
            kernel: kernel,
            modelCatalogStore: ModelCatalogStore(homeDirectoryURL: tempHomeURL),
            agentCatalogStore: AgentCatalogStore(homeDirectoryURL: tempHomeURL),
            keychainStore: InMemoryKeychainStore(),
            defaultSceneStateFileURL: SandboxTokens.defaultSceneStateConfigFileURL(homeDirectoryURL: tempHomeURL)
        ) { record in
            logsViewModel.appendEntry(
                level: record.level,
                actorTag: record.actorTag,
                message: record.message
            )
        }

        // 1. Запуск новой сессии переводит ядро в .ready, прогоняет SessionStart и добавляет лог в Inspector
        let authority = try await coordinator.startNewSession()
        let readyState = await kernel.state
        #expect(readyState == .ready(authority))
        #expect(authority.mode.isScratch)
        #expect(logsViewModel.entries.count == Self.expectedInitialLogCount)
        #expect(logsViewModel.entries.first?.actorTag == .mainAgent)
        #expect(logsViewModel.entries.first?.level == .info)

        // 2. Отправка промпта прогоняет UserPromptSubmit, пишет в JSONL и добавляет второй лог в Inspector
        let decisions = try await coordinator.submitPrompt(Self.samplePrompt, actorTag: .mainAgent)
        let allAllowed = decisions.allSatisfy(\.isAllowed)
        #expect(allAllowed)
        #expect(logsViewModel.entries.count == Self.expectedAfterPromptLogCount)

        let persistedEvents = try await sessionStore.loadEvents(
            sessionID: authority.sessionID,
            actorTag: .mainAgent
        )
        // Ожидаем: sessionStarted, hookExecuted(SessionStart), logEmitted(SessionStart), hookExecuted(UserPromptSubmit), userPromptSubmitted, logEmitted(Prompt)
        #expect(persistedEvents.count == Self.expectedPersistedEventsCount)
    }

    @Test("AC-1 & AC-8: AgentKernel promotes Scratch session to Project and isolates SubagentContextSlice from parent chat history")
    func kernelPromotesScratchSessionAndIsolatesSubagentContextSlice() async throws {
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let worktreesRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsConfigRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let targetProjectURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: worktreesRootURL)
            try? FileManager.default.removeItem(at: projectsConfigRootURL)
            try? FileManager.default.removeItem(at: targetProjectURL)
        }

        let scratchProvider = ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL)
        let snapshotService = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)
        let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let projectConfigStore = ProjectConfigStore(projectsRootURL: projectsConfigRootURL)
        let kernel = AgentKernel(
            scratchProvider: scratchProvider,
            snapshotService: snapshotService,
            sessionStore: sessionStore,
            projectConfigStore: projectConfigStore
        )

        let scratchAuthority = try await kernel.bootstrapSession()
        #expect(scratchAuthority.mode.isScratch)

        // Отправляем промпт в родительский чат [MA]
        _ = try await kernel.submitUserPrompt(Self.samplePrompt, actorTag: .mainAgent)

        // Повышаем Scratch-сессию до полноценной проектной папки (с правом .createWorktree и записью паспорта в config/projects/<id>.json)
        let promotedAuthority = try await kernel.promoteCurrentScratchSession(to: targetProjectURL)
        #expect(!promotedAuthority.mode.isScratch)
        #expect(promotedAuthority.capabilities.contains(.createWorktree))

        let savedProjectConfig = try projectConfigStore.loadProjectConfig(id: promotedAuthority.sessionID)
        #expect(savedProjectConfig?.rootDirectoryPath == promotedAuthority.rootDirectoryPath)

        // Порождаем изолированный срез задачи для саб-агента [SA-1] со снапшотом рабочей папки
        let targetSubagent = AgentActorTag.subAgent(index: SandboxTestSupport.firstSubagentIndex)
        let slice = try await kernel.spawnSubagentSlice(
            targetSubagentTag: targetSubagent,
            taskGoal: Self.subagentGoal,
            allowedRelativePaths: [Self.subagentAllowedPath],
            createIsolatedSnapshot: true
        )

        #expect(slice.targetSubagentTag == targetSubagent)
        #expect(slice.taskGoal == Self.subagentGoal)
        #expect(slice.allowedRelativePaths == [Self.subagentAllowedPath])
        #expect(slice.isolatedWorktreePath != nil)

        // Проверяем физическую инкапсуляцию истории (AC-8): в журнале events-SA-1.jsonl только 1 событие subagentSpawned и 0 промптов родителя [MA]
        let subagentEvents = try await sessionStore.loadEvents(
            sessionID: promotedAuthority.sessionID,
            actorTag: targetSubagent
        )
        #expect(subagentEvents.count == Self.expectedInitialLogCount)
        if case let .subagentSpawned(recordedSlice) = subagentEvents.first?.payload {
            #expect(recordedSlice == slice)
        } else {
            Issue.record("Expected .subagentSpawned event in SA-1 event log")
        }

        await kernel.shutdown()
        let finalState = await kernel.state
        #expect(finalState == .terminated)
    }

    @Test("AC-1 & AC-7: Restores last active session via AppProfileStore and auto-cleans unused empty Scratch session on switch")
    @MainActor
    func restoresLastActiveSessionAndAutoCleansEmptyScratchOnSwitch() async throws {
        let tempHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let scratchRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let sessionsRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        let projectsConfigRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.testDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempHomeURL)
            try? FileManager.default.removeItem(at: scratchRootURL)
            try? FileManager.default.removeItem(at: sessionsRootURL)
            try? FileManager.default.removeItem(at: projectsConfigRootURL)
        }

        try await AppProfileStore.withIsolatedTestStore { _, profileStore in
            let scratchProvider = ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL)
            let sessionStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
            let projectConfigStore = ProjectConfigStore(projectsRootURL: projectsConfigRootURL)
            let modelCatalogStore = ModelCatalogStore(homeDirectoryURL: tempHomeURL)
            let agentCatalogStore = AgentCatalogStore(homeDirectoryURL: tempHomeURL)
            let keychainStore = InMemoryKeychainStore()
            let defaultSceneStateFileURL = SandboxTokens.defaultSceneStateConfigFileURL(homeDirectoryURL: tempHomeURL)

            let firstKernel = AgentKernel(
                scratchProvider: scratchProvider,
                sessionStore: sessionStore,
                projectConfigStore: projectConfigStore
            )
            let firstCoordinator = WorkspaceRuntimeCoordinator(
                kernel: firstKernel,
                profileStore: profileStore,
                modelCatalogStore: modelCatalogStore,
                agentCatalogStore: agentCatalogStore,
                keychainStore: keychainStore,
                defaultSceneStateFileURL: defaultSceneStateFileURL
            )

            // 1. Создаём первую Scratch-сессию (без промптов и файлов) и переключаемся на вторую -> первая пустая папка автоматически удаляется
            let emptyScratchAuthority = try await firstCoordinator.startNewSession()
            #expect(profileStore.lastActiveSessionID == emptyScratchAuthority.sessionID)
            #expect(FileManager.default.fileExists(atPath: emptyScratchAuthority.rootDirectoryURL.path))

            let activeSessionAuthority = try await firstCoordinator.startNewSession()
            #expect(profileStore.lastActiveSessionID == activeSessionAuthority.sessionID)
            #expect(!FileManager.default.fileExists(atPath: emptyScratchAuthority.rootDirectoryURL.path))

            // Отправляем промпт во вторую сессию, чтобы она стала непустой
            _ = try await firstCoordinator.submitPrompt(Self.samplePrompt, actorTag: .mainAgent)

            // 2. Имитируем перезапуск приложения: новый координатор + новое ядро восстанавливают именно activeSessionAuthority.sessionID
            let restartedKernel = AgentKernel(
                scratchProvider: scratchProvider,
                sessionStore: sessionStore,
                projectConfigStore: projectConfigStore
            )
            let restartedCoordinator = WorkspaceRuntimeCoordinator(
                kernel: restartedKernel,
                profileStore: profileStore,
                modelCatalogStore: modelCatalogStore,
                agentCatalogStore: agentCatalogStore,
                keychainStore: keychainStore,
                defaultSceneStateFileURL: defaultSceneStateFileURL
            )
            let restoredAuthority = try await restartedCoordinator.restoreLastOrStartSession()
            #expect(restoredAuthority.sessionID == activeSessionAuthority.sessionID)
            #expect(restoredAuthority.rootDirectoryPath == activeSessionAuthority.rootDirectoryPath)
        }
    }
}
