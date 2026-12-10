// ABOUTME: PresentationStateTests/ModalAndSettingsStoresTests.swift
// ROLE: Модульные тесты FIFO-очереди эскалаций ModalRouter и реактивных мутаций SettingsStore.
// BOUNDARIES: Запрещены обращения к диску, Keychain, UserDefaults и сетевым сокетам.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
import PresentationState
import Testing

private enum ModalAndSettingsTestTokens {
    static let commandLine = "rm -rf build/cache"
    static let classifierReason = "Destructive directory removal requires confirmation."
    static let hookID = "hook.pre-commit"
    static let hookTitle = "Pre-Commit Verify"
    static let hookScriptPath = "/tmp/hooks/pre-commit.sh"
    static let hookSHA256 = "deadbeefcafebabe"
    static let mcpServerID = "github"
    static let mcpServerTitle = "GitHub MCP"
    static let mcpToolName = "delete_branch"
    static let mcpArgsSummary = "{\"branch\":\"temp\"}"
    static let diffInitialFilePath = "Sources/App.swift"
    static let bannerCode = "LLM_QUOTA"
    static let bannerTitle = "Rate Limit Reached"
    static let bannerMessage = "Switching to secondary provider."
    static let customModelTitle = "DeepSeek R1"
    static let customModelIdentifier = "deepseek/deepseek-r1"
    static let sampleAPIKey = "  sk-test-secret-key-01  "
    static let trimmedAPIKey = "sk-test-secret-key-01"
    static let persistenceFailureText = "Simulated profile write failure"
}

private struct SimulatedSettingsFailure: LocalizedError {
    let message: String
    var errorDescription: String? {
        message
    }
}

@Suite("ModalRouter & SettingsStore Reactive State")
struct ModalAndSettingsStoresTests {
    @Test
    func `ModalRouter resolves concurrent escalations in strict FIFO order without overwriting`() {
        let router = ModalRouter()
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let cmdRequest = WorkbenchEscalationRequest.commandPermission(
            sessionID: sessionID,
            commandLine: ModalAndSettingsTestTokens.commandLine,
            verdict: .ask(reason: ModalAndSettingsTestTokens.classifierReason)
        )
        let hookDescriptor = AgentHookDescriptor(
            id: ModalAndSettingsTestTokens.hookID,
            eventKind: .preToolUse,
            title: ModalAndSettingsTestTokens.hookTitle,
            source: .externalScript(scriptPath: ModalAndSettingsTestTokens.hookScriptPath, expectedSHA256: nil)
        )
        let hookRequest = WorkbenchEscalationRequest.untrustedHook(
            sessionID: sessionID, hook: hookDescriptor, actualSHA256: ModalAndSettingsTestTokens.hookSHA256
        )
        let mcpRequest = WorkbenchEscalationRequest.mcp(
            MCPUserEscalationRequest(
                serverID: ModalAndSettingsTestTokens.mcpServerID,
                serverTitle: ModalAndSettingsTestTokens.mcpServerTitle,
                kind: .destructiveToolConfirmation(
                    toolName: ModalAndSettingsTestTokens.mcpToolName,
                    argumentsSummary: ModalAndSettingsTestTokens.mcpArgsSummary
                )
            )
        )
        var resolvedPairs: [(UUID, AgentEscalationResolution)] = []
        router.enqueueEscalation(cmdRequest) { resolvedPairs.append((cmdRequest.id, $0)) }
        router.enqueueEscalation(hookRequest) { resolvedPairs.append((hookRequest.id, $0)) }
        router.enqueueEscalation(mcpRequest) { resolvedPairs.append((mcpRequest.id, $0)) }
        // Повторная постановка того же ID коалесцирует обработчики без дублирования диалога.
        router.enqueueEscalation(cmdRequest) { resolvedPairs.append((cmdRequest.id, $0)) }
        #expect(router.escalationQueueCount == 3)
        #expect(router.pendingEscalation == cmdRequest)
        router.resolveActiveEscalation(.approveOnce)
        #expect(router.escalationQueueCount == 2)
        #expect(router.pendingEscalation == hookRequest)
        router.resolveActiveEscalation(.allowForProject)
        #expect(router.escalationQueueCount == 1)
        #expect(router.pendingEscalation == mcpRequest)
        router.resolveActiveEscalation(.deny)
        #expect(router.escalationQueueCount == 0)
        #expect(router.pendingEscalation == nil)
        #expect(resolvedPairs.count == 4)
        #expect(resolvedPairs[0] == (cmdRequest.id, .approveOnce))
        #expect(resolvedPairs[1] == (cmdRequest.id, .approveOnce))
        #expect(resolvedPairs[2] == (hookRequest.id, .allowForProject))
        #expect(resolvedPairs[3] == (mcpRequest.id, .deny))
    }

