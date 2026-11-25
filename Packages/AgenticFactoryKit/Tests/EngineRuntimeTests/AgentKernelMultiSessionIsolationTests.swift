// ABOUTME: EngineRuntimeTests/AgentKernelMultiSessionIsolationTests.swift
// ROLE: Тесты физической изоляции нескольких параллельных чат-сессий в AgentKernel и точечной отмены по sessionID.
// BOUNDARIES: Без сетевых запросов и GUI; все журналы и манифесты изолированы во временной директории.
// CONTEXT: Проверяет инварианты Фазы 0 (Итерация 1) против перекрёстной записи в events-MA.jsonl и глобальной отмены.

import CommonFoundation
import Domain
@testable import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

struct AgentKernelMultiSessionIsolationTests {
    private enum Fixtures {
        static let promptA = "Chat A long running prompt"
        static let promptB = "Chat B independent prompt"
        static let responseA = "Chat A isolated response"
        static let modelID = "claude-sonnet-4-5"
        static let modelTitle = "Claude Sonnet 4.5"
        static let apiKey = "sk-test-multi-session"
    }

    @Test
    func `Параллельный ход Чата A + bootstrapSession(B) + cancelActiveTurnExecutions(B) полностью изолирует A и B`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let sessionA = try await env.kernel.bootstrapSession(title: "Session A")
        let startedFlag = MutexBox(false)
        let turnATask = try await startChatAOnlineTurn(
            env: env,
            sessionID: sessionA.sessionID,
            startedFlag: startedFlag
        )

        while !startedFlag.value {
            try await Task.sleep(for: .milliseconds(5))
        }

        // Параллельно с активным ходом A запускаем сессию B и выполняем точечную отмену только B.
        let sessionB = try await env.kernel.bootstrapSession(
            title: "Session B",
            autoCleanPreviousEmptyScratch: false
        )
        _ = try await env.kernel.submitUserPrompt(
            Fixtures.promptB,
            sessionID: sessionB.sessionID,
            emitOfflineAcknowledgementLog: false
        )
        _ = try await env.kernel.beginAgentTurnExecution(sessionID: sessionB.sessionID, actorTag: .mainAgent)
        await env.kernel.cancelActiveTurnExecutions(sessionID: sessionB.sessionID)

        let stateB = await env.kernel.state(for: sessionB.sessionID)
        #expect(stateB == .ready(sessionB))

        let resultA = try await turnATask.value
        #expect(resultA.wasCancelled == false)
        if case let .succeeded(text, _, _, _) = resultA.outcome {
            #expect(text == Fixtures.responseA)
        } else {
            Issue.record("Expected Chat A turn to succeed without interference from Chat B")
        }

