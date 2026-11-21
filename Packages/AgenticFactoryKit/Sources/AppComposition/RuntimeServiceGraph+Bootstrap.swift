// ABOUTME: AppComposition/RuntimeServiceGraph+Bootstrap.swift
// ROLE: Вспомогательные фабрики инициализации хранилищ рабочего пространства и исполняющих оркестраторов.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и блокирующий дисковый I/O вне разрешённых сервисов.
// CONTEXT: Выделенный сборочный хелпер для RuntimeServiceGraph в модуле AppComposition.

import DesignSystem
import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import PlatformServices
import SystemHarness

extension RuntimeServiceGraph {
    struct CoreBootstrapBundle {
        let homeURL: URL
        let profileRootURL: URL
        let profileStore: AppProfileStore
        let languageManager: LanguageManager
        let llmKeychain: any LLMKeychainStoring
        let mcpKeychain: any MCPKeychainStoring
    }

    static func bootstrapCore(
        profileRootURL: URL?,
        userDefaults: UserDefaults,
        llmKeychainStore: any LLMKeychainStoring?,
        mcpKeychainStore: any MCPKeychainStoring?,
        environmentOverride: [String: String]?
    ) -> CoreBootstrapBundle {
        let resolvedPaths = resolveProfileDirectories(
            explicitProfileRootURL: profileRootURL,
            environmentOverride: environmentOverride
        )
        try? SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: resolvedPaths.homeDirectoryURL)
        let profileStore = AppProfileStore(userDefaults: userDefaults)
        let languageManager = LanguageManager(profileStore: profileStore, defaultLanguage: profileStore.languageCode)
        let keychains = resolveKeychains(
            isIsolated: resolvedPaths.isIsolatedOverride,
            environmentOverride: environmentOverride,
            llmKeychainStore: llmKeychainStore,
            mcpKeychainStore: mcpKeychainStore
        )
        return CoreBootstrapBundle(
            homeURL: resolvedPaths.homeDirectoryURL,
            profileRootURL: resolvedPaths.profileRootURL,
            profileStore: profileStore,
            languageManager: languageManager,
            llmKeychain: keychains.llm,
            mcpKeychain: keychains.mcp
        )
    }

    struct WorkspaceServicesBundle {
        let speechService: SpeechAnalyzerService
        let workspaceSystem: WorkspaceSystemService
        let modelCatalogStore: ModelCatalogStore
        let agentCatalogStore: AgentCatalogStore
        let projectConfigStore: ProjectConfigStore
        let eventBus: AgentEventBus
        let sessionEventStore: JSONLSessionEventStore
        let telemetryStore: JSONLTelemetryStore
        let artifactStore: SessionArtifactStore
        let scratchProvider: ScratchWorkspaceProvider
        let snapshotService: WorkspaceSnapshotService
        let changesScanner: WorkspaceChangesScanner
        let diffProvider: WorkspaceFileDiffProvider
        let revertService: WorkspaceChangesRevertService
        let shadowDryRunService: ShadowWorkspaceDryRunService
        let sandboxRunner: SandboxProcessRunner
        let egressProxyService: SandboxEgressProxyService
        let browserSessionRegistry: BrowserSessionRegistry
        let contextGraphScanner: WorkspaceContextGraphScanner
        let harnessScanner: WorkspaceHarnessScanner
    }

    struct RuntimeExecutionBundle {
        let mcpSessionPool: MCPSessionPool
        let llmClient: URLSessionLLMStreamingClient
        let decisionsClient: URLSessionLLMDecisionsClient
        let catalogService: SessionCatalogService
        let kernel: AgentKernel
        let compactionService: SessionContextCompactionService
        let sandboxPolicyService: RuntimeSandboxPolicyService
        let mcpManagementService: RuntimeMCPManagementService
        let slashAndMentionService: RuntimeSlashAndMentionService
        let turnOrchestrator: RuntimeTurnOrchestrator
    }

    static func resolveKeychains(
        isIsolated: Bool,
        environmentOverride: [String: String]?,
        llmKeychainStore: any LLMKeychainStoring?,
        mcpKeychainStore: any MCPKeychainStoring?
    ) -> (llm: any LLMKeychainStoring, mcp: any MCPKeychainStoring) {
        let isKeychainDisabled = isKeychainDisabled(environmentOverride: environmentOverride)
        let sharedIsolatedKeychain = (isIsolated || isKeychainDisabled)
            ? InMemoryKeychainStore()
            : nil
        let sharedLiveKeychain = MacOSKeychainService()
        let resolvedLLM: any LLMKeychainStoring = llmKeychainStore
            ?? sharedIsolatedKeychain
            ?? sharedLiveKeychain
        let resolvedMCP: any MCPKeychainStoring = mcpKeychainStore
            ?? sharedIsolatedKeychain
            ?? sharedLiveKeychain
        return (resolvedLLM, resolvedMCP)
    }

    static func makeWorkspaceServices(
        homeURL: URL,
        environmentOverride: [String: String]?
    ) -> WorkspaceServicesBundle {
        let sessionsRootURL = SandboxTokens.sessionsRootURL(homeDirectoryURL: homeURL)
        let projectsRootURL = SandboxTokens.projectsConfigRootURL(homeDirectoryURL: homeURL)
        let telemetryRootURL = SandboxTokens.telemetryRootURL(homeDirectoryURL: homeURL)
        let scratchRootURL = SandboxTokens.scratchRootURL(homeDirectoryURL: homeURL)
        let worktreesRootURL = SandboxTokens.worktreesRootURL(homeDirectoryURL: homeURL)
        let shadowRootURL = SandboxTokens.shadowWorkspacesRootURL(homeDirectoryURL: homeURL)

        let artifactStore = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
        let egressProxyService = SandboxEgressProxyService()
        return WorkspaceServicesBundle(
            speechService: SpeechAnalyzerService(),
            workspaceSystem: WorkspaceSystemService(environmentOverride: environmentOverride),
            modelCatalogStore: ModelCatalogStore(homeDirectoryURL: homeURL),
            agentCatalogStore: AgentCatalogStore(
                homeDirectoryURL: homeURL,
                systemHarnessProvider: DefaultSystemHarnessProvider.shared
            ),
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL),
            eventBus: AgentEventBus(),
            sessionEventStore: JSONLSessionEventStore(sessionsRootURL: sessionsRootURL),
            telemetryStore: JSONLTelemetryStore(sessionsRootURL: sessionsRootURL, telemetryRootURL: telemetryRootURL),
            artifactStore: artifactStore,
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL),
            changesScanner: WorkspaceChangesScanner(),
            diffProvider: WorkspaceFileDiffProvider(),
            revertService: WorkspaceChangesRevertService(),
            shadowDryRunService: ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowRootURL),
            sandboxRunner: SandboxProcessRunner(),
            egressProxyService: egressProxyService,
            browserSessionRegistry: BrowserSessionRegistry(
                egressProxyService: egressProxyService,
                artifactStore: artifactStore
            ),
            contextGraphScanner: WorkspaceContextGraphScanner(),
            harnessScanner: WorkspaceHarnessScanner()
        )
    }

    // swiftlint:disable:next function_parameter_count
    static func makeExecutionBundle(
        ws: WorkspaceServicesBundle,
        keychains: (llm: any LLMKeychainStoring, mcp: any MCPKeychainStoring),
        profileStore: AppProfileStore,
        bridge: RuntimeEscalationBridge,
        homeURL: URL
    ) -> RuntimeExecutionBundle {
        let mcpSessionPool = makeMCPSessionPool(
            keychain: keychains.mcp,
            bridge: bridge,
            egressProxyService: ws.egressProxyService
        )
        let mcpResourceAttacher = MCPResourceAttachmentService(
            sessionPool: mcpSessionPool,
            artifactStore: ws.artifactStore
        )
        let llmClient = URLSessionLLMStreamingClient { [eventBus = ws.eventBus] snapshot in
            eventBus.publishModelRateLimit(snapshot)
        }
        let decisionsClient = URLSessionLLMDecisionsClient()
        let hookDispatcher = makeHookDispatcher(sandboxRunner: ws.sandboxRunner, profileStore: profileStore)
        let catalogService = SessionCatalogService(
            projectConfigStore: ws.projectConfigStore, sessionStore: ws.sessionEventStore,
            scratchProvider: ws.scratchProvider, snapshotService: ws.snapshotService
        )
        let kernel = makeAgentKernel(ws: ws, hookDispatcher: hookDispatcher)
        let compactionService = SessionContextCompactionService(
            llmClient: llmClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator
        )
        let sandboxPolicyService = RuntimeSandboxPolicyService(
            egressProxyService: ws.egressProxyService, shadowDryRunService: ws.shadowDryRunService,
            browserSessionRegistry: ws.browserSessionRegistry, revertService: ws.revertService,
            homeDirectoryURL: homeURL
        )
        let mcpManagementService = RuntimeMCPManagementService(
            sessionPool: mcpSessionPool, keychainStore: keychains.mcp, harnessScanner: ws.harnessScanner,
            resourceAttacher: mcpResourceAttacher, homeDirectoryURL: homeURL
        )
        let slashAndMentionService = RuntimeSlashAndMentionService(
            compactionService: compactionService, harnessScanner: ws.harnessScanner,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared, homeDirectoryURL: homeURL
        )
        let turnOrchestrator = makeTurnOrchestrator(
            ws: ws, kernel: kernel, llmKeychain: keychains.llm, llmClient: llmClient, decisionsClient: decisionsClient,
            hookDispatcher: hookDispatcher, mcpSessionPool: mcpSessionPool, bridge: bridge,
            sandboxPolicyService: sandboxPolicyService, homeURL: homeURL
        )
        return RuntimeExecutionBundle(
            mcpSessionPool: mcpSessionPool,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            catalogService: catalogService,
            kernel: kernel,
            compactionService: compactionService,
            sandboxPolicyService: sandboxPolicyService,
            mcpManagementService: mcpManagementService,
            slashAndMentionService: slashAndMentionService,
            turnOrchestrator: turnOrchestrator
        )
    }

    // swiftlint:disable:next function_parameter_count
    private static func makeTurnOrchestrator(
        ws: WorkspaceServicesBundle,
        kernel: AgentKernel,
        llmKeychain: any LLMKeychainStoring,
        llmClient: URLSessionLLMStreamingClient,
        decisionsClient: URLSessionLLMDecisionsClient,
        hookDispatcher: HookPipelineDispatcher,
        mcpSessionPool: MCPSessionPool,
        bridge: RuntimeEscalationBridge,
        sandboxPolicyService: RuntimeSandboxPolicyService,
        homeURL: URL
    ) -> RuntimeTurnOrchestrator {
        RuntimeTurnOrchestrator(
            kernel: kernel,
            keychainStore: llmKeychain,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            hookDispatcher: hookDispatcher,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            mcpSessionPool: mcpSessionPool,
            escalationHandler: { @Sendable [weak bridge] request in
                await bridge?.resolveCommandEscalation(request) ?? .deny
            },
            egressProxyEndpointProvider: { @Sendable [sandboxPolicyService] in
                await sandboxPolicyService.ensureEgressProxyEndpoint()
            },
            shadowDryRunService: ws.shadowDryRunService,
            onShadowDeltaStaged: { @Sendable [weak bridge] delta in
                await bridge?.handleShadowDeltaStaged(delta)
            },
            browserSessionRegistry: ws.browserSessionRegistry,
            homeDirectoryURL: homeURL
        )
    }

    private static func makeMCPSessionPool(
        keychain: any MCPKeychainStoring,
        bridge: RuntimeEscalationBridge,
        egressProxyService: SandboxEgressProxyService
    ) -> MCPSessionPool {
        MCPSessionPool(
            keychain: keychain,
            escalationHandler: { @Sendable [weak bridge] request in
                await bridge?.resolveMCPEscalation(request) ?? false
            },
            egressProxyEndpointProvider: { @Sendable [egressProxyService] in
                await egressProxyService.currentEndpoint()
            }
        )
    }

    private static func makeHookDispatcher(
        sandboxRunner: SandboxProcessRunner,
        profileStore: AppProfileStore
    ) -> HookPipelineDispatcher {
        let hookRunner = ExternalScriptHookRunner(
            sandboxExecutor: sandboxRunner,
            trustedDigestsProvider: { @Sendable [profileStore] in profileStore.trustedHookDigests }
        )
        return HookPipelineDispatcher(externalScriptRunner: hookRunner)
    }

    private static func makeAgentKernel(
        ws: WorkspaceServicesBundle,
        hookDispatcher: HookPipelineDispatcher
    ) -> AgentKernel {
        AgentKernel(
            scratchProvider: ws.scratchProvider,
            snapshotService: ws.snapshotService,
            sandboxExecutor: ws.sandboxRunner,
            hookDispatcher: hookDispatcher,
            sessionStore: ws.sessionEventStore,
            projectConfigStore: ws.projectConfigStore,
            artifactStore: ws.artifactStore,
            telemetryStore: ws.telemetryStore,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            eventBus: ws.eventBus
        )
    }
}