    @Test
    func `ModalRouter cancels escalation by ID and resolves allowForSession`() {
        let router = ModalRouter()
        let sessionID = PresentationPreviewSeeds.projectSessionID
        let first = WorkbenchEscalationRequest.commandPermission(
            sessionID: sessionID,
            commandLine: ModalAndSettingsTestTokens.commandLine,
            verdict: .ask(reason: ModalAndSettingsTestTokens.classifierReason)
        )
        let second = WorkbenchEscalationRequest.mcp(
            MCPUserEscalationRequest(
                serverID: ModalAndSettingsTestTokens.mcpServerID,
                serverTitle: ModalAndSettingsTestTokens.mcpServerTitle,
                kind: .destructiveToolConfirmation(
                    toolName: ModalAndSettingsTestTokens.mcpToolName,
                    argumentsSummary: ModalAndSettingsTestTokens.mcpArgsSummary
                )
            )
        )
        var results: [(UUID, AgentEscalationResolution)] = []
        router.enqueueEscalation(first) { results.append((first.id, $0)) }
        router.enqueueEscalation(second) { results.append((second.id, $0)) }

        router.cancelEscalation(id: first.id, defaultResolution: .deny)
        #expect(router.escalationQueueCount == 1)
        #expect(router.pendingEscalation == second)

        router.resolveActiveEscalation(.allowForSession)
        #expect(router.escalationQueueCount == 0)
        #expect(results.count == 2)
        #expect(results[0] == (first.id, .deny))
        #expect(results[1] == (second.id, .allowForSession))
    }

    @Test
    func `ModalRouter manages modal sheet destinations and alert banners cleanly`() {
        let router = ModalRouter()
        let sessionID = PresentationPreviewSeeds.projectSessionID

        router.present(.settings())
        #expect(router.activeSheet == .settings())
        #expect(router.activeSheet == .settings(.general))
        #expect(router.activeSheet?.id == "modal.settings")

        let modelID = PresentationPreviewSeeds.thinkingModelID
        let projectID = UUID()
        let deepLinks: [SettingsSection] = [
            .general,
            .appearance,
            .models(editingModelID: modelID),
            .connectors(editingServerKey: "git"),
            .project(id: projectID),
            .conversations
        ]
        for section in deepLinks {
            let destination = WorkbenchModalDestination.settings(section)
            router.present(destination)
            #expect(router.activeSheet == destination)
            #expect(destination.id == "modal.settings")
        }

        let diffSheet = WorkbenchModalDestination.diffViewer(
            sessionID: sessionID,
            initialFilePath: ModalAndSettingsTestTokens.diffInitialFilePath
        )
        router.present(diffSheet)
        #expect(router.activeSheet == diffSheet)

        router.dismissSheet()
        #expect(router.activeSheet == nil)

        let banner = WorkbenchAlertBanner(
            severity: .warning,
            code: ModalAndSettingsTestTokens.bannerCode,
            title: ModalAndSettingsTestTokens.bannerTitle,
            message: ModalAndSettingsTestTokens.bannerMessage
        )
        router.showBanner(banner)
        #expect(router.activeBanner == banner)

        router.dismissBanner()
        #expect(router.activeBanner == nil)
    }

    @Test
    func `SettingsStore loads previewMock, persists preferences, manages API keys, and rolls back on error`() async {
        let previewStore = SettingsStore.previewMock()
        #expect(previewStore.themeMode == .dark)
        #expect(previewStore.models.count == 3)
        #expect(previewStore.configuredAPIKeyModelIDs.contains(PresentationPreviewSeeds.thinkingModelID))

        final class HarnessBox {
            var savedThemes: [AppThemeMode] = []
            var savedKeys: [UUID: String] = [:]
            var shouldFailRateLimitSave = true
        }
        let harness = HarnessBox()

        var port = SettingsActionPort.noop
        port.loadSettings = { .previewSample }
        port.saveThemeMode = { harness.savedThemes.append($0) }
        port.saveAPIRateLimitMode = { _ in
            if harness.shouldFailRateLimitSave {
                throw SimulatedSettingsFailure(message: ModalAndSettingsTestTokens.persistenceFailureText)
            }
        }
        port.saveAPIKey = { modelID, key in harness.savedKeys[modelID] = key }
        port.deleteAPIKey = { modelID in harness.savedKeys.removeValue(forKey: modelID) }
        port.hasAPIKey = { modelID in harness.savedKeys[modelID] != nil }

        let store = SettingsStore(port: port)
        await store.load()
        #expect(store.themeMode == .dark)
        #expect(store.lastErrorMessage == nil)

        await store.setThemeMode(.light)
        #expect(store.themeMode == .light)
        #expect(harness.savedThemes == [.light])

        // При ошибке записи режим откатывается к предыдущему значению, а ошибка фиксируется в сторе.
        await store.setAPIRateLimitMode(.rateLimited)
        #expect(store.apiRateLimitMode == .unlimited)
        #expect(store.lastErrorMessage == ModalAndSettingsTestTokens.persistenceFailureText)

        harness.shouldFailRateLimitSave = false
        await store.setAPIRateLimitMode(.rateLimited)
        #expect(store.apiRateLimitMode == .rateLimited)
        #expect(store.lastErrorMessage == nil)

        let newModel = LLMModelDescriptor(
            title: ModalAndSettingsTestTokens.customModelTitle,
            provider: LLMProviderPreset.openRouter.rawValue,
            modelIdentifier: ModalAndSettingsTestTokens.customModelIdentifier,
            recommendedTag: .thinking,
            isDefault: true
        )
        await store.upsertModel(newModel, apiKey: ModalAndSettingsTestTokens.sampleAPIKey)
        #expect(store.models.count == 4)
        #expect(store.modelCatalog.defaultModel?.id == newModel.id)
        #expect(harness.savedKeys[newModel.id] == ModalAndSettingsTestTokens.trimmedAPIKey)
        #expect(store.configuredAPIKeyModelIDs.contains(newModel.id))

        await store.deleteAPIKey(forModelID: newModel.id)
        #expect(!store.configuredAPIKeyModelIDs.contains(newModel.id))
        let stillHasKey = await store.refreshAPIKeyStatus(forModelID: newModel.id)
        #expect(!stillHasKey)
    }

