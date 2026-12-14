// ABOUTME: AppComposition/RuntimeServiceGraph.swift
// ROLE: Боевой граф сервисов с изолированными путями профиля, Keychain и координацией активной сессии ядра.
// BOUNDARIES: Запрещены публичные объявления (public), UI-вёрстка SwiftUI и прямые обращения к ~/.mcp-coop в тестах.
// CONTEXT: Инициализирует и удерживает все долгоживущие сервисы движка, хранилища сессий и адаптеры портов.

package import DesignSystem
package import Domain
package import EngineContext
package import EngineRuntime
package import EngineSandbox
package import Foundation
package import PlatformServices

/// Доменные ошибки связующего слоя боевых адаптеров `AppComposition`.
enum LiveCompositionError: Error, LocalizedError, DomainErrorDescribable, Equatable {
    case sessionNotFound(UUID)
    case projectNotFound(UUID)
    case shadowDeltaNotFound(UUID)
    case mcpServerSnapshotMissing(String)
    case compactionFailed(String)
    case gitOperationFailed(String)
    case turnFailed(String)

    private enum MessageTokens {
        static let sessionNotFoundPrefix = "Session manifest not found: "
        static let projectNotFoundPrefix = "Project configuration not found: "
        static let shadowDeltaNotFoundPrefix = "Shadow dry-run delta not found: "
        static let mcpSnapshotMissingPrefix = "MCP server snapshot missing after save: "
    }

    var userFacingCategory: UserFacingErrorCategory {
        switch self {
        case .sessionNotFound:
            .sessionNotFound
        case .projectNotFound:
            .workspaceUnavailable
        case .shadowDeltaNotFound:
            .operationFailed(detail: nil)
        case let .mcpServerSnapshotMissing(serverKey):
            .operationFailed(detail: serverKey)
        case let .compactionFailed(reason):
            .operationFailed(detail: reason)
        case let .gitOperationFailed(reason):
            .gitOperationFailed(detail: reason)
        case let .turnFailed(reason):
            .operationFailed(detail: reason)
        }
    }

    var technicalErrorDetail: String? {
        errorDescription
    }

    var errorDescription: String? {
        switch self {
        case let .sessionNotFound(id):
            MessageTokens.sessionNotFoundPrefix + id.uuidString
        case let .projectNotFound(id):
            MessageTokens.projectNotFoundPrefix + id.uuidString
        case let .shadowDeltaNotFound(id):
            MessageTokens.shadowDeltaNotFoundPrefix + id.uuidString
        case let .mcpServerSnapshotMissing(serverKey):
            MessageTokens.mcpSnapshotMissingPrefix + serverKey
        case let .compactionFailed(reason):
            reason
        case let .gitOperationFailed(reason):
            reason
        case let .turnFailed(reason):
            reason
        }
    }
}

/// Ссылка на координатор рабочего пространства для ленивого чтения активной политики безопасности браузера.
final class RuntimeSecurityPolicyBox {
    weak var coordinator: WorkbenchCoordinatorBox?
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
    package let profileStore: any AppProfileStoring
    package let languageManager: LanguageManager
    package let llmKeychainStore: any LLMKeychainStoring
    package let mcpKeychainStore: any MCPKeychainStoring
    package let speechService: SpeechAnalyzerService
    package let workspaceSystem: WorkspaceSystemService
    package let modelCatalogStore: ModelCatalogStore
    package let agentCatalogStore: AgentCatalogStore
    package let projectConfigStore: ProjectConfigStore
    package let eventBus: AgentEventBus
    package let dailyQuotaStore: ModelDailyQuotaStore
    package let sessionEventStore: JSONLSessionEventStore
    package let artifactStore: any SessionArtifactStoring
    package let changesScanner: WorkspaceChangesScanner
    package let diffProvider: WorkspaceFileDiffProvider
    package let shadowDryRunService: ShadowWorkspaceDryRunService
    package let sandboxRunner: SandboxProcessRunner
    package let ociImageManager: OCIImageManager
    package let appleContainerRuntime: AppleContainerSandboxRuntime
    package let auditLogger: SecurityAuditLedgerStore
    package let zeroSecretGateway: ZeroSecretGatewayService
    package let egressProxyService: SandboxEgressProxyService
    let securityPolicyBox: RuntimeSecurityPolicyBox
    package let browserSessionRegistry: BrowserSessionRegistry
    package let contextGraphScanner: WorkspaceContextGraphScanner
    package let harnessScanner: WorkspaceHarnessScanner
    package let mcpSessionPool: MCPSessionPool
    package let catalogService: SessionCatalogService
    package let kernel: AgentKernel
    package let turnOrchestrator: RuntimeTurnOrchestrator
    package let mcpManagementService: RuntimeMCPManagementService
    package let slashAndMentionService: RuntimeSlashAndMentionService
    package let sandboxPolicyService: RuntimeSandboxPolicyService
    package let egressPolicyCoordinator: EgressPolicyCoordinator
    package let modelReadinessProbeService: ModelReadinessProbeService
    package let evalGoldenCaseStore: EvalGoldenCaseStore
    package let harnessRegressionGuardService: HarnessRegressionGuardService
    package let projectLessonStore: ProjectLessonMemoryStore
    package let ambientRoutineScheduler: AmbientRoutineScheduler
    package let speculativeRaceOrchestrator: SpeculativeRaceOrchestrator
    package let updateEngine: SparkleUpdateEngine
    package let feedbackService: FeedbackService

