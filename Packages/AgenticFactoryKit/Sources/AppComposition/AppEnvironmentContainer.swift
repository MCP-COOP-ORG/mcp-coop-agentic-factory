// ABOUTME: AppComposition/AppEnvironmentContainer.swift
// ROLE: Узкая public-граница композиционного корня пакета AgenticFactoryKit для тонкой оболочки App/.
// BOUNDARIES: Запрещена утечка внутренних package-типов домена, рантайма и PresentationState в public-сигнатуры этого класса.
// CONTEXT: Корневой Composition Root приложения, связывающий фоновые сервисы, хранилища и реактивные сторы.

public import Foundation
public import Observation
package import DesignSystem
package import Domain
package import PresentationState
import FeatureTerminal

/// Корневой контейнер окружения приложения, связывающий фоновые сервисы и реактивные сторы.
@Observable
public final class AppEnvironmentContainer {
    public private(set) var isBootstrapped: Bool = false

    @ObservationIgnored package let services: RuntimeServiceGraph
    package let languageManager: LanguageManager
    package let workbench: WorkbenchStateContainer
    @ObservationIgnored package let eventBinder: RuntimeEventStreamBinder

    public convenience init(profileRootURL: URL? = nil) {
        self.init(
            profileRootURL: profileRootURL,
            userDefaults: .standard,
            llmKeychainStore: nil,
            mcpKeychainStore: nil,
            environmentOverride: nil
        )
    }

    package init(
        profileRootURL: URL? = nil,
        userDefaults: UserDefaults = .standard,
        llmKeychainStore: any LLMKeychainStoring? = nil,
        mcpKeychainStore: any MCPKeychainStoring? = nil,
        environmentOverride: [String: String]? = nil
    ) {
        AppSystemDefaults.configureToolTipDelay(in: userDefaults)

        let services = RuntimeServiceGraph(
            profileRootURL: profileRootURL,
            userDefaults: userDefaults,
            llmKeychainStore: llmKeychainStore,
            mcpKeychainStore: mcpKeychainStore,
            environmentOverride: environmentOverride
        )
        let coordinator = WorkbenchCoordinatorBox()
        services.securityPolicyBox.coordinator = coordinator
        coordinator.onEvictTerminalSession = { TerminalSessionPool.shared.evictSession($0) }
        let workbench = Self.makeWorkbench(services: services, coordinator: coordinator)
        coordinator.workbench = workbench

        self.services = services
        self.languageManager = services.languageManager
        self.workbench = workbench
        self.eventBinder = RuntimeEventStreamBinder(
            services: services,
            workbench: workbench
        )
    }

    /// Выполняет двухфазный запуск: быстрый подъём каталога проектов и настроек профиля, затем фоновая догрузка прошлой
    /// сессии без блокировки UI.
    public func bootstrap(awaitSessionHydration: Bool = true) async {
        guard !isBootstrapped else { return }

        eventBinder.start()

        async let settingsLoad: Void = workbench.settings.load()
        async let projectsLoad: Void = workbench.projects.loadCatalog()
        async let zeroSecretWarmup: Void = RuntimeServiceGraph.refreshZeroSecretBindingsOffMainActor(
            gateway: services.zeroSecretGateway,
            mcpKeychain: services.mcpKeychainStore
        )
        _ = await (settingsLoad, projectsLoad, zeroSecretWarmup)
        languageManager.currentLanguage = workbench.settings.languageCode

        if let candidateSessionID = resolveInitialSessionID() {
            workbench.projects.selectSession(candidateSessionID)
        } else {
            eventBinder.scheduleIdleCatalogHydration()
        }

        isBootstrapped = true

        if awaitSessionHydration {
            await eventBinder.waitForPendingSessionReload()
        }
    }

    /// Ожидает завершения текущей фоновой догрузки выбранной сессии (используется в интеграционных тестах).
    public func waitForPendingSessionHydration() async {
        await eventBinder.waitForPendingSessionReload()
    }