        try await assertIsolatedSessionLogs(env: env, sessionAID: sessionA.sessionID, sessionBID: sessionB.sessionID)
    }

    private func startChatAOnlineTurn(
        env: SubagentTestEnvironment,
        sessionID: UUID,
        startedFlag: MutexBox<Bool>
    ) async throws -> Task<AgentKernelOnlineTurnResult, any Error> {
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: LLMProviderPreset.anthropic.rawValue,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .thinking,
            isDefault: true
        )
        try env.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)

        let dispatcher = AgentToolDispatcher(
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            readCacheStore: env.kernel.readCacheStore
        )
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .mainAgent,
            using: DefaultSystemHarnessProvider.shared,
            updatedAt: Date()
        )
        let submissionA = try await env.kernel.submitUserPrompt(
            Fixtures.promptA,
            sessionID: sessionID,
            emitOfflineAcknowledgementLog: false
        )
        env.llmClient.enqueueEvents([
            .textDelta(Fixtures.responseA),
            .usage(LLMTokenUsage(inputTokens: 40, outputTokens: 12))
        ])

        let callbacksA = AgentKernelTurnCallbacks(
            onActiveModuleChanged: { _, _ in
                startedFlag.withLock { $0 = true }
            }
        )
        return Task {
            try await env.kernel.executeOnlineTurn(
                AgentKernelOnlineTurnRequest(
                    sessionID: sessionID,
                    turnID: submissionA.eventID,
                    engineeringMode: .loop,
                    thinkingChain: [model],
                    fallbackPromptText: Fixtures.promptA,
                    manifest: manifest
                ),
                toolDispatcher: dispatcher,
                keychainStore: env.keychain,
                llmClient: env.llmClient,
                decisionsClient: env.llmClient,
                cancellationRegistry: env.cancellationRegistry,
                callbacks: callbacksA
            )
        }
    }

    private func assertIsolatedSessionLogs(
        env: SubagentTestEnvironment,
        sessionAID: UUID,
        sessionBID: UUID
    ) async throws {
        let eventsA = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: sessionAID,
            actorTag: .mainAgent
        )
        let eventsB = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: sessionBID,
            actorTag: .mainAgent
        )
        let manifestB = try await env.kernel.catalogService.sessionStore.loadManifest(sessionID: sessionBID)

        #expect(eventsA.allSatisfy { $0.sessionID == sessionAID })
        #expect(eventsB.allSatisfy { $0.sessionID == sessionBID })
        #expect(!eventsB.contains {
            if case let .agentResponseEmitted(preview, _, _, _, _, _, _, _, _, _) = $0.payload {
                return preview.contains(Fixtures.responseA)
            }
            return false
        })
        #expect(eventsA.contains {
            if case let .agentResponseEmitted(preview, _, _, _, _, _, _, _, _, _) = $0.payload {
                return preview == Fixtures.responseA
            }
            return false
        })
        #expect(manifestB?.title != Fixtures.promptA)
    }

    @Test
    func `Логи и метаданные манифеста пишутся строго в целевую сессию при переключении`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let sessionA = try await env.kernel.bootstrapSession(title: "Session A")
        let sessionB = try await env.kernel.bootstrapSession(
            title: "Session B",
            autoCleanPreviousEmptyScratch: false
        )

        try await env.kernel.emitRuntimeLog(
            sessionID: sessionA.sessionID,
            level: .info,
            actorTag: .mainAgent,
            message: "Log strictly for A"
        )
        try await env.kernel.emitRuntimeLog(
            sessionID: sessionB.sessionID,
            level: .info,
            actorTag: .mainAgent,
            message: "Log strictly for B"
        )

        let eventsA = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: sessionA.sessionID,
            actorTag: .mainAgent
        )
        let eventsB = try await env.kernel.catalogService.sessionStore.loadEvents(
            sessionID: sessionB.sessionID,
            actorTag: .mainAgent
        )

        #expect(eventsA.contains {
            if case let .logEmitted(record) = $0.payload {
                return record.message == "Log strictly for A"
            }
            return false
        })
        #expect(!eventsA.contains {
            if case let .logEmitted(record) = $0.payload {
                return record.message == "Log strictly for B"
            }
            return false
        })
        #expect(eventsB.contains {
            if case let .logEmitted(record) = $0.payload {
                return record.message == "Log strictly for B"
            }
            return false
        })
        #expect(!eventsB.contains {
            if case let .logEmitted(record) = $0.payload {
                return record.message == "Log strictly for A"
            }
            return false
        })
    }

    @Test
    func `RuntimeSandboxPolicyService изолирует .session правила между Чатом A и Чатом B`() {
        let service = RuntimeSandboxPolicyService()
        let sessionA = UUID()
        let sessionB = UUID()
        let projectID = UUID()

        service.upsertPermissionRule(LocalPermissionRule(
            scope: .session,
            projectID: projectID,
            sessionID: sessionA,
            subject: .commandPrefix("swift build"),
            resolution: .approveOnce
        ))
        service.upsertPermissionRule(LocalPermissionRule(
            scope: .session,
            projectID: projectID,
            sessionID: sessionB,
            subject: .commandPrefix("rm -rf"),
            resolution: .deny
        ))

        #expect(service.matchingPermissionResolution(
            for: .commandPrefix("swift build --package-path ."),
            projectID: projectID,
            sessionID: sessionA
        ) == .approveOnce)
        #expect(service.matchingPermissionResolution(
            for: .commandPrefix("swift build --package-path ."),
            projectID: projectID,
            sessionID: sessionB
        ) == nil)

        service.clearSessionPermissionRules(for: sessionA)
        #expect(service.matchingPermissionResolution(
            for: .commandPrefix("swift build"),
            projectID: projectID,
            sessionID: sessionA
        ) == nil)
        #expect(service.matchingPermissionResolution(
            for: .commandPrefix("rm -rf /tmp/x"),
            projectID: projectID,
            sessionID: sessionB
        ) == .deny)
    }

    @Test
    func `Второй конкурентный чат того же Git-проекта авто-переводится в .isolatedSnapshot и чистит worktree при удалении`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let gitRepoURL = env.rootURL.appendingPathComponent("shared-git-repo", isDirectory: true)
        try FileManager.default.createDirectory(at: gitRepoURL, withIntermediateDirectories: true)
        try Data("README\n".utf8).write(to: gitRepoURL.appendingPathComponent("README.md"))
        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: ["init", "-q"], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["config", "user.email", "test@mcp-coop.local"], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["config", "user.name", "MCP Coop Test"], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["add", "."], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["commit", "-q", "-m", "init"], in: gitRepoURL)

        let project = try env.kernel.catalogService.registerOrUpdateProject(at: gitRepoURL)
        let manifestA = try await env.kernel.catalogService.createProjectSession(for: project, title: "Chat A")
        let manifestB = try await env.kernel.catalogService.createProjectSession(for: project, title: "Chat B")
        _ = try await env.kernel.restoreOrBootstrapSession(preferredSessionID: manifestA.sessionID)
        _ = try await env.kernel.restoreOrBootstrapSession(preferredSessionID: manifestB.sessionID)

        _ = try await env.kernel.beginAgentTurnExecution(sessionID: manifestA.sessionID, actorTag: .mainAgent)
        let isolatedB = try await env.kernel.ensureIsolatedSnapshotIfProjectCheckoutBusy(
            sessionID: manifestB.sessionID
        )
        let unwrappedB = try #require(isolatedB)
        #expect(unwrappedB.authority.checkoutContext?.isolationMode == .isolatedSnapshot)
        let worktreePath = try #require(unwrappedB.authority.checkoutContext?.isolatedDirectoryPath)
        #expect(FileManager.default.fileExists(atPath: worktreePath))

        let stateA = await env.kernel.state(for: manifestA.sessionID)
        #expect(stateA.activeAuthority?.checkoutContext?.isolationMode == .directCheckout)

        await env.kernel.endAgentTurnExecution(sessionID: manifestA.sessionID, actorTag: .mainAgent)
        try await env.kernel.deleteSession(sessionID: manifestB.sessionID)
        #expect(!FileManager.default.fileExists(atPath: worktreePath))
    }

    @Test
    func `Резервация directCheckout защищает от гонки двух чатов до старта executingTurn`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let gitRepoURL = env.rootURL.appendingPathComponent("reserved-git-repo", isDirectory: true)
        try FileManager.default.createDirectory(at: gitRepoURL, withIntermediateDirectories: true)
        try Data("README\n".utf8).write(to: gitRepoURL.appendingPathComponent("README.md"))
        let runner = SafeGitCommandRunner()
        _ = runner.runGit(subcommandArguments: ["init", "-q"], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["config", "user.email", "test@mcp-coop.local"], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["config", "user.name", "MCP Coop Test"], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["add", "."], in: gitRepoURL)
        _ = runner.runGit(subcommandArguments: ["commit", "-q", "-m", "init"], in: gitRepoURL)

        let project = try env.kernel.catalogService.registerOrUpdateProject(at: gitRepoURL)
        let manifestA = try await env.kernel.catalogService.createProjectSession(for: project, title: "Chat A")
        let manifestB = try await env.kernel.catalogService.createProjectSession(for: project, title: "Chat B")
        _ = try await env.kernel.restoreOrBootstrapSession(preferredSessionID: manifestA.sessionID)
        _ = try await env.kernel.restoreOrBootstrapSession(preferredSessionID: manifestB.sessionID)

        // Первый вызов оставляет A в .directCheckout, но атомарно резервирует корень проекта.
        let isolatedA = try await env.kernel.ensureIsolatedSnapshotIfProjectCheckoutBusy(
            sessionID: manifestA.sessionID
        )
        #expect(isolatedA == nil)

        // Пока A ещё в .ready (до beginAgentTurnExecution), второй чат B обязан уйти в .isolatedSnapshot.
        let isolatedB = try await env.kernel.ensureIsolatedSnapshotIfProjectCheckoutBusy(
            sessionID: manifestB.sessionID
        )
        #expect(isolatedB?.authority.checkoutContext?.isolationMode == .isolatedSnapshot)

        await env.kernel.cancelActiveTurnExecutions(sessionID: manifestA.sessionID)
        try await env.kernel.deleteSession(sessionID: manifestB.sessionID)
    }
}