    let escalationBridge = RuntimeEscalationBridge()
    package var stagedShadowDeltasByID: [UUID: ShadowExecutionDelta] = [:]
    var activeVoiceTranscriptionTask: Task<Void, Never>?
    var updateStatusTask: Task<Void, Never>?

    package init(
        profileRootURL: URL? = nil,
        userDefaults: UserDefaults = .standard,
        llmKeychainStore: any LLMKeychainStoring? = nil,
        mcpKeychainStore: any MCPKeychainStoring? = nil,
        environmentOverride: [String: String]? = nil
    ) {
        let core = Self.bootstrapCore(
            profileRootURL: profileRootURL, userDefaults: userDefaults, llmKeychainStore: llmKeychainStore,
            mcpKeychainStore: mcpKeychainStore, environmentOverride: environmentOverride
        )
        self.homeDirectoryURL = core.homeURL
        self.profileStore = core.profileStore
        self.languageManager = core.languageManager
        self.llmKeychainStore = core.llmKeychain
        self.mcpKeychainStore = core.mcpKeychain

        let ws = Self.makeWorkspaceServices(
            homeURL: core.homeURL, mcpKeychain: core.mcpKeychain, profileStore: core.profileStore,
            environmentOverride: environmentOverride, escalationBridge: escalationBridge
        )
        self.speechService = ws.speechService
        self.workspaceSystem = ws.workspaceSystem
        self.modelCatalogStore = ws.modelCatalogStore
        self.agentCatalogStore = ws.agentCatalogStore
        self.projectConfigStore = ws.projectConfigStore
        self.eventBus = ws.eventBus
        self.dailyQuotaStore = ws.dailyQuotaStore
        self.sessionEventStore = ws.sessionEventStore
        self.artifactStore = ws.artifactStore
        self.changesScanner = ws.changesScanner
        self.diffProvider = ws.diffProvider
        self.shadowDryRunService = ws.shadowDryRunService
        self.sandboxRunner = ws.sandboxRunner
        self.ociImageManager = ws.ociImageManager
        self.appleContainerRuntime = ws.appleContainerRuntime
        self.auditLogger = ws.auditLogger
        self.zeroSecretGateway = ws.zeroSecretGateway
        self.egressProxyService = ws.egressProxyService
        self.securityPolicyBox = ws.securityPolicyBox
        self.browserSessionRegistry = ws.browserSessionRegistry
        self.contextGraphScanner = ws.contextGraphScanner
        self.harnessScanner = ws.harnessScanner

        let exec = Self.makeExecutionBundle(ws: ws, core: core, bridge: escalationBridge)
        self.mcpSessionPool = exec.mcpSessionPool
        self.catalogService = exec.catalogService
        self.kernel = exec.kernel
        self.sandboxPolicyService = exec.sandboxPolicyService
        self.mcpManagementService = exec.mcpManagementService
        self.slashAndMentionService = exec.slashAndMentionService
        self.turnOrchestrator = exec.turnOrchestrator
        self.egressPolicyCoordinator = Self.makeEgressPolicyCoordinator(ws: ws, exec: exec, bridge: escalationBridge)
        let evalAndAmbient = Self.makeEvalAndAmbientServices(core: core, ws: ws, exec: exec)
        self.modelReadinessProbeService = evalAndAmbient.modelReadinessProbeService
        self.evalGoldenCaseStore = evalAndAmbient.evalGoldenCaseStore
        self.harnessRegressionGuardService = evalAndAmbient.harnessRegressionGuardService
        self.projectLessonStore = evalAndAmbient.projectLessonStore
        self.ambientRoutineScheduler = evalAndAmbient.ambientRoutineScheduler
        self.speculativeRaceOrchestrator = evalAndAmbient.speculativeRaceOrchestrator
        self.updateEngine = SparkleUpdateEngine(userDefaults: userDefaults)
        self.feedbackService = FeedbackService(userDefaults: userDefaults)
        self.bindEgressProxyDomainAuthorization()
    }

    private struct EvalAndAmbientBundle {
        let modelReadinessProbeService: ModelReadinessProbeService
        let evalGoldenCaseStore: EvalGoldenCaseStore
        let harnessRegressionGuardService: HarnessRegressionGuardService
        let projectLessonStore: ProjectLessonMemoryStore
        let ambientRoutineScheduler: AmbientRoutineScheduler
        let speculativeRaceOrchestrator: SpeculativeRaceOrchestrator
    }

