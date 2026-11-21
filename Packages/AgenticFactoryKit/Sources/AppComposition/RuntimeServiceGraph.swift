// ABOUTME: AppComposition/RuntimeServiceGraph.swift
// ROLE: Боевой граф сервисов Фаз 1–2 с изолированными путями профиля, Keychain и координацией активной сессии ядра.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и прямые обращения к ~/.mcp-coop в тестах.
// CONTEXT: Модуль AppComposition пакета AgenticFactoryKit.

package import DesignSystem
package import Domain
package import EngineContext
package import EngineRuntime
package import EngineSandbox
package import Foundation
package import PlatformServices
import SystemHarness

/// Доменные ошибки связующего слоя боевых адаптеров `AppComposition`.
package enum LiveCompositionError: Error, LocalizedError, DomainErrorDescribable, Equatable {
    case sessionNotFound(UUID)
    case projectNotFound(UUID)
    case shadowDeltaNotFound(UUID)
    case mcpServerSnapshotMissing(String)
    case compactionFailed(String)
    case gitOperationFailed(String)

    private enum MessageTokens {
        static let sessionNotFoundPrefix = "Session manifest not found: "
        static let projectNotFoundPrefix = "Project configuration not found: "
        static let shadowDeltaNotFoundPrefix = "Shadow dry-run delta not found: "
        static let mcpSnapshotMissingPrefix = "MCP server snapshot missing after save: "
    }

    package var userFacingCategory: UserFacingErrorCategory {
        switch self {
        case .sessionNotFound:
            return .sessionNotFound
        case .projectNotFound:
            return .workspaceUnavailable
        case .shadowDeltaNotFound:
            return .operationFailed(detail: nil)
        case let .mcpServerSnapshotMissing(serverKey):
            return .operationFailed(detail: serverKey)
        case let .compactionFailed(reason):
            return .operationFailed(detail: reason)
        case let .gitOperationFailed(reason):
            return .gitOperationFailed(detail: reason)
        }
    }

    package var technicalErrorDetail: String? {
        errorDescription
    }

    package var errorDescription: String? {
        switch self {
        case let .sessionNotFound(id):
            return MessageTokens.sessionNotFoundPrefix + id.uuidString
        case let .projectNotFound(id):
            return MessageTokens.projectNotFoundPrefix + id.uuidString
        case let .shadowDeltaNotFound(id):
            return MessageTokens.shadowDeltaNotFoundPrefix + id.uuidString
        case let .mcpServerSnapshotMissing(serverKey):
            return MessageTokens.mcpSnapshotMissingPrefix + serverKey
        case let .compactionFailed(reason):
            return reason
        case let .gitOperationFailed(reason):
            return reason
        }
    }
}

/// Мост обратных вызовов безопасности и спекулятивных дельт между фоновым движком и `@MainActor` сторами.
final class RuntimeEscalationBridge {
    var onCommandEscalation: ((MCPUserEscalationRequest) async -> AgentEscalationResolution)?
    var onMCPServerEscalation: ((MCPUserEscalationRequest) async -> Bool)?
    var onShadowDeltaStaged: ((ShadowExecutionDelta) -> Void)?

    func resolveCommandEscalation(_ request: MCPUserEscalationRequest) async -> AgentEscalationResolution {
        await onCommandEscalation?(request) ?? .deny
    }

    func resolveMCPEscalation(_ request: MCPUserEscalationRequest) async -> Bool {
        await onMCPServerEscalation?(request) ?? false
    }

    func handleShadowDeltaStaged(_ delta: ShadowExecutionDelta) {
        onShadowDeltaStaged?(delta)
    }
}

/// Имена переменных окружения композиционного слоя `AppComposition`.
package enum CompositionEnvironmentTokens {
    package static let disableKeychain = "MCP_COOP_DISABLE_KEYCHAIN"
    static let enabledFlagNumeric = "1"
    static let enabledFlagBoolean = "true"
}