    @Test
    func `SettingsStore preserves and updates telemetryMetadata when upserting existing model`() async throws {
        let initialMeta = LLMModelTelemetryMetadata(
            contextWindowTokens: 200_000,
            rateLimitRequestsPerMinute: 100,
            rateLimitTokensPerMinute: 150_000,
            rateLimitRequestsPerDay: 1000,
            pricingPerMillionTokens: LLMModelTokenPricing(
                uncachedInputUSD: 3.0,
                cacheReadInputUSD: 0.3,
                cacheCreationInputUSD: 3.75,
                outputUSD: 15.0
            )
        )
        var savedCatalogs: [LLMModelCatalogConfiguration] = []
        var port = SettingsActionPort.noop
        port.saveModelCatalog = { savedCatalogs.append($0) }

        let store = SettingsStore(port: port)
        let original = LLMModelDescriptor(
            title: ModalAndSettingsTestTokens.customModelTitle,
            provider: LLMProviderPreset.openRouter.rawValue,
            modelIdentifier: ModalAndSettingsTestTokens.customModelIdentifier,
            telemetryMetadata: initialMeta
        )
        await store.upsertModel(original)
        #expect(store.models.first?.telemetryMetadata == initialMeta)

        var renamed = original
        renamed.title = "DeepSeek R1 Updated"
        await store.upsertModel(renamed)
        #expect(store.models.count == 1)
        #expect(store.models.first?.telemetryMetadata == initialMeta)

        var draft = ModelTelemetryFormDraft(metadata: store.models.first?.telemetryMetadata)
        draft.rpdText = "2500"
        draft.cacheReadPriceText = "0,25"
        let updatedMeta = try #require(draft.buildMetadata())
        renamed.telemetryMetadata = updatedMeta
        await store.upsertModel(renamed)
        #expect(savedCatalogs.last?.models.first?.telemetryMetadata?.rateLimitRequestsPerDay == 2500)
        #expect(savedCatalogs.last?.models.first?.telemetryMetadata?.pricingPerMillionTokens?.cacheReadInputUSD == 0.25)
    }