    private static func makeEvalAndAmbientServices(
        core: CoreBootstrapBundle,
        ws: WorkspaceServicesBundle,
        exec: RuntimeExecutionBundle
    ) -> EvalAndAmbientBundle {
        let evalGoldenCaseStore = makeEvalGoldenCaseStore(
            homeURL: core.homeURL,
            autoCaptureEnabled: core.profileStore.autoCaptureEvalCases
        )
        let evalBaselineStore = EvalBaselinePersistenceStore(homeDirectoryURL: core.homeURL)
        return EvalAndAmbientBundle(
            modelReadinessProbeService: makeModelReadinessProbeService(
                eventBus: ws.eventBus,
                llmKeychain: core.llmKeychain
            ),
            evalGoldenCaseStore: evalGoldenCaseStore,
            harnessRegressionGuardService: HarnessRegressionGuardService(
                goldenCaseStore: evalGoldenCaseStore,
                baselineStore: evalBaselineStore
            ),
            projectLessonStore: makeProjectLessonStore(homeURL: core.homeURL, dlpScrubber: ws.dlpScrubber),
            ambientRoutineScheduler: makeAmbientRoutineScheduler(kernel: exec.kernel, eventBus: ws.eventBus),
            speculativeRaceOrchestrator: makeSpeculativeRaceOrchestrator(
                shadowDryRunService: ws.shadowDryRunService,
                eventBus: ws.eventBus
            )
        )
    }

    private static func makeEvalGoldenCaseStore(
        homeURL: URL,
        autoCaptureEnabled: Bool
    ) -> EvalGoldenCaseStore {
        EvalGoldenCaseStore(
            storageURL: EvalGoldenCaseStore.defaultStorageURL(homeDirectoryURL: homeURL),
            autoCaptureEnabled: autoCaptureEnabled
        )
    }

    private static func makeProjectLessonStore(
        homeURL: URL,
        dlpScrubber: OutputDLPScrubber
    ) -> ProjectLessonMemoryStore {
        ProjectLessonMemoryStore(
            memoryRootURL: ProjectLessonMemoryStore.defaultMemoryRootURL(homeDirectoryURL: homeURL),
            dlpScrubber: dlpScrubber
        )
    }

    private static func makeAmbientRoutineScheduler(
        kernel: AgentKernel,
        eventBus: AgentEventBus
    ) -> AmbientRoutineScheduler {
        AmbientRoutineScheduler(
            isUserTurnActive: { await kernel.hasAnyExecutingTurn },
            onStatusChanged: { projectID, status in
                eventBus.publishDomainEvent(.ambientRoutineStatusChanged(projectID: projectID, status: status))
            }
        )
    }

    private static func makeModelReadinessProbeService(
        eventBus: AgentEventBus,
        llmKeychain: any LLMKeychainStoring
    ) -> ModelReadinessProbeService {
        ModelReadinessProbeService(
            streamingClient: URLSessionLLMStreamingClient { snapshot in
                eventBus.publishModelRateLimit(snapshot)
            },
            decisionsClient: URLSessionLLMDecisionsClient(),
            keychainStore: llmKeychain
        )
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

    package func resolveProjectRootURL(
        for sessionID: UUID?,
        fallbackSessions: [AgentSessionManifest] = [],
        fallbackProject: ProjectResourceConfig? = nil
    ) async -> URL? {
        if let authority = await resolveAuthority(for: sessionID, fallbackSessions: fallbackSessions) {
            return authority.projectRootDirectoryURL
        }
        if let fallbackProject {
            return URL(fileURLWithPath: fallbackProject.rootDirectoryPath, isDirectory: true)
        }
        return nil
    }

    @discardableResult
    package func ensureSessionBootstrapped(
        _ manifest: AgentSessionManifest,
        // swiftlint:disable:next discouraged_optional_boolean
        autoCleanPreviousEmptyScratch: Bool? = nil
    ) async -> UUID? {
        if await kernel.sessions[manifest.sessionID] != nil {
            await kernel.touchSessionAccess(manifest.sessionID)
            return nil
        }
        let shouldClean = autoCleanPreviousEmptyScratch ?? profileStore.autoCleanEmptyScratchSessions
        guard await (try? kernel.restoreOrBootstrapSession(
            preferredSessionID: manifest.sessionID,
            title: manifest.title,
            autoCleanPreviousEmptyScratch: shouldClean
        )) != nil, shouldClean else { return nil }
        return await kernel.consumeLastCleanedEmptyScratchSessionID()
    }

    @concurrent
    static func bootstrapUserEnvironmentOffMainActor(
        homeDirectoryURL: URL,
        shadowDryRunService: ShadowWorkspaceDryRunService
    ) async {
        try? SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: homeDirectoryURL)
        await shadowDryRunService.cleanupOrphanedShadowWorkspaces()
    }

    static func isKeychainDisabled(environmentOverride: [String: String]?) -> Bool {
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

    static func resolveProfileDirectories(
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
