// ABOUTME: EngineRuntimeTests/RuntimeOrchestrationFacadesTests.swift
// ROLE: Юнит-тесты 4 чистых nonisolated фасадов оркестрации: TurnOrchestrator, MCPManagement, SlashAndMention и SandboxPolicy.
// BOUNDARIES: Без сетевых запросов и без GUI; верифицирует склейку конвейеров EngineRuntime и строгие Sendable-исходы.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Slice 2.7b — Headless Runtime Orchestration Facades")
struct RuntimeOrchestrationFacadesTests {
    private enum Fixtures {
        static let apiKey = "sk-test-facade-key"
        static let provider = LLMProviderPreset.openAI.rawValue
        static let modelID = "gpt-4.1-mini"
        static let modelTitle = "GPT-4.1 Mini"
        static let mcpServerKey = "docs-server"
        static let mcpTokenKey = "DOCS_API_TOKEN"
        static let mcpTokenValue = "tok_secret_123"
        static let sampleRuleTitle = "Strict Error Rule"
        static let sampleRuleSlug = "strict-error-rule"
        static let sampleRuleBody = "# Rule\nAlways propagate typed errors.\n"
        static let mentionedFilePath = "Sources/CoreFeature.swift"
        static let mentionedFileContent = "struct CoreFeature { let id = 42 }\n"
    }

    @Test
    func `RuntimeTurnOrchestrator проводит оффлайн-фоллбэк, полный онлайн-пайплайн с делегацией, Sleep саб-агента и mcpAccessPolicy`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let mcpPool = StubMCPSessionPool()
        let orchestrator = RuntimeTurnOrchestrator(
            kernel: env.kernel,
            keychainStore: env.keychain,
            llmClient: env.llmClient,
            decisionsClient: env.llmClient,
            mcpSessionPool: mcpPool,
            cancellationRegistry: env.cancellationRegistry,
            subagentContextTracker: env.tracker,
            homeDirectoryURL: env.rootURL
        )

        var agentCatalog = AgentCatalogConfiguration()
        let mcpDescriptor = HarnessEntityDescriptor(
            id: "mcp-1",
            kind: .mcpServer,
            scope: .local,
            title: Fixtures.mcpServerKey,
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: authority.rootDirectoryURL.appendingPathComponent(".mcp.json").path,
            payload: .mcpServer(transport: .stdio(command: "uvx", args: ["server"]), envKeys: [])
        )
        let scannedCatalog = HarnessCatalogSnapshot(items: [mcpDescriptor])
        orchestrator.syncSquadHarnessBindings(from: scannedCatalog, in: &agentCatalog)

        // Browser (SA-4) имеет mcpAccessPolicy == .none -> boundMCPServers обязан быть пустым!
        let browserManifest = RuntimeTurnOrchestrator.resolveManifest(
            for: .subAgent(index: 4),
            in: agentCatalog,
            using: DefaultSystemHarnessProvider.shared
        )
        #expect(browserManifest.boundMCPServers.isEmpty)

        // 1. Оффлайн-ход при пустом каталоге моделей возвращает .acknowledgedOffline(.llmNoModelConfigured).
        let offlineOutcome = try await orchestrator.executeTurn(RuntimeTurnOrchestrationInput(
            prompt: "Offline ping",
            agentCatalog: agentCatalog,
            modelCatalog: LLMModelCatalogConfiguration()
        ))
        if case let .acknowledgedOffline(promptEventID, decisions, diagnostic) = offlineOutcome {
            #expect(promptEventID != nil)
            #expect(decisions.allSatisfy { $0.isAllowed })
            #expect(diagnostic == RuntimeDiagnosticCode.llmNoModelConfigured)
        } else {
            Issue.record("Expected .acknowledgedOffline outcome")
        }