    /// Корректно останавливает фоновые потоки событий, MCP-пул, прокси и `AgentKernel`.
    public func shutdown() async {
        eventBinder.stop()
        workbench.modalRouter.cancelAllEscalations()
        services.activeVoiceTranscriptionTask?.cancel()
        services.activeVoiceTranscriptionTask = nil
        await services.speechService.stopTranscribing()
        TerminalSessionPool.shared.evictAll()
        await services.sandboxPolicyService.cleanupAllBrowserSessions()
        await services.mcpSessionPool.disconnectAll()
        await services.sandboxPolicyService.stopEgressProxy()
        await services.appleContainerRuntime.shutdownAll()
        await services.kernel.shutdown(
            autoCleanEmptyScratch: services.profileStore.autoCleanEmptyScratchSessions
        )
        isBootstrapped = false
    }

    private static func makeWorkbench(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> WorkbenchStateContainer {
        let errorFormatter: PresentationErrorFormatter = { [languageManager = services.languageManager] error in
            AppStrings.domainErrorMessage(error, manager: languageManager)
        }
        return WorkbenchStateContainer(
            modalRouter: ModalRouter(),
            settings: SettingsStore(
                initialSnapshot: makeInitialSettingsSnapshot(from: services),
                port: LiveProjectsAndSettingsPorts.makeSettingsPort(services: services, coordinator: coordinator),
                formatError: errorFormatter
            ),
            projects: ProjectsStore(
                port: LiveProjectsAndSettingsPorts.makeProjectsPort(services: services, coordinator: coordinator),
                formatError: errorFormatter
            ),
            chatSession: ChatSessionStore(
                port: LiveChatAndComposerPorts.makeChatSessionPort(services: services, coordinator: coordinator),
                formatError: errorFormatter
            ),
            promptComposer: PromptComposerStore(
                port: LiveChatAndComposerPorts.makePromptComposerPort(services: services, coordinator: coordinator)
            ),
            orchestration: OrchestrationStore(
                port: LiveOrchestrationAndInspectorPorts.makeOrchestrationPort(
                    services: services,
                    coordinator: coordinator
                ),
                formatError: errorFormatter
            ),
            sourceControl: SourceControlStore(
                port: LiveOrchestrationAndInspectorPorts.makeSourceControlPort(
                    services: services,
                    coordinator: coordinator
                ),
                formatError: errorFormatter
            ),
            diagnostics: DiagnosticsStore(
                port: LiveOrchestrationAndInspectorPorts.makeDiagnosticsPort(
                    services: services,
                    coordinator: coordinator
                ),
                formatError: errorFormatter
            ),
            browserSession: BrowserSessionStore(
                port: LiveOrchestrationAndInspectorPorts.makeBrowserSessionPort(
                    services: services,
                    coordinator: coordinator
                ),
                formatError: errorFormatter
            )
        )
    }

    private static func makeInitialSettingsSnapshot(from services: RuntimeServiceGraph) -> SettingsSnapshot {
        let profile = services.profileStore
        return SettingsSnapshot(
            themeMode: profile.themeMode,
            languageCode: profile.languageCode,
            engineeringMode: profile.engineeringMode,
            contextGraphMode: profile.contextGraphMode,
            apiRateLimitMode: profile.apiRateLimitMode,
            sandboxRoutingPolicy: profile.sandboxRoutingPolicy,
            autoCleanEmptyScratchSessions: profile.autoCleanEmptyScratchSessions,
            externalIDE: profile.externalIDE
        )
    }

    private func resolveInitialSessionID() -> UUID? {
        let availableSessions = workbench.projects.sessions
        if let savedID = services.profileStore.lastActiveSessionID,
           availableSessions.contains(where: { $0.sessionID == savedID && !$0.isArchived }) {
            return savedID
        }
        return availableSessions
            .filter { !$0.isArchived }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned {
                    return lhs.isPinned && !rhs.isPinned
                }
                if lhs.updatedAt != rhs.updatedAt {
                    return lhs.updatedAt > rhs.updatedAt
                }
                return lhs.sessionID.uuidString < rhs.sessionID.uuidString
            }
            .first?
            .sessionID
    }
}
