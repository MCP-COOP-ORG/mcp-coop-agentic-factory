// ABOUTME: PresentationStateTests/DiagnosticsAndWorkbenchContainerTests.swift
// ROLE: Модульные тесты DiagnosticsStore и сквозной консистентности WorkbenchStateContainer.
// BOUNDARIES: Запрещены обращения к Finder, WKWebView, файловой системе и таргетам Engine*.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("DiagnosticsStore & WorkbenchStateContainer")
struct DiagnosticsAndWorkbenchContainerTests {
    private enum TestTokens {
        static let sessionID = UUID(uuidString: "CCCCCCCC-CCCC-4CCC-8CCC-CCCCCCCCCCCC") ?? UUID()
        static let baseTimestamp = Date(timeIntervalSince1970: 1_763_210_000)
        static let maxLogCap = 3
        static let logOldest = "Oldest bootstrap record"
        static let logMiddle = "Middle validation warning"
        static let logNewest = "Newest execution success"
        static let logLiveOne = "Live subagent step 1"
        static let logLiveTwo = "Live subagent error"
        static let planFileName = "plan.md"
        static let walkthroughFileName = "walkthrough.md"
        static let screenshotFileName = "preview.png"
        static let shaInitial = "111111"
        static let shaUpdated = "222222"
        static let takeoverURL = "https://auth.example.com/login"
        static let takeoverOrigin = "https://auth.example.com"
        static let captchaSignal = "turnstile-iframe"
    }

    @Test
    func `Newest-first порядок логов, дедупликация по ID и соблюдение лимита буфера`() async {
        let recordOne = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .mainAgent,
            message: TestTokens.logOldest,
            timestamp: TestTokens.baseTimestamp
        )
        let recordTwo = AgentRuntimeLogRecord(
            level: .warning,
            actorTag: .subAgent(index: 1),
            message: TestTokens.logMiddle,
            timestamp: TestTokens.baseTimestamp.addingTimeInterval(10)
        )
        let recordThree = AgentRuntimeLogRecord(
            level: .success,
            actorTag: .mainAgent,
            message: TestTokens.logNewest,
            timestamp: TestTokens.baseTimestamp.addingTimeInterval(20)
        )

        let port = DiagnosticsActionPort(
            loadDiagnostics: { _ in
                DiagnosticsSnapshot(logs: [recordOne, recordTwo, recordThree])
            }
        )

        let store = DiagnosticsStore(
            maxRetainedLogEntries: TestTokens.maxLogCap,
            port: port
        )
        await store.loadDiagnostics(sessionID: TestTokens.sessionID)