        // 2. Онлайн-ход с делегацией в Explorer (SA-1) и финальным ответом [MA].
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .thinking,
            isDefault: true
        )
        try env.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)
        let modelCatalog = LLMModelCatalogConfiguration(models: [model])

        // Поток 1 ([MA]): вызывает delegate_subagent(agent: "explorer", ...)
        env.llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: "call_del_1",
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsJSON: #"{"agent":"explorer","objective":"Check workspace structure"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 50, outputTokens: 15))
        ])
        // Поток 2 ([SA-1] Explorer): возвращает отчёт
        env.llmClient.enqueueEvents([
            .textDelta("Explorer verified structure."),
            .usage(LLMTokenUsage(inputTokens: 40, outputTokens: 12))
        ])
        // Поток 3 ([MA]): синтезирует финальный ответ
        env.llmClient.enqueueEvents([
            .textDelta("Orchestrator synthesized final answer."),
            .usage(LLMTokenUsage(inputTokens: 95, outputTokens: 18))
        ])

        let onlineOutcome = try await orchestrator.executeTurn(RuntimeTurnOrchestrationInput(
            prompt: "Run squad inspection",
            agentCatalog: agentCatalog,
            modelCatalog: modelCatalog
        ))
        guard case let .completedOnline(_, _, turnResult, estimatedPreTurnTokens) = onlineOutcome else {
            Issue.record("Expected .completedOnline outcome")
            return
        }
        #expect(estimatedPreTurnTokens > 0)
        #expect(turnResult.wasCancelled == false)
        let sa1 = AgentActorTag.subAgent(index: 1)
        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: sa1) == SubagentLifecycleState
            .standby)

        // 3. Перевод SA-1 в Sleep очищает его рабочий контекст и фиксирует resetMemory: true.
        let sleepingSquad = await orchestrator.putSubagentToSleep(
            sessionID: authority.sessionID,
            actorTag: sa1
        )
        #expect(sleepingSquad.lifecycleStates[sa1] == SubagentLifecycleState.sleeping)
        #expect(sleepingSquad.workingContexts[sa1]?.isEmpty == true)

        // 4. Реконструкция состояния отряда подтверждает .sleeping после сброса памяти.
        let reconstructedSquad = await orchestrator.reconstructSquadState(
            sessionID: authority.sessionID,
            workspaceRootURL: authority.rootDirectoryURL
        )
        #expect(reconstructedSquad.lifecycleStates[sa1] == SubagentLifecycleState.sleeping)
    }

    @Test
    func `RuntimeMCPManagementService сохраняет конфиг и секреты, синхронизирует пул, прикрепляет mcp:// ресурс и удаляет сервер`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        _ = try await env.kernel.bootstrapSession()
        let projectDir = env.rootURL.appendingPathComponent("MCPProject", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        _ = try await env.kernel.promoteCurrentScratchSession(to: projectDir)
        let maybeTrusted = try await env.kernel.setActiveWorkspaceTrust(true)
        let promotedAuthority = try #require(maybeTrusted)

        let mcpPool = StubMCPSessionPool()
        let mcpKeychain = InMemoryTestMCPKeychainStore()
        let artifactStore = env.kernel.artifactStore
        let attacher = MCPResourceAttachmentService(sessionPool: mcpPool, artifactStore: artifactStore)
        let service = RuntimeMCPManagementService(
            sessionPool: mcpPool,
            keychainStore: mcpKeychain,
            resourceAttacher: attacher,
            homeDirectoryURL: env.rootURL
        )

        let draft = MCPServerConfigurationDraft(
            serverKey: Fixtures.mcpServerKey,
            scope: .local,
            transport: .stdio(command: "npx", args: ["-y", "@modelcontextprotocol/server-everything"]),
            envKeyNames: [Fixtures.mcpTokenKey]
        )
        let saved = try await service.saveServerConfiguration(
            draft,
            secrets: [Fixtures.mcpTokenKey: Fixtures.mcpTokenValue],
            workspaceAuthority: promotedAuthority
        )
        let savedServer = try #require(saved.updatedHarnessCatalog.mcpServers
            .first { $0.title == Fixtures.mcpServerKey })
        #expect(try mcpKeychain.loadServerSecret(serverID: savedServer.id, keyName: Fixtures.mcpTokenKey) == Fixtures
            .mcpTokenValue)
        #expect(saved.reconnectedSnapshot?.status.isConnected == true)

        // Прикрепление ресурса напрямую и по каноническому URI mcp://<host>/<path>
        let directItem = try await service.attachResource(
            serverID: savedServer.id,
            uri: "docs://readme",
            kernel: env.kernel
        )
        #expect(directItem.byteCount > 0)

        let maybeCanonicalItem = try await service.attachResourceFromCanonicalURI(
            "mcp://\(Fixtures.mcpServerKey)/docs/readme",
            kernel: env.kernel
        )
        let attachedItem = try #require(maybeCanonicalItem)
        #expect(attachedItem.byteCount > 0)

        // Удаление конфигурации очищает секреты из Keychain и запись из .mcp.json.
        let removed = try await service.deleteServerConfiguration(savedServer, workspaceAuthority: promotedAuthority)
        #expect(!removed.updatedHarnessCatalog.mcpServers.contains { $0.id == savedServer.id })
        #expect(try mcpKeychain.loadServerSecret(serverID: savedServer.id, keyName: Fixtures.mcpTokenKey) == nil)
    }

    @Test
    func `RuntimeSlashAndMentionService управляет Sticky-режимами, исполняет /compact, сохраняет /learn и прогревает Read-Cache по @-меншенам`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let authority = try await env.kernel.bootstrapSession()
        let fileURL = authority.rootDirectoryURL.appendingPathComponent(Fixtures.mentionedFilePath)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Fixtures.mentionedFileContent.utf8).write(to: fileURL)

        let service = RuntimeSlashAndMentionService(
            compactionService: StubCompactionService(),
            homeDirectoryURL: env.rootURL
        )

        // 1. Парсинг /plan и переключение Sticky-режима (/plan -> sticky active -> /goal сбрасывает sticky)
        let planInvocation = service.parseSlashInput(prompt: "/plan Design modular engine", harnessCatalog: .empty)
        let turnMsgID = UUID()
        let sticky = service.updatedStickyMode(after: planInvocation, turnMessageID: turnMsgID, currentStickyMode: nil)
        #expect(sticky?.commandKind == BuiltInSlashCommandKind.plan)
        #expect(sticky?.blocksMutatingTools == true)

        let goalInvocation = service.parseSlashInput(
            prompt: "/goal Ship feature",
            harnessCatalog: .empty,
            activeStickyMode: sticky
        )
        let clearedSticky = service.updatedStickyMode(
            after: goalInvocation,
            turnMessageID: UUID(),
            currentStickyMode: sticky
        )
        #expect(clearedSticky == nil)

        // 2. Исполнение /compact записывает .contextCompacted в AgentKernel
        _ = try await env.kernel.submitUserPrompt("Initial context message", emitOfflineAcknowledgementLog: false)
        try await env.kernel.recordAgentResponse("Initial assistant reply")
        let compactInvocation = service.parseSlashInput(prompt: "/compact focus on APIs", harnessCatalog: .empty)
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .thinking,
            isDefault: true
        )
        try env.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)

        let compactionOutcome = await service.executeCompaction(
            sessionID: authority.sessionID,
            parsedInvocation: compactInvocation,
            candidateModels: [model],
            keychainStore: env.keychain,
            kernel: env.kernel
        )
        if case let .compacted(_, summary, _) = compactionOutcome {
            #expect(summary.estimatedTokensAfter < summary.estimatedTokensBefore)
        } else {
            Issue.record("Expected .compacted outcome")
        }

        // 3. Сохранение предложения /learn в глобальный Харнес временного homeDirectoryURL
        let proposal = HarnessLearnProposal(
            kind: .rule,
            suggestedSlug: Fixtures.sampleRuleSlug,
            title: Fixtures.sampleRuleTitle,
            summary: "Propagate typed errors cleanly",
            recommendedScope: .global,
            markdownContent: Fixtures.sampleRuleBody
        )
        let learnOutcome = try await service.persistLearnProposal(
            proposal,
            targetScope: .global,
            workspaceAuthority: authority,
            kernel: env.kernel
        )
        #expect(FileManager.default.fileExists(atPath: learnOutcome.writeResult.writtenFileURL.path))
        #expect(learnOutcome.updatedHarnessCatalog.rules.contains {
            $0.title == Fixtures.sampleRuleTitle || $0.id.contains(Fixtures.sampleRuleSlug)
        })

        // 4. Резолвинг @-меншена файла и прогрев ToolOutputReadCacheStore
        let target = AtMentionTarget.workspaceFile(relativePath: Fixtures.mentionedFilePath)
        let mentionAttachment = AtMentionAttachment(
            id: target.canonicalTargetKey,
            badge: target.defaultBadgeKind,
            insertionToken: Fixtures.mentionedFilePath,
            displayTitle: "CoreFeature.swift",
            target: target
        )
        let catalogSnap = service.buildAtMentionCatalog(
            input: AtMentionCatalogInput(workspaceAuthority: authority)
        )
        let prep = await service.resolveMentionsAndWarmReadCache(
            request: AtMentionResolutionRequest(
                promptText: "Inspect @Sources/CoreFeature.swift",
                explicitAttachments: [mentionAttachment],
                catalogSnapshot: catalogSnap,
                workspaceAuthority: authority,
                sessionID: authority.sessionID,
                actorTag: .mainAgent,
                contextGraphMode: .enabled,
                contextGraphSnapshot: .empty,
                blocksMutatingToolsInTurn: false
            ),
            readCacheStore: env.kernel.readCacheStore
        )
        #expect(prep.warmedReadCacheEntryCount == 1)
        #expect(prep.combinedContextSupplement.contains("CoreFeature"))
    }

    @Test
    func `RuntimeSandboxPolicyService управляет правилами разрешений, доменами проекта, Shadow CoW и откатами файлов`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }

        let projectDir = env.rootURL.appendingPathComponent("SandboxProject", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        let trackedFile = projectDir.appendingPathComponent("App.swift")
        try Data("let v = 1\n".utf8).write(to: trackedFile)

        _ = try await env.kernel.bootstrapSession()
        let promotedAuthority = try await env.kernel.promoteCurrentScratchSession(to: projectDir)
        let projectConfig = try #require(
            try env.kernel.catalogService.projectConfigStore.findProjectConfig(
                matchingRootPath: promotedAuthority.rootDirectoryURL.standardizedFileURL.path
            )
        )
        let projectID = projectConfig.id

        let revertStub = StubWorkspaceRevertService()
        let microVMStore = MicroVMImageStore(
            vmDirectoryURL: env.rootURL.appendingPathComponent("microvm", isDirectory: true)
        )
        let microVMPool = MicroVMStandbyPool(
            overlaysRootURL: env.rootURL.appendingPathComponent("microvm-overlays", isDirectory: true)
        )
        let service = RuntimeSandboxPolicyService(
            shadowDryRunService: ShadowWorkspaceDryRunService(
                shadowWorkspacesRootURL: env.rootURL.appendingPathComponent("shadow-staging", isDirectory: true)
            ),
            microVMImageStore: microVMStore,
            microVMStandbyPool: microVMPool,
            revertService: revertStub,
            homeDirectoryURL: env.rootURL
        )

        // 1. Локальные правила разрешений (session vs project)
        let sessionRule = LocalPermissionRule(
            scope: .session,
            subject: .commandPrefix("swift test"),
            resolution: .approveOnce
        )
        let projectRule = LocalPermissionRule(
            scope: .project,
            projectID: projectID,
            subject: .networkDomain("*.github.com"),
            resolution: .allowForProject
        )
        service.upsertPermissionRule(sessionRule)
        service.upsertPermissionRule(projectRule)

        #expect(service.matchingPermissionResolution(
            for: .commandPrefix("swift test --parallel"),
            projectID: projectID
        ) == AgentEscalationResolution.approveOnce)
        #expect(service
            .matchingPermissionResolution(for: .networkDomain("api.github.com"), projectID: projectID) ==
            AgentEscalationResolution.allowForProject)
        service.clearSessionPermissionRules()
        #expect(service.matchingPermissionResolution(for: .commandPrefix("swift test"), projectID: projectID) == nil)
        #expect(service
            .matchingPermissionResolution(for: .networkDomain("api.github.com"), projectID: projectID) ==
            AgentEscalationResolution.allowForProject)

        // 2. Белый список сетевых доменов паспорта проекта
        let updatedProject = try await service.addAllowedNetworkDomain(
            "*.openai.com",
            projectID: projectID,
            allowInActiveSessionProxy: false,
            catalogService: env.kernel.catalogService
        )
        #expect(RuntimeSandboxPolicyService.isDomainAllowed("api.openai.com", by: updatedProject))
        #expect(!RuntimeSandboxPolicyService.isDomainAllowed("evil.example.org", by: updatedProject))

        // 3. Применение Shadow CoW дельты к живому воркспейсу
        let shadowDir = env.rootURL.appendingPathComponent("shadow-clone", isDirectory: true)
        try FileManager.default.createDirectory(at: shadowDir, withIntermediateDirectories: true)
        try Data("let v = 2\n".utf8).write(to: shadowDir.appendingPathComponent("App.swift"))
        let delta = ShadowExecutionDelta(
            sessionID: promotedAuthority.sessionID,
            commandLine: "sed -i '' 's/1/2/' App.swift",
            executedTier: .seatbeltProcess,
            shadowRootPath: shadowDir.path,
            modifiedRelativePaths: ["App.swift"]
        )
        let applied = await service.applyShadowDelta(delta, authority: promotedAuthority, kernel: env.kernel)
        #expect(applied == true)
        #expect(try String(contentsOf: trackedFile, encoding: .utf8) == "let v = 2\n")

        // 4. Снимок статуса Micro-VM и откат изменённого файла с RuntimeDiagnosticCode
        let vmSnap = await service.microVMStatusSnapshot()
        #expect(vmSnap.status == MicroVMRuntimeStatus.notInstalled)
        #expect(vmSnap.warmInstanceCount == 0)

        let changedItem = AgentChangedFileItem(directoryPath: "", fileName: "App.swift", kind: .modified)
        let revertOutcome = await service.revertChangedFile(
            changedItem,
            authority: promotedAuthority,
            kernel: env.kernel
        )
        #expect(revertOutcome == RuntimeChangesRevertOutcome(
            revertedCount: 1,
            diagnosticCode: .changesFileReverted(relativePath: "App.swift")
        ))
    }
}

