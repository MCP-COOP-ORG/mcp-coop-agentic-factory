// ABOUTME: AppComposition/RuntimeServiceGraph+Bootstrap.swift
// ROLE: Вспомогательные фабрики инициализации хранилищ рабочего пространства и исполняющих оркестраторов.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и блокирующий дисковый I/O вне разрешённых сервисов.
// CONTEXT: Инициализирует и настраивает компоненты среды исполнения и оркестраторы задач для RuntimeServiceGraph.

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
        let dailyQuotaStore: ModelDailyQuotaStore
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
        let seatbeltRuntime: SeatbeltSandboxRuntime
        let appleContainerRuntime: AppleContainerSandboxRuntime
        let ociImageManager: OCIImageManager
        let auditLogger: SecurityAuditLedgerStore
        let dlpScrubber: OutputDLPScrubber
        let zeroSecretGateway: ZeroSecretGatewayService
        let egressProxyService: SandboxEgressProxyService
        let securityPolicyBox: RuntimeSecurityPolicyBox
        let browserSessionRegistry: BrowserSessionRegistry
        let contextGraphScanner: WorkspaceContextGraphScanner
        let harnessScanner: WorkspaceHarnessScanner
    }

    struct RuntimeExecutionBundle {
        let mcpSessionPool: MCPSessionPool
        let catalogService: SessionCatalogService
        let kernel: AgentKernel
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
        mcpKeychain: any MCPKeychainStoring,
        profileStore: AppProfileStore,
        environmentOverride: [String: String]?,
        escalationBridge: RuntimeEscalationBridge? = nil
    ) -> WorkspaceServicesBundle {
        let sessionsRootURL = SandboxTokens.sessionsRootURL(homeDirectoryURL: homeURL)
        let projectsRootURL = SandboxTokens.projectsConfigRootURL(homeDirectoryURL: homeURL)
        let telemetryRootURL = SandboxTokens.telemetryRootURL(homeDirectoryURL: homeURL)
        let scratchRootURL = SandboxTokens.scratchRootURL(homeDirectoryURL: homeURL)
        let worktreesRootURL = SandboxTokens.worktreesRootURL(homeDirectoryURL: homeURL)
        let shadowRootURL = SandboxTokens.shadowWorkspacesRootURL(homeDirectoryURL: homeURL)
        let artifactStore = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
        let eventBus = AgentEventBus()
        let dailyQuotaStore = ModelDailyQuotaStore(telemetryRootURL: telemetryRootURL)
        let zeroTrust = makeZeroTrustServices(homeURL: homeURL, mcpKeychain: mcpKeychain, eventBus: eventBus)
        let egressProxyService = SandboxEgressProxyService(auditLogger: zeroTrust.auditLogger)
        let securityPolicyBox = RuntimeSecurityPolicyBox()
        let browserRegistry = makeBrowserSessionRegistry(
            BrowserRegistrySetup(
                egressProxyService: egressProxyService,
                artifactStore: artifactStore,
                zeroTrust: zeroTrust,
                securityPolicyBox: securityPolicyBox,
                profileStore: profileStore,
                escalationBridge: escalationBridge
            )
        )
        return WorkspaceServicesBundle(
            speechService: SpeechAnalyzerService(),
            workspaceSystem: WorkspaceSystemService(environmentOverride: environmentOverride),
            modelCatalogStore: ModelCatalogStore(homeDirectoryURL: homeURL),
            agentCatalogStore: AgentCatalogStore(
                homeDirectoryURL: homeURL,
                systemHarnessProvider: DefaultSystemHarnessProvider.shared
            ),
            projectConfigStore: ProjectConfigStore(projectsRootURL: projectsRootURL),
            eventBus: eventBus,
            dailyQuotaStore: dailyQuotaStore,
            sessionEventStore: JSONLSessionEventStore(sessionsRootURL: sessionsRootURL),
            telemetryStore: JSONLTelemetryStore(sessionsRootURL: sessionsRootURL, telemetryRootURL: telemetryRootURL),
            artifactStore: artifactStore,
            scratchProvider: ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL),
            snapshotService: WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL),
            changesScanner: WorkspaceChangesScanner(),
            diffProvider: WorkspaceFileDiffProvider(),
            revertService: WorkspaceChangesRevertService(),
            shadowDryRunService: ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowRootURL),
            sandboxRunner: zeroTrust.sandboxRunner,
            seatbeltRuntime: zeroTrust.seatbeltRuntime,
            appleContainerRuntime: zeroTrust.appleContainerRuntime,
            ociImageManager: zeroTrust.ociImageManager,
            auditLogger: zeroTrust.auditLogger,
            dlpScrubber: zeroTrust.dlpScrubber,
            zeroSecretGateway: zeroTrust.zeroSecretGateway,
            egressProxyService: egressProxyService,
            securityPolicyBox: securityPolicyBox,
            browserSessionRegistry: browserRegistry,
            contextGraphScanner: WorkspaceContextGraphScanner(),
            harnessScanner: WorkspaceHarnessScanner()
        )
    }

    private struct BrowserRegistrySetup {
        let egressProxyService: SandboxEgressProxyService
        let artifactStore: SessionArtifactStore
        let zeroTrust: ZeroTrustServicesBundle
        let securityPolicyBox: RuntimeSecurityPolicyBox
        let profileStore: AppProfileStore
        let escalationBridge: RuntimeEscalationBridge?
    }

    private static func makeBrowserSessionRegistry(_ setup: BrowserRegistrySetup) -> BrowserSessionRegistry {
        let bridge = setup.escalationBridge
        let securityPolicyBox = setup.securityPolicyBox
        let profileStore = setup.profileStore
        return BrowserSessionRegistry(
            egressProxyService: setup.egressProxyService,
            artifactStore: setup.artifactStore,
            dlpScrubber: setup.zeroTrust.dlpScrubber,
            auditLogger: setup.zeroTrust.auditLogger,
            securityPolicyProvider: { [weak securityPolicyBox, profileStore] in
                if let coordinator = securityPolicyBox?.coordinator,
                   let session = coordinator.workbench?.projects.selectedSession,
                   let project = coordinator.workbench?.projects.matchingProject(for: session) {
                    return project.projectSecurityPolicy
                }
                return profileStore.projectSecurityPolicy
            },
            downloadApprovalHandler: { [weak bridge] sessionID, filename, byteCount in
                guard let bridge else { return false }
                let request = MCPUserEscalationRequest(
                    sessionID: sessionID,
                    serverID: "browser-download",
                    serverTitle: "Browser Quarantine Download",
                    kind: .destructiveToolConfirmation(
                        toolName: "browser_download",
                        argumentsSummary: "\(filename) (\(byteCount) bytes)"
                    )
                )
                let resolution = await bridge.resolveCommandEscalation(request)
                return resolution.isApproved
            },
            activeTurnChecker: { [weak securityPolicyBox] sessionID in
                securityPolicyBox?.coordinator?.workbench?.projects.runningSessionIDs.contains(sessionID) ?? false
            }
        )
    }

    private struct ZeroTrustServicesBundle {
        let sandboxRunner: SandboxProcessRunner
        let seatbeltRuntime: SeatbeltSandboxRuntime
        let appleContainerRuntime: AppleContainerSandboxRuntime
        let ociImageManager: OCIImageManager
        let auditLogger: SecurityAuditLedgerStore
        let dlpScrubber: OutputDLPScrubber
        let zeroSecretGateway: ZeroSecretGatewayService
    }

    private static func makeZeroTrustServices(
        homeURL: URL,
        mcpKeychain: any MCPKeychainStoring,
        eventBus: AgentEventBus
    ) -> ZeroTrustServicesBundle {
        let securityAuditURL = SandboxTokens.securityAuditFileURL(homeDirectoryURL: homeURL)
        let auditLogger = SecurityAuditLedgerStore(fileURL: securityAuditURL, eventBus: eventBus)
        let ociImageManager = OCIImageManager()
        let dlpScrubber = OutputDLPScrubber(auditLogger: auditLogger)
        let sandboxRunner = SandboxProcessRunner(auditLogger: auditLogger)
        let seatbeltRuntime = SeatbeltSandboxRuntime(processRunner: sandboxRunner)
        let appleContainerRuntime = AppleContainerSandboxRuntime(
            imageManager: ociImageManager,
            auditLogger: auditLogger
        )
        let defaultBindings = ZeroSecretGatewayService.defaultServiceBindings { _ in false }
        let zeroSecretGateway = ZeroSecretGatewayService(
            bindings: defaultBindings,
            secretProvider: { account in
                try? mcpKeychain.loadServerSecret(serverID: account, keyName: account)
            },
            auditLogger: auditLogger
        )
        return ZeroTrustServicesBundle(
            sandboxRunner: sandboxRunner,
            seatbeltRuntime: seatbeltRuntime,
            appleContainerRuntime: appleContainerRuntime,
            ociImageManager: ociImageManager,
            auditLogger: auditLogger,
            dlpScrubber: dlpScrubber,
            zeroSecretGateway: zeroSecretGateway
        )
    }

    @concurrent
    nonisolated static func refreshZeroSecretBindingsOffMainActor(
        gateway: ZeroSecretGatewayService,
        mcpKeychain: any MCPKeychainStoring
    ) async {
        let baseBindings = ZeroSecretGatewayService.defaultServiceBindings { _ in false }
        var configuredAccounts: Set<String> = []
        for account in baseBindings.map(\.keychainAccount) {
            if let secret = try? await mcpKeychain.loadServerSecretNonBlocking(serverID: account, keyName: account),
               !secret.isEmpty {
                configuredAccounts.insert(account)
            }
        }
        let resolvedBindings = ZeroSecretGatewayService.defaultServiceBindings { configuredAccounts.contains($0) }
        await gateway.updateBindings(resolvedBindings)
    }

    static func makeExecutionBundle(
        ws: WorkspaceServicesBundle,
        core: CoreBootstrapBundle,
        bridge: RuntimeEscalationBridge
    ) -> RuntimeExecutionBundle {
        let mcpSessionPool = makeMCPSessionPool(
            keychain: core.mcpKeychain,
            bridge: bridge,
            egressProxyService: ws.egressProxyService,
            auditLogger: ws.auditLogger
        )
        let mcpResourceAttacher = MCPResourceAttachmentService(
            sessionPool: mcpSessionPool,
            artifactStore: ws.artifactStore
        )
        let llmClient = URLSessionLLMStreamingClient { [eventBus = ws.eventBus] snapshot in
            eventBus.publishModelRateLimit(snapshot)
        }
        let decisionsClient = URLSessionLLMDecisionsClient()
        let hookDispatcher = makeHookDispatcher(sandboxRunner: ws.sandboxRunner, profileStore: core.profileStore)
        let catalogService = SessionCatalogService(
            projectConfigStore: ws.projectConfigStore, sessionStore: ws.sessionEventStore,
            scratchProvider: ws.scratchProvider, snapshotService: ws.snapshotService
        )
        let kernel = makeAgentKernel(ws: ws, hookDispatcher: hookDispatcher, catalogService: catalogService)
        let compactionService = SessionContextCompactionService(
            llmClient: llmClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator
        )
        let sandboxPolicyService = RuntimeSandboxPolicyService(
            egressProxyService: ws.egressProxyService, shadowDryRunService: ws.shadowDryRunService,
            ociImageManager: ws.ociImageManager,
            browserSessionRegistry: ws.browserSessionRegistry, revertService: ws.revertService,
            homeDirectoryURL: core.homeURL
        )
        let mcpManagementService = RuntimeMCPManagementService(
            sessionPool: mcpSessionPool, keychainStore: core.mcpKeychain, harnessScanner: ws.harnessScanner,
            resourceAttacher: mcpResourceAttacher, homeDirectoryURL: core.homeURL
        )
        let slashAndMentionService = RuntimeSlashAndMentionService(
            compactionService: compactionService, harnessScanner: ws.harnessScanner,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared, homeDirectoryURL: core.homeURL
        )
        let turnOrchestrator = makeTurnOrchestrator(
            TurnOrchestratorInputs(
                ws: ws, kernel: kernel, llmKeychain: core.llmKeychain, llmClient: llmClient,
                decisionsClient: decisionsClient, hookDispatcher: hookDispatcher, mcpSessionPool: mcpSessionPool,
                bridge: bridge, sandboxPolicyService: sandboxPolicyService,
                profileStore: core.profileStore, homeURL: core.homeURL
            )
        )
        return RuntimeExecutionBundle(
            mcpSessionPool: mcpSessionPool,
            catalogService: catalogService,
            kernel: kernel,
            sandboxPolicyService: sandboxPolicyService,
            mcpManagementService: mcpManagementService,
            slashAndMentionService: slashAndMentionService,
            turnOrchestrator: turnOrchestrator
        )
    }

    private struct TurnOrchestratorInputs {
        let ws: WorkspaceServicesBundle
        let kernel: AgentKernel
        let llmKeychain: any LLMKeychainStoring
        let llmClient: URLSessionLLMStreamingClient
        let decisionsClient: URLSessionLLMDecisionsClient
        let hookDispatcher: HookPipelineDispatcher
        let mcpSessionPool: MCPSessionPool
        let bridge: RuntimeEscalationBridge
        let sandboxPolicyService: RuntimeSandboxPolicyService
        let profileStore: AppProfileStore
        let homeURL: URL
    }

    private static func makeTurnOrchestrator(_ inputs: TurnOrchestratorInputs) -> RuntimeTurnOrchestrator {
        let bridge = inputs.bridge
        let sandboxPolicyService = inputs.sandboxPolicyService
        let profileStore = inputs.profileStore
        let ociImageManager = inputs.ws.ociImageManager
        return RuntimeTurnOrchestrator(
            kernel: inputs.kernel,
            keychainStore: inputs.llmKeychain,
            llmClient: inputs.llmClient,
            decisionsClient: inputs.decisionsClient,
            hookDispatcher: inputs.hookDispatcher,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            mcpSessionPool: inputs.mcpSessionPool,
            escalationHandler: { @Sendable [weak bridge] request in
                await bridge?.resolveCommandEscalation(request) ?? .deny
            },
            egressProxyEndpointProvider: { @Sendable [sandboxPolicyService] sessionID in
                await sandboxPolicyService.ensureEgressProxyEndpoint(for: sessionID)
            },
            tierRouter: SandboxTierRouter(),
            routingContextProvider: { @Sendable [profileStore, ociImageManager] in
                let policy = profileStore.sandboxRoutingPolicy
                let cachedReady = await ociImageManager.currentStatus().isReady
                let isReady = if cachedReady {
                    true
                } else {
                    await ociImageManager.inspectStatus().isReady
                }
                return (policy, isReady)
            },
            shadowDryRunService: inputs.ws.shadowDryRunService,
            onShadowDeltaStaged: { @Sendable [weak bridge] delta in
                await bridge?.handleShadowDeltaStaged(delta)
            },
            browserSessionRegistry: inputs.ws.browserSessionRegistry,
            zeroTrustDependencies: ZeroTrustRuntimeDependencies(
                seatbeltRuntime: inputs.ws.seatbeltRuntime,
                microVMRuntime: inputs.ws.appleContainerRuntime,
                dlpScrubber: inputs.ws.dlpScrubber,
                zeroSecretGateway: inputs.ws.zeroSecretGateway,
                auditLogger: inputs.ws.auditLogger
            ),
            homeDirectoryURL: inputs.homeURL
        )
    }

    private static func makeMCPSessionPool(
        keychain: any MCPKeychainStoring,
        bridge: RuntimeEscalationBridge,
        egressProxyService: SandboxEgressProxyService,
        auditLogger: any SecurityAuditLogging
    ) -> MCPSessionPool {
        MCPSessionPool(
            keychain: keychain,
            escalationHandler: { @Sendable [weak bridge] request in
                await bridge?.resolveMCPEscalation(request) ?? false
            },
            sessionScopedProxyEndpointProvider: { @Sendable [egressProxyService] sessionID in
                if let existing = await egressProxyService.currentEndpoint(for: sessionID) {
                    return existing
                }
                return try? await egressProxyService.start(for: sessionID)
            },
            domainAuthorizer: { @Sendable [egressProxyService] domain, port, sessionID in
                await egressProxyService.authorizeDomain(domain, port: port, sessionID: sessionID)
            },
            auditLogger: auditLogger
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
        hookDispatcher: HookPipelineDispatcher,
        catalogService: SessionCatalogService
    ) -> AgentKernel {
        let rateLimitCoordinator = LLMRateLimitThrottleCoordinator(
            dailyQuotaStore: ws.dailyQuotaStore,
            onQuotaSnapshotUpdated: { [eventBus = ws.eventBus] snapshot in
                eventBus.publishModelRateLimit(snapshot)
            }
        )
        return AgentKernel(
            scratchProvider: ws.scratchProvider,
            snapshotService: ws.snapshotService,
            hookDispatcher: hookDispatcher,
            sessionStore: ws.sessionEventStore,
            projectConfigStore: ws.projectConfigStore,
            artifactStore: ws.artifactStore,
            telemetryStore: ws.telemetryStore,
            rateLimitCoordinator: rateLimitCoordinator,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            eventBus: ws.eventBus,
            catalogService: catalogService
        )
    }

    static func makeSpeculativeRaceOrchestrator(
        shadowDryRunService: ShadowWorkspaceDryRunService,
        eventBus: AgentEventBus
    ) -> SpeculativeRaceOrchestrator {
        SpeculativeRaceOrchestrator(shadowDryRunService: shadowDryRunService) { sessionID, outcome in
            eventBus.publishDomainEvent(.speculativeRaceUpdated(sessionID: sessionID, outcome: outcome))
        }
    }
}