        #expect(store.logs.map(\.message) == [
            TestTokens.logNewest,
            TestTokens.logMiddle,
            TestTokens.logOldest
        ])

        let liveOne = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .subAgent(index: 1),
            message: TestTokens.logLiveOne,
            timestamp: TestTokens.baseTimestamp.addingTimeInterval(30)
        )
        store.appendLog(liveOne)
        #expect(store.logs.count == TestTokens.maxLogCap)
        #expect(store.logs.first?.message == TestTokens.logLiveOne)
        #expect(!store.logs.map(\.message).contains(TestTokens.logOldest))

        let duplicateIDUpdated = AgentLogEntry(
            id: liveOne.id,
            level: .error,
            actorTag: .subAgent(index: 1),
            message: TestTokens.logLiveTwo
        )
        store.appendLog(duplicateIDUpdated)
        #expect(store.logs.count == TestTokens.maxLogCap)
        #expect(store.logs.first?.message == TestTokens.logLiveTwo)
    }

    @Test
    func `Фильтрация логов по актору и уровню серьёзности`() {
        let store = DiagnosticsStore()
        store.appendLog(AgentLogEntry(level: .info, actorTag: .mainAgent, message: TestTokens.logOldest))
        store.appendLog(AgentLogEntry(level: .warning, actorTag: .subAgent(index: 1), message: TestTokens.logMiddle))
        store.appendLog(AgentLogEntry(level: .error, actorTag: .subAgent(index: 1), message: TestTokens.logLiveTwo))

        #expect(store.filteredLogs.count == 3)

        store.setActorFilter(.subAgent(index: 1))
        #expect(store.filteredLogs.count == 2)

        store.setLevelFilter(.error)
        #expect(store.filteredLogs.count == 1)
        #expect(store.filteredLogs.first?.message == TestTokens.logLiveTwo)
    }

    @Test
    func `Upsert карантинных артефактов, группировка по категориям, открытие в Finder и удаление`() async {
        var revealedFileNames: [String] = []
        var deletedFileNames: [String] = []

        let port = DiagnosticsActionPort(
            revealArtifactInFinder: { _, item in revealedFileNames.append(item.fileName) },
            deleteArtifact: { _, item in deletedFileNames.append(item.fileName) }
        )

        let store = DiagnosticsStore(activeSessionID: TestTokens.sessionID, port: port)
        let (walkthrough, screenshot) = seedArtifacts(into: store)

        #expect(store.artifacts.count == 3)
        let mergedPlan = store.artifacts.first { $0.kind == .plan }
        #expect(mergedPlan?.byteCount == 1024)
        #expect(mergedPlan?.sha256Hex == TestTokens.shaUpdated)
        #expect(store.artifactCategoryGroups.count == 3)

        store.setArtifactKindFilter(.image)
        #expect(store.filteredArtifacts.count == 1)
        #expect(store.artifactCategoryGroups.map(\.kind) == [.image])

        store.setArtifactKindFilter(nil)
        store.setArtifactSortOrder(.name)
        #expect(
            store.filteredArtifacts.map(\.fileName)
                == [TestTokens.planFileName, TestTokens.screenshotFileName, TestTokens.walkthroughFileName]
        )
        store.setArtifactSortOrder(.newest)
        #expect(store.filteredArtifacts.first?.fileName == TestTokens.screenshotFileName)

        store.setArtifactActorFilter(.subAgent(index: 1))
        #expect(store.filteredArtifacts.isEmpty)
        store.setArtifactActorFilter(.mainAgent)
        #expect(store.filteredArtifacts.count == 3)
        store.setArtifactActorFilter(nil)

        await store.revealArtifactInFinder(screenshot)
        #expect(revealedFileNames == [TestTokens.screenshotFileName])

        await store.deleteArtifact(walkthrough)
        #expect(deletedFileNames == [TestTokens.walkthroughFileName])
        #expect(store.artifacts.count == 2)

        store.removeArtifact(fileName: TestTokens.screenshotFileName, kind: .image)
        #expect(store.artifacts.count == 1)
    }

    private func seedArtifacts(into store: DiagnosticsStore) -> (AgentArtifactItem, AgentArtifactItem) {
        let initialPlan = AgentArtifactItem(
            fileName: TestTokens.planFileName,
            kind: .plan,
            timestamp: TestTokens.baseTimestamp,
            byteCount: 512,
            sha256Hex: TestTokens.shaInitial
        )
        let updatedPlan = AgentArtifactItem(
            fileName: TestTokens.planFileName,
            kind: .plan,
            timestamp: TestTokens.baseTimestamp.addingTimeInterval(15),
            byteCount: 1024,
            sha256Hex: TestTokens.shaUpdated
        )
        let walkthrough = AgentArtifactItem(
            fileName: TestTokens.walkthroughFileName,
            kind: .walkthrough,
            timestamp: TestTokens.baseTimestamp.addingTimeInterval(20),
            byteCount: 768
        )
        let screenshot = AgentArtifactItem(
            fileName: TestTokens.screenshotFileName,
            kind: .image,
            timestamp: TestTokens.baseTimestamp.addingTimeInterval(25),
            byteCount: 4096
        )

        store.upsertArtifact(initialPlan)
        store.upsertArtifact(updatedPlan)
        store.upsertArtifact(walkthrough)
        store.upsertArtifact(screenshot)
        return (walkthrough, screenshot)
    }

    @Test
    func `Управление интерактивным перехватом браузерной сессии и фактами хоста`() async {
        let handoffFacts = BrowserHostFactsSnapshot(
            horizonMode: .externalWeb,
            currentURL: TestTokens.takeoverURL,
            currentOrigin: TestTokens.takeoverOrigin,
            visitedOrigins: [TestTokens.takeoverOrigin],
            pendingHandoff: BrowserHumanHandoffState(
                reason: .authenticationOrSSO,
                origin: TestTokens.takeoverOrigin,
                detectedSignal: TestTokens.captchaSignal,
                timestamp: TestTokens.baseTimestamp
            )
        )
        var closedSessions: [UUID] = []

        let port = BrowserSessionActionPort(
            setBrowserInteractiveTakeover: { _, isActive in
                isActive ? handoffFacts : PresentationPreviewSeeds.sampleBrowserHostFacts
            },
            closeBrowserSession: { sessionID in
                closedSessions.append(sessionID)
            }
        )

        let store = BrowserSessionStore(activeSessionID: TestTokens.sessionID, port: port)
        store.applyBrowserHostFacts(PresentationPreviewSeeds.sampleBrowserHostFacts)
        #expect(store.browserHostFacts?.currentOrigin == PresentationPreviewSeeds.sampleBrowserHostFacts.currentOrigin)

        await store.setBrowserInteractiveTakeover(true)
        #expect(store.isBrowserTakeoverActive)
        #expect(store.browserHostFacts?.pendingHandoff?.reason == .authenticationOrSSO)

        await store.closeBrowserSession()
        #expect(!store.isBrowserTakeoverActive)
        #expect(store.browserHostFacts == nil)
        #expect(closedSessions == [TestTokens.sessionID])
    }

    @Test
    func `Целостность WorkbenchStateContainer.makeNoop() и согласованность makePreviewMock() по всем 8 сторам`() throws {
        let noopContainer = WorkbenchStateContainer.makeNoop()
        #expect(noopContainer.projects.selectedSession == nil)
        #expect(noopContainer.orchestration.activeAgentManifest == nil)
        #expect(noopContainer.sourceControl.changedFiles.isEmpty)
        #expect(noopContainer.diagnostics.logs.isEmpty)

        let preview = WorkbenchStateContainer.makePreviewMock()
        let selectedSession = try #require(preview.projects.selectedSession)
        #expect(selectedSession.sessionID == PresentationPreviewSeeds.projectSessionID)

        // Все сессионные сторы синхронизированы на единой демо-сессии проекта
        #expect(preview.orchestration.activeSessionID == selectedSession.sessionID)
        #expect(preview.sourceControl.activeSessionID == selectedSession.sessionID)
        #expect(preview.diagnostics.activeSessionID == selectedSession.sessionID)

        // Все модели из слотов оркестратора присутствуют в глобальном каталоге SettingsStore
        let knownModelIDs = Set(preview.settings.models.map(\.id))
        for slot in AgentModelModuleKind.allCases {
            let slotChain = preview.orchestration.modelChain(for: .mainAgent, slot: slot)
            #expect(!slotChain.isEmpty)
            for boundID in slotChain {
                #expect(knownModelIDs.contains(boundID))
            }
        }

        // Полнота демо-данных для будущей витрины редизайна (#Preview Storybook)
        #expect(preview.orchestration.harnessCatalog?.items.isEmpty == false)
        #expect(preview.orchestration.contextGraph?.isEmpty == false)
        #expect(!preview.orchestration.mcpSnapshotsByServerID.isEmpty)
        #expect(preview.orchestration.sessionTelemetry != nil)
        #expect(!preview.sourceControl.changedFiles.isEmpty)
        #expect(!preview.sourceControl.directoryTree.isEmpty)
        #expect(preview.sourceControl.activeDiffDocument != nil)
        #expect(!preview.diagnostics.logs.isEmpty)
        #expect(!preview.diagnostics.artifacts.isEmpty)
        #expect(preview.browserSession.activeSessionID == selectedSession.sessionID)
        #expect(preview.browserSession.browserHostFacts != nil)
        #expect(preview.promptComposer.canSubmit == false)
    }
}