// MARK: - Lightweight Facade Test Helpers

private extension RuntimeTurnOrchestrationOutcome {
    var extractedPromptEventID: UUID? {
        if case let .acknowledgedOffline(id, _, _) = self {
            return id
        }
        return nil
    }
}

private final class InMemoryTestMCPKeychainStore: MCPKeychainStoring, Sendable {
    private let secrets = MutexBox<[String: String]>([:])

    func saveServerSecret(_ secretValue: String, serverID: String, keyName: String) throws {
        secrets.withLock { $0["\(serverID)::\(keyName)"] = secretValue }
    }

    func loadServerSecret(serverID: String, keyName: String) throws -> String? {
        secrets.read { $0["\(serverID)::\(keyName)"] }
    }

    func deleteServerSecret(serverID: String, keyName: String) throws {
        _ = secrets.withLock { $0.removeValue(forKey: "\(serverID)::\(keyName)") }
    }
}

private struct StubCompactionService: SessionContextCompacting {
    func compactSessionContext(request: SessionContextCompactionRequest) async throws
        -> ContextCompactionSummaryMetadata {
        ContextCompactionSummaryMetadata(
            summaryMarkdown: "### Compacted Summary\nPreserved architectural invariants.",
            focusInstruction: request.focusInstruction,
            estimatedTokensBefore: 1200,
            estimatedTokensAfter: 240,
            compactedTurnCount: request.compactedTurnCount
        )
    }
}

private struct StubWorkspaceRevertService: WorkspaceChangesReverting {
    func revertFile(_ fileItem: AgentChangedFileItem, authority: WorkspaceAuthority) -> Bool {
        true
    }

    func revertAllFiles(_ files: [AgentChangedFileItem], authority: WorkspaceAuthority) -> Int {
        files.count
    }
}
