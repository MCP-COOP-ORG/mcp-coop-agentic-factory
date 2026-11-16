// ABOUTME: AppComposition/AppEnvironmentContainer.swift
// ROLE: Узкая public-граница композиционного корня пакета AgenticFactoryKit для тонкой оболочки App/.
// BOUNDARIES: Запрещена утечка внутренних package-типов домена, рантайма и PresentationState в public-сигнатуры этого класса.
// CONTEXT: Корневой Composition Root приложения, связывающий фоновые сервисы, хранилища и реактивные сторы.

package import DesignSystem
package import Domain
public import Foundation
public import Observation
package import PresentationState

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
        llmKeychainStore: (any LLMKeychainStoring)? = nil,
        mcpKeychainStore: (any MCPKeychainStoring)? = nil,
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

        let workbench = WorkbenchStateContainer(
            modalRouter: ModalRouter(),
            settings: SettingsStore(
                port: LiveProjectsAndSettingsPorts.makeSettingsPort(
                    services: services,
                    coordinator: coordinator
                )
            ),
            projects: ProjectsStore(
                port: LiveProjectsAndSettingsPorts.makeProjectsPort(
                    services: services,
                    coordinator: coordinator
                )
            ),
            chatSession: ChatSessionStore(
                port: LiveChatAndComposerPorts.makeChatSessionPort(
                    services: services,
                    coordinator: coordinator
                )
            ),
            promptComposer: PromptComposerStore(
                port: LiveChatAndComposerPorts.makePromptComposerPort(
                    services: services,
                    coordinator: coordinator
                )
            ),
            orchestration: OrchestrationStore(
                port: LiveOrchestrationAndInspectorPorts.makeOrchestrationPort(
                    services: services,
                    coordinator: coordinator
                )
            ),
            sourceControl: SourceControlStore(
                port: LiveOrchestrationAndInspectorPorts.makeSourceControlPort(
                    services: services,
                    coordinator: coordinator
                )
            ),
            diagnostics: DiagnosticsStore(
                port: LiveOrchestrationAndInspectorPorts.makeDiagnosticsPort(
                    services: services,
                    coordinator: coordinator
                )
            )
        )
        coordinator.workbench = workbench

        self.services = services
        self.languageManager = services.languageManager
        self.workbench = workbench
        self.eventBinder = RuntimeEventStreamBinder(
            services: services,
            workbench: workbench
        )
    }

    /// Выполняет первичный запуск боевых адаптеров, загрузку настроек, каталога и восстановление активной сессии.
    public func bootstrap() async {
        guard !isBootstrapped else { return }

        eventBinder.start()
        await workbench.settings.load()
        languageManager.currentLanguage = workbench.settings.languageCode
        await workbench.projects.loadCatalog()

        let candidateSessionID = resolveInitialSessionID()
        if let candidateSessionID {
            workbench.projects.selectSession(candidateSessionID)
            await eventBinder.reloadSessionNow(candidateSessionID)
        } else {
            async let orchestrationInit: Void = workbench.orchestration.loadOrchestration(for: nil)
            async let composerInit: Void = workbench.promptComposer.loadAutocompleteCatalogs(for: nil)
            _ = await (orchestrationInit, composerInit)
        }

        isBootstrapped = true
    }

    /// Корректно останавливает фоновые потоки событий, MCP-пул, прокси и `AgentKernel`.
    public func shutdown() async {
        eventBinder.stop()
        workbench.modalRouter.cancelAllEscalations()
        services.activeVoiceTranscriptionTask?.cancel()
        services.activeVoiceTranscriptionTask = nil
        await services.speechService.stopTranscribing()
        await services.mcpSessionPool.disconnectAll()
        await services.sandboxPolicyService.stopEgressProxy()
        await services.kernel.shutdown(
            autoCleanEmptyScratch: services.profileStore.autoCleanEmptyScratchSessions
        )
        services.activeKernelSessionID = nil
        isBootstrapped = false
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
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
                return lhs.sessionID.uuidString < rhs.sessionID.uuidString
            }
            .first?
            .sessionID
    }
}
