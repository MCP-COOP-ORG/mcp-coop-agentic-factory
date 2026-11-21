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

/// Доменные ошибки связующего слоя боевых адаптеров `AppComposition`.
enum LiveCompositionError: Error, LocalizedError, DomainErrorDescribable, Equatable {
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
    // periphery:ignore
    package let profileRootURL: URL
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
    // periphery:ignore
    package let telemetryStore: JSONLTelemetryStore
    package let artifactStore: SessionArtifactStore
    // periphery:ignore
    package let scratchProvider: ScratchWorkspaceProvider
    // periphery:ignore
    package let snapshotService: WorkspaceSnapshotService
    package let changesScanner: WorkspaceChangesScanner
    package let diffProvider: WorkspaceFileDiffProvider
    // periphery:ignore
    package let revertService: WorkspaceChangesRevertService
    package let shadowDryRunService: ShadowWorkspaceDryRunService
    package let sandboxRunner: SandboxProcessRunner
    package let egressProxyService: SandboxEgressProxyService
    package let browserSessionRegistry: BrowserSessionRegistry
    package let contextGraphScanner: WorkspaceContextGraphScanner
    package let harnessScanner: WorkspaceHarnessScanner
    package let mcpSessionPool: MCPSessionPool
    // periphery:ignore
    package let llmClient: URLSessionLLMStreamingClient
    // periphery:ignore
    package let decisionsClient: URLSessionLLMDecisionsClient
    // periphery:ignore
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
        llmKeychainStore: any LLMKeychainStoring? = nil,
        mcpKeychainStore: any MCPKeychainStoring? = nil,
        environmentOverride: [String: String]? = nil
    ) {
        let core = Self.bootstrapCore(
            profileRootURL: profileRootURL,
            userDefaults: userDefaults,
            llmKeychainStore: llmKeychainStore,
            mcpKeychainStore: mcpKeychainStore,
            environmentOverride: environmentOverride
        )
        self.homeDirectoryURL = core.homeURL
        self.profileRootURL = core.profileRootURL
        self.profileStore = core.profileStore
        self.languageManager = core.languageManager
        self.llmKeychainStore = core.llmKeychain
        self.mcpKeychainStore = core.mcpKeychain

        let ws = Self.makeWorkspaceServices(homeURL: core.homeURL, environmentOverride: environmentOverride)
        self.speechService = ws.speechService
        self.workspaceSystem = ws.workspaceSystem
        self.modelCatalogStore = ws.modelCatalogStore
        self.agentCatalogStore = ws.agentCatalogStore
        self.projectConfigStore = ws.projectConfigStore
        self.eventBus = ws.eventBus
        self.sessionEventStore = ws.sessionEventStore
        self.telemetryStore = ws.telemetryStore
        self.artifactStore = ws.artifactStore
        self.scratchProvider = ws.scratchProvider
        self.snapshotService = ws.snapshotService
        self.changesScanner = ws.changesScanner
        self.diffProvider = ws.diffProvider
        self.revertService = ws.revertService
        self.shadowDryRunService = ws.shadowDryRunService
        self.sandboxRunner = ws.sandboxRunner
        self.egressProxyService = ws.egressProxyService
        self.browserSessionRegistry = ws.browserSessionRegistry
        self.contextGraphScanner = ws.contextGraphScanner
        self.harnessScanner = ws.harnessScanner

        let exec = Self.makeExecutionBundle(
            ws: ws,
            keychains: (core.llmKeychain, core.mcpKeychain),
            profileStore: core.profileStore,
            bridge: self.escalationBridge,
            homeURL: core.homeURL
        )
        self.mcpSessionPool = exec.mcpSessionPool
        self.llmClient = exec.llmClient
        self.decisionsClient = exec.decisionsClient
        self.catalogService = exec.catalogService
        self.kernel = exec.kernel
        self.compactionService = exec.compactionService
        self.sandboxPolicyService = exec.sandboxPolicyService
        self.mcpManagementService = exec.mcpManagementService
        self.slashAndMentionService = exec.slashAndMentionService
        self.turnOrchestrator = exec.turnOrchestrator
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
        // swiftlint:disable:next discouraged_optional_boolean
        autoCleanPreviousEmptyScratch: Bool? = nil
    ) async -> UUID? {
        guard activeKernelSessionID != manifest.sessionID else { return nil }
        let previousSessionID = activeKernelSessionID
        let shouldClean = autoCleanPreviousEmptyScratch ?? profileStore.autoCleanEmptyScratchSessions
        guard await (try? kernel.restoreOrBootstrapSession(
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
           await (try? sessionEventStore.loadManifest(sessionID: previousSessionID)) == nil {
            return previousSessionID
        }
        return nil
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