/// Сборочный контейнер боевых сервисов Фаз 1–2 и координатор активной сессии `AgentKernel`.
package final class RuntimeServiceGraph {
    package let homeDirectoryURL: URL
    package let profileRootURL: URL
    package let isKeychainDisabledByEnvironment: Bool
    package let profileStore: AppProfileStore
    package let languageManager: LanguageManager
    package let llmKeychainStore: any LLMKeychainStoring
    package let mcpKeychainStore: any MCPKeychainStoring
    package let speechService: SpeechAnalyzerService
    package let workspaceSystem: WorkspaceSystemService
    package let modelCatalogStore: ModelCatalogStore
    package let agentCatalogStore: AgentCatalogStore
    package let projectConfigStore: ProjectConfigStore
    package let eventBus: AgentEventBus
    package let sessionEventStore: JSONLSessionEventStore
    package let telemetryStore: JSONLTelemetryStore
    package let artifactStore: SessionArtifactStore
    package let scratchProvider: ScratchWorkspaceProvider
    package let snapshotService: WorkspaceSnapshotService
    package let changesScanner: WorkspaceChangesScanner
    package let diffProvider: WorkspaceFileDiffProvider
    package let revertService: WorkspaceChangesRevertService
    package let shadowDryRunService: ShadowWorkspaceDryRunService
    package let sandboxRunner: SandboxProcessRunner
    package let egressProxyService: SandboxEgressProxyService
    package let browserSessionRegistry: BrowserSessionRegistry
    package let contextGraphScanner: WorkspaceContextGraphScanner
    package let harnessScanner: WorkspaceHarnessScanner
    package let mcpSessionPool: MCPSessionPool
    package let mcpResourceAttacher: MCPResourceAttachmentService
    package let llmClient: URLSessionLLMStreamingClient
    package let decisionsClient: URLSessionLLMDecisionsClient
    package let compactionService: SessionContextCompactionService
    package let catalogService: SessionCatalogService
    package let kernel: AgentKernel
    package let turnOrchestrator: RuntimeTurnOrchestrator
    package let mcpManagementService: RuntimeMCPManagementService
    package let slashAndMentionService: RuntimeSlashAndMentionService
    package let sandboxPolicyService: RuntimeSandboxPolicyService

    let escalationBridge = RuntimeEscalationBridge()
    package var activeKernelSessionID: UUID?
    package var stagedShadowDeltasByID: [UUID: ShadowExecutionDelta] = [:]
    var activeVoiceTranscriptionTask: Task<Void, Never>?

    package init(
        profileRootURL: URL? = nil,
        userDefaults: UserDefaults = .standard,
        llmKeychainStore: (any LLMKeychainStoring)? = nil,
        mcpKeychainStore: (any MCPKeychainStoring)? = nil,
        environmentOverride: [String: String]? = nil
    ) {
        let resolvedPaths = Self.resolveProfileDirectories(
            explicitProfileRootURL: profileRootURL,
            environmentOverride: environmentOverride
        )
        let resolvedHomeURL = resolvedPaths.homeDirectoryURL
        self.homeDirectoryURL = resolvedHomeURL
        self.profileRootURL = resolvedPaths.profileRootURL

        try? SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: resolvedHomeURL)

        let profileStore = AppProfileStore(userDefaults: userDefaults)
        self.profileStore = profileStore
        self.languageManager = LanguageManager(
            profileStore: profileStore,
            defaultLanguage: profileStore.languageCode
        )

        let isKeychainDisabled = Self.isKeychainDisabled(environmentOverride: environmentOverride)
        self.isKeychainDisabledByEnvironment = isKeychainDisabled
        let sharedIsolatedKeychain = (resolvedPaths.isIsolatedOverride || isKeychainDisabled)
            ? InMemoryKeychainStore()
            : nil
        let sharedLiveKeychain = MacOSKeychainService()
        let resolvedLLMKeychain: any LLMKeychainStoring = llmKeychainStore
            ?? sharedIsolatedKeychain
            ?? sharedLiveKeychain
        let resolvedMCPKeychain: any MCPKeychainStoring = mcpKeychainStore
            ?? sharedIsolatedKeychain
            ?? sharedLiveKeychain
        self.llmKeychainStore = resolvedLLMKeychain
        self.mcpKeychainStore = resolvedMCPKeychain

        self.speechService = SpeechAnalyzerService()
        self.workspaceSystem = WorkspaceSystemService(environmentOverride: environmentOverride)
        self.modelCatalogStore = ModelCatalogStore(homeDirectoryURL: resolvedHomeURL)
        self.agentCatalogStore = AgentCatalogStore(
            homeDirectoryURL: resolvedHomeURL,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )

        let sessionsRootURL = SandboxTokens.sessionsRootURL(homeDirectoryURL: resolvedHomeURL)
        let projectsRootURL = SandboxTokens.projectsConfigRootURL(homeDirectoryURL: resolvedHomeURL)
        let telemetryRootURL = SandboxTokens.telemetryRootURL(homeDirectoryURL: resolvedHomeURL)
        let scratchRootURL = SandboxTokens.scratchRootURL(homeDirectoryURL: resolvedHomeURL)
        let worktreesRootURL = SandboxTokens.worktreesRootURL(homeDirectoryURL: resolvedHomeURL)
        let shadowRootURL = SandboxTokens.shadowWorkspacesRootURL(homeDirectoryURL: resolvedHomeURL)

        let projectConfigStore = ProjectConfigStore(projectsRootURL: projectsRootURL)
        let eventBus = AgentEventBus()
        let sessionEventStore = JSONLSessionEventStore(sessionsRootURL: sessionsRootURL)
        let telemetryStore = JSONLTelemetryStore(
            sessionsRootURL: sessionsRootURL,
            telemetryRootURL: telemetryRootURL
        )
        let artifactStore = SessionArtifactStore(sessionsRootURL: sessionsRootURL)
        let scratchProvider = ScratchWorkspaceProvider(baseSupportDirectoryURL: scratchRootURL)
        let snapshotService = WorkspaceSnapshotService(worktreesRootURL: worktreesRootURL)
        let changesScanner = WorkspaceChangesScanner()
        let diffProvider = WorkspaceFileDiffProvider()
        let revertService = WorkspaceChangesRevertService()
        let shadowDryRunService = ShadowWorkspaceDryRunService(shadowWorkspacesRootURL: shadowRootURL)
        let sandboxRunner = SandboxProcessRunner()
        let egressProxyService = SandboxEgressProxyService()
        let browserSessionRegistry = BrowserSessionRegistry(
            egressProxyService: egressProxyService,
            artifactStore: artifactStore
        )
        let contextGraphScanner = WorkspaceContextGraphScanner()
        let harnessScanner = WorkspaceHarnessScanner()

        self.projectConfigStore = projectConfigStore
        self.eventBus = eventBus
        self.sessionEventStore = sessionEventStore
        self.telemetryStore = telemetryStore
        self.artifactStore = artifactStore
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
        self.changesScanner = changesScanner
        self.diffProvider = diffProvider
        self.revertService = revertService
        self.shadowDryRunService = shadowDryRunService
        self.sandboxRunner = sandboxRunner
        self.egressProxyService = egressProxyService
        self.browserSessionRegistry = browserSessionRegistry
        self.contextGraphScanner = contextGraphScanner
        self.harnessScanner = harnessScanner

        let bridge = self.escalationBridge
        let mcpSessionPool = MCPSessionPool(
            keychain: resolvedMCPKeychain,
            escalationHandler: { @Sendable [weak bridge] request in
                await bridge?.resolveMCPEscalation(request) ?? false
            },
            egressProxyEndpointProvider: { @Sendable [egressProxyService] in
                await egressProxyService.currentEndpoint()
            }
        )
        let mcpResourceAttacher = MCPResourceAttachmentService(
            sessionPool: mcpSessionPool,
            artifactStore: artifactStore
        )
        let llmClient = URLSessionLLMStreamingClient { [eventBus] snapshot in
            eventBus.publishModelRateLimit(snapshot)
        }
        let decisionsClient = URLSessionLLMDecisionsClient()

        self.mcpSessionPool = mcpSessionPool
        self.mcpResourceAttacher = mcpResourceAttacher
        self.llmClient = llmClient
        self.decisionsClient = decisionsClient

        let hookRunner = ExternalScriptHookRunner(
            sandboxExecutor: sandboxRunner,
            trustedDigestsProvider: { @Sendable [profileStore] in
                profileStore.trustedHookDigests
            }
        )
        let hookDispatcher = HookPipelineDispatcher(externalScriptRunner: hookRunner)

        self.catalogService = SessionCatalogService(
            projectConfigStore: projectConfigStore,
            sessionStore: sessionEventStore,
            scratchProvider: scratchProvider,
            snapshotService: snapshotService
        )
        let kernel = AgentKernel(
            scratchProvider: scratchProvider,
            snapshotService: snapshotService,
            sandboxExecutor: sandboxRunner,
            hookDispatcher: hookDispatcher,
            sessionStore: sessionEventStore,
            projectConfigStore: projectConfigStore,
            artifactStore: artifactStore,
            telemetryStore: telemetryStore,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            eventBus: eventBus
        )
        self.kernel = kernel

        let compactionService = SessionContextCompactionService(
            llmClient: llmClient,
            rateLimitCoordinator: kernel.rateLimitCoordinator
        )
        self.compactionService = compactionService

        let sandboxPolicyService = RuntimeSandboxPolicyService(
            egressProxyService: egressProxyService,
            shadowDryRunService: shadowDryRunService,
            browserSessionRegistry: browserSessionRegistry,
            revertService: revertService,
            homeDirectoryURL: resolvedHomeURL
        )
        self.sandboxPolicyService = sandboxPolicyService

        self.mcpManagementService = RuntimeMCPManagementService(
            sessionPool: mcpSessionPool,
            keychainStore: resolvedMCPKeychain,
            harnessScanner: harnessScanner,
            resourceAttacher: mcpResourceAttacher,
            homeDirectoryURL: resolvedHomeURL
        )
        self.slashAndMentionService = RuntimeSlashAndMentionService(
            compactionService: compactionService,
            harnessScanner: harnessScanner,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            homeDirectoryURL: resolvedHomeURL
        )
        self.turnOrchestrator = RuntimeTurnOrchestrator(
            kernel: kernel,
            keychainStore: resolvedLLMKeychain,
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
            shadowDryRunService: shadowDryRunService,
            onShadowDeltaStaged: { @Sendable [weak bridge] delta in
                await bridge?.handleShadowDeltaStaged(delta)
            },
            browserSessionRegistry: browserSessionRegistry,
            homeDirectoryURL: resolvedHomeURL
        )
        self.bindEgressProxyDomainAuthorization()
    }

    // MARK: - Координация манифестов и активной сессии AgentKernel

    package func resolveManifest(
        for sessionID: UUID,
        fallbackSessions: [AgentSessionManifest] = []
    ) async -> AgentSessionManifest? {
        if let cached = fallbackSessions.first(where: { $0.sessionID == sessionID }) {
            return cached
        }
        return try? await sessionEventStore.loadManifest(sessionID: sessionID)
    }

    package func resolveAuthority(
        for sessionID: UUID?,
        fallbackSessions: [AgentSessionManifest] = []
    ) async -> WorkspaceAuthority? {
        guard let sessionID else { return nil }
        return await resolveManifest(for: sessionID, fallbackSessions: fallbackSessions)?.authority
    }

    package func resolveProject(
        for manifest: AgentSessionManifest?,
        fallbackProjects: [ProjectResourceConfig] = []
    ) -> ProjectResourceConfig? {
        guard let projectID = manifest?.projectID else { return nil }
        if let cached = fallbackProjects.first(where: { $0.id == projectID }) {
            return cached
        }
        return try? projectConfigStore.loadProjectConfig(id: projectID)
    }

    @discardableResult
    package func activateSessionInKernel(
        _ manifest: AgentSessionManifest,
        autoCleanPreviousEmptyScratch: Bool? = nil
    ) async -> UUID? {
        guard activeKernelSessionID != manifest.sessionID else { return nil }
        let previousSessionID = activeKernelSessionID
        let shouldClean = autoCleanPreviousEmptyScratch ?? profileStore.autoCleanEmptyScratchSessions
        guard (try? await kernel.restoreOrBootstrapSession(
            preferredSessionID: manifest.sessionID,
            title: manifest.title,
            autoCleanPreviousEmptyScratch: shouldClean
        )) != nil else {
            return nil
        }
        activeKernelSessionID = manifest.sessionID
        if shouldClean,
           let previousSessionID,
           previousSessionID != manifest.sessionID,
           (try? await sessionEventStore.loadManifest(sessionID: previousSessionID)) == nil {
            return previousSessionID
        }
        return nil
    }

    private static func isKeychainDisabled(environmentOverride: [String: String]?) -> Bool {
        let envMap = environmentOverride ?? ProcessInfo.processInfo.environment
        guard let raw = envMap[CompositionEnvironmentTokens.disableKeychain]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        else {
            return false
        }
        return raw == CompositionEnvironmentTokens.enabledFlagNumeric
            || raw == CompositionEnvironmentTokens.enabledFlagBoolean
    }

    private static func resolveProfileDirectories(
        explicitProfileRootURL: URL?,
        environmentOverride: [String: String]?
    ) -> (homeDirectoryURL: URL, profileRootURL: URL, isIsolatedOverride: Bool) {
        let envMap = environmentOverride ?? ProcessInfo.processInfo.environment
        let envPath = envMap[KeychainServiceTokens.envKeyProfileRootOverride]
        let customURL = explicitProfileRootURL
            ?? envPath.map { URL(fileURLWithPath: $0, isDirectory: true) }

        guard let customURL else {
            let realHome = FileManager.default.homeDirectoryForCurrentUser
            return (
                homeDirectoryURL: realHome,
                profileRootURL: SandboxTokens.userProfileRootURL(homeDirectoryURL: realHome),
                isIsolatedOverride: false
            )
        }

        if customURL.lastPathComponent == SandboxTokens.userProfileRootFolderName {
            return (
                homeDirectoryURL: customURL.deletingLastPathComponent(),
                profileRootURL: customURL,
                isIsolatedOverride: true
            )
        }
        return (
            homeDirectoryURL: customURL,
            profileRootURL: SandboxTokens.userProfileRootURL(homeDirectoryURL: customURL),
            isIsolatedOverride: true
        )
    }
}