    @Test
    func `Adding untrusted project enqueues projectTrust escalation, approves once on duplicate dispatch, and does not spam on re-add`(
    ) async throws {
        let projectID = UUID()
        let folderURL = URL(fileURLWithPath: "/tmp/untrusted-demo-repo", isDirectory: true)
        let untrustedProject = ProjectResourceConfig(
            id: projectID,
            name: "untrusted-demo-repo",
            rootDirectoryURL: folderURL,
            isTrusted: false
        )
        var trustedMutations: [(UUID, Bool)] = []
        let (mutationStream, mutationContinuation) = AsyncStream<Void>.makeStream()
        var port = ProjectsActionPort.noop
        port.addProjectAtURL = { _ in untrustedProject }
        port.setProjectTrusted = { id, isTrusted in
            trustedMutations.append((id, isTrusted))
            var updated = untrustedProject
            updated.isTrusted = isTrusted
            mutationContinuation.yield()
            return updated
        }

        let container = WorkbenchStateContainer(projects: ProjectsStore(port: port))
        await container.projects.addProject(at: folderURL)

        let pending = try #require(container.modalRouter.pendingEscalation)
        #expect(pending.id == projectID)
        #expect(pending.sessionID == nil)
        #expect(container.modalRouter.escalationQueueCount == 1)

        // Отклонение оставляет проект недоверенным.
        container.modalRouter.resolveActiveEscalation(.deny)
        #expect(container.modalRouter.pendingEscalation == nil)
        #expect(container.projects.projects.first?.isTrusted == false)
        #expect(trustedMutations.isEmpty)

        // Повторное добавление уже существующего проекта не спамит модалкой.
        await container.projects.addProject(at: folderURL)
        #expect(container.modalRouter.pendingEscalation == nil)

        // Двойной диспатч запроса доверия дедуплицируется и вызывает setProjectTrusted ровно один раз.
        container.dispatcher.dispatch(.requestProjectTrust(untrustedProject))
        container.dispatcher.dispatch(.requestProjectTrust(untrustedProject))
        #expect(container.modalRouter.escalationQueueCount == 1)
        #expect(container.modalRouter.pendingEscalation?.id == projectID)

        container.modalRouter.resolveActiveEscalation(.allowForProject)
        var iterator = mutationStream.makeAsyncIterator()
        _ = await iterator.next()
        await Task.yield()

        #expect(trustedMutations.count == 1)
        #expect(trustedMutations.first?.0 == projectID)
        #expect(trustedMutations.first?.1 == true)
        #expect(container.projects.projects.first?.isTrusted == true)
    }

    @Test
    func `Removing or trusting a project cancels its pending projectTrust escalation`() async {
        let firstID = UUID()
        let secondID = UUID()
        let firstURL = URL(fileURLWithPath: "/tmp/removable-repo", isDirectory: true)
        let secondURL = URL(fileURLWithPath: "/tmp/trusted-elsewhere-repo", isDirectory: true)
        let firstProject = ProjectResourceConfig(
            id: firstID,
            name: "removable-repo",
            rootDirectoryURL: firstURL,
            isTrusted: false
        )
        let secondProject = ProjectResourceConfig(
            id: secondID,
            name: "trusted-elsewhere-repo",
            rootDirectoryURL: secondURL,
            isTrusted: false
        )
        var port = ProjectsActionPort.noop
        port.addProjectAtURL = { url in
            url.lastPathComponent == "removable-repo" ? firstProject : secondProject
        }
        port.setProjectTrusted = { id, isTrusted in
            var updated = id == firstID ? firstProject : secondProject
            updated.isTrusted = isTrusted
            return updated
        }

        let container = WorkbenchStateContainer(projects: ProjectsStore(port: port))
        await container.projects.addProject(at: firstURL)
        await container.projects.addProject(at: secondURL)
        #expect(container.modalRouter.escalationQueueCount == 2)
        #expect(container.modalRouter.pendingEscalation?.id == firstID)

        // Включение доверия из меню/настроек снимает ожидающую эскалацию для второго проекта из очереди.
        await container.projects.setProjectTrusted(id: secondID, isTrusted: true)
        #expect(container.modalRouter.escalationQueueCount == 1)
        #expect(!container.modalRouter.hasPendingEscalation(id: secondID))

        // Удаление первого проекта снимает активную эскалацию.
        await container.projects.removeProject(id: firstID)
        #expect(container.modalRouter.pendingEscalation == nil)
        #expect(container.modalRouter.escalationQueueCount == 0)
    }

    @Test
    func `SettingsStore persists light and dark theme variants with rollback on failure`() async {
        final class VariantHarness {
            var savedLight: [AppLightThemeVariant] = []
            var savedDark: [AppDarkThemeVariant] = []
            var shouldFailDarkSave = true
        }
        let harness = VariantHarness()

        var port = SettingsActionPort.noop
        port.saveLightThemeVariant = { harness.savedLight.append($0) }
        port.saveDarkThemeVariant = { variant in
            if harness.shouldFailDarkSave {
                throw SimulatedSettingsFailure(message: ModalAndSettingsTestTokens.persistenceFailureText)
            }
            harness.savedDark.append(variant)
        }

        let store = SettingsStore(port: port)
        #expect(store.lightThemeVariant == .classic)
        #expect(store.darkThemeVariant == .warmGraphite)

        await store.setLightThemeVariant(.parchment)
        #expect(store.lightThemeVariant == .parchment)
        #expect(harness.savedLight == [.parchment])

        await store.setDarkThemeVariant(.blueprint)
        #expect(store.darkThemeVariant == .warmGraphite)
        #expect(store.lastErrorMessage == ModalAndSettingsTestTokens.persistenceFailureText)

        harness.shouldFailDarkSave = false
        await store.setDarkThemeVariant(.blueprint)
        #expect(store.darkThemeVariant == .blueprint)
        #expect(harness.savedDark == [.blueprint])
        #expect(store.lastErrorMessage == nil)
    }
}
