// ABOUTME: PresentationStateTests/WorkbenchEventDispatcherTests.swift
// ROLE: Модульные тесты единого редьюсера WorkbenchEventDispatcher для всех 5 кейсов RuntimeDomainEvent и WorkbenchAction.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit, Engine* и обращения к файловой системе.
// CONTEXT: Тестовый сьют PresentationStateTests пакета AgenticFactoryKit.

import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("WorkbenchEventDispatcher")
struct WorkbenchEventDispatcherTests {
    private enum TestTokens {
        static let projectID = UUID(uuidString: "11111111-1111-4111-8111-111111111101") ?? UUID()
        static let sessionID = UUID(uuidString: "22222222-2222-4222-8222-222222222201") ?? UUID()
        static let stepID = UUID(uuidString: "33333333-3333-4333-8333-333333333301") ?? UUID()
        static let logMessage = "Dispatcher log event"
        static let chunkText = "Hello from delta"
        static let stepTitle = "Run diagnostics"
        static let nodeID = "mod-presentation-state"
        static let modelKey = "anthropic::claude-sonnet-4.5"
        static let auditDetail = "Blocked unsigned tool call"
    }

    @Test
    func `Редьюсер обрабатывает .sessionEvent и маршрутизирует побочные эффекты в DiagnosticsStore`() {
        let container = WorkbenchStateContainer.makeNoop()
        container.context.selectSession(TestTokens.sessionID, projectID: TestTokens.projectID)

        let logRecord = AgentRuntimeLogRecord(
            level: .info,
            actorTag: .defaultRoot,
            message: TestTokens.logMessage
        )
        let event = AgentSessionEvent(
            sessionID: TestTokens.sessionID,
            actorTag: .defaultRoot,
            payload: .logEmitted(record: logRecord)
        )

        container.dispatcher.reduce(.sessionEvent(event))

        #expect(container.diagnostics.logs.count == 1)
        #expect(container.diagnostics.logs.first?.message == TestTokens.logMessage)
    }

    @Test
    func `Редьюсер обрабатывает все дельты .turnDelta и обновляет ChatSessionStore и OrchestrationStore`() {
        let container = WorkbenchStateContainer.makePreviewMock()
        let sessionID = container.context.selectedSessionID ?? TestTokens.sessionID
        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .activeModuleChanged(actorTag: .defaultRoot, moduleKind: .execution)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.activeModuleSlot == .execution)
        #expect(container.orchestration.liveActivity(for: sessionID).isMainAgentWorking)

        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .chunkEmitted(actorTag: .defaultRoot, text: TestTokens.chunkText)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.streamingAssistantText
            .contains(TestTokens.chunkText) == true)

        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .partialStepReset(actorTag: .defaultRoot)
        ))

        let step = ConversationAgentStepItem(
            id: TestTokens.stepID,
            kind: .thinking,
            title: TestTokens.stepTitle,
            status: .running,
            actorTag: .defaultRoot
        )
        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .stepStarted(actorTag: .defaultRoot, step: step)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.liveStreamingSteps
            .contains(where: { $0.id == TestTokens.stepID }) == true)

        var completedStep = step
        completedStep.status = .succeeded
        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .stepCompleted(actorTag: .defaultRoot, step: completedStep)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.liveStreamingSteps
            .first(where: { $0.id == TestTokens.stepID })?.status == .succeeded)

        var telemetryCallbackInvoked = false
        container.dispatcher.onTelemetryUpdated = { _, _ in telemetryCallbackInvoked = true }
        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .telemetryUpdated(summary: nil)
        ))
        #expect(telemetryCallbackInvoked)
    }

    @Test
    func `Редьюсер обрабатывает .contextQueryPulse, .modelRateLimit и .securityAudit`() {
        let container = WorkbenchStateContainer.makeNoop()
        container.context.selectSession(TestTokens.sessionID, projectID: TestTokens.projectID)

        let pulse = ContextGraphQueryPulseEvent(
            sessionID: TestTokens.sessionID,
            actorTag: .defaultRoot,
            nodeID: TestTokens.nodeID
        )
        container.dispatcher.reduce(.contextQueryPulse(pulse))
        #expect(container.orchestration.contextGraphLiveActivity.visitedNodeHitCounts[TestTokens.nodeID] == 1)

        let rateLimit = LLMProviderRateLimitSnapshot(
            modelKey: TestTokens.modelKey,
            requestsLimit: 20,
            requestsRemaining: 5,
            failoverCount: 1,
            source: .providerHTTPHeaders
        )
        container.dispatcher.reduce(.modelRateLimit(rateLimit))
        #expect(container.orchestration.modelRateLimitsByKey[TestTokens.modelKey]?.requestsRemaining == 5)

        let auditEvent = SecurityAuditEvent(
            sessionID: TestTokens.sessionID,
            kind: .pathBoundaryBlocked,
            summary: TestTokens.auditDetail,
            tier: .microVMContainer
        )
        container.dispatcher.reduce(.securityAudit(auditEvent))
        #expect(container.diagnostics.securityAuditEvents.count == 1)

        // События без sessionID и из чужой сессии не должны просачиваться в активную сессию.
        container.dispatcher.reduce(.securityAudit(SecurityAuditEvent(
            sessionID: nil,
            kind: .egressDomainBlocked,
            summary: "Unscoped event"
        )))
        container.dispatcher.reduce(.securityAudit(SecurityAuditEvent(
            sessionID: UUID(),
            kind: .ssrfBlocked,
            summary: "Foreign session event"
        )))
        #expect(container.diagnostics.securityAuditEvents.count == 1)
    }

    @Test
    func `Диспетчер обрабатывает WorkbenchAction.updateMicroVMImageReady и другие действия`() {
        let container = WorkbenchStateContainer.makeNoop()
        container.promptComposer.syncLocalPermissionMode(.turbo)

        container.dispatcher.dispatch(.updateMicroVMImageReady(false))
        #expect(!container.context.isMicroVMImageReady)
        #expect(!container.chatSession.isMicroVMImageReady)
        #expect(container.promptComposer.localPermissionMode == .defaultMode)

        container.dispatcher.dispatch(.updateMicroVMImageReady(true))
        #expect(container.context.isMicroVMImageReady)
        #expect(container.chatSession.isMicroVMImageReady)

        container.dispatcher.dispatch(.selectActor(AgentInstanceID(roleSlug: "implementer")))
        #expect(container.context.activeActorTag == AgentInstanceID(roleSlug: "implementer"))
        #expect(container.chatSession.selectedActorTag == AgentInstanceID(roleSlug: "implementer"))
    }

    @Test
    func `Эфемерный драфт нового чата сохраняет текст при переключении и материализуется только при отправке`(
    ) async throws {
        let existingID = UUID()
        let materializedID = UUID()
        let harness = makeNewChatDraftHarness(existingID: existingID, materializedID: materializedID)

        harness.dispatcher.dispatch(.beginNewChatDraft(projectID: nil))
        #expect(harness.projects.selectedSessionID == nil)
        #expect(harness.projects.sessions.count == 1)
        #expect(harness.createdCount() == 0)

        harness.promptComposer.updateDraftText("Unsent draft prompt")
        harness.dispatcher.dispatch(.selectSession(existingID))
        #expect(harness.projects.selectedSessionID == existingID)
        #expect(harness.promptComposer.draftText.isEmpty)

        harness.dispatcher.dispatch(.beginNewChatDraft(projectID: nil))
        #expect(harness.projects.selectedSessionID == nil)
        #expect(harness.promptComposer.draftText == "Unsent draft prompt")
        #expect(harness.createdCount() == 0)

        harness.dispatcher.dispatch(.submitCurrentPrompt(sessionID: nil))
        try await Task.sleep(for: .milliseconds(50))

        #expect(harness.createdCount() == 1)
        #expect(harness.projects.selectedSessionID == materializedID)
        #expect(harness.projects.sessions.contains(where: { $0.sessionID == materializedID }))
        #expect(harness.submittedSessionIDs() == [materializedID])
        #expect(harness.promptComposer.newChatDraft.draftText.isEmpty)
    }

    private struct NewChatDraftHarness {
        let projects: ProjectsStore
        let promptComposer: PromptComposerStore
        let dispatcher: WorkbenchEventDispatcher
        let createdCount: @MainActor () -> Int
        let submittedSessionIDs: @MainActor () -> [UUID]
    }

    private func makeDraftManifest(id: UUID, title: String) -> AgentSessionManifest {
        let rootURL = URL(fileURLWithPath: "/tmp/scratch-\(id.uuidString)")
        return AgentSessionManifest(
            sessionID: id,
            title: title,
            authority: WorkspaceAuthority(
                sessionID: id,
                mode: .scratch(sessionID: id),
                rootDirectoryURL: rootURL,
                isWorkspaceTrusted: false
            )
        )
    }

    private func makeNewChatDraftHarness(existingID: UUID, materializedID: UUID) -> NewChatDraftHarness {
        var createdCount = 0
        var submittedSessionIDs: [UUID] = []
        var projectsPort = ProjectsActionPort.noop
        projectsPort.createScratchSession = {
            createdCount += 1
            return self.makeDraftManifest(id: materializedID, title: "New Chat")
        }
        var chatPort = ChatSessionActionPort.noop
        chatPort.submitTurn = { sessionID, _ in
            submittedSessionIDs.append(sessionID)
            return ChatTimelineSnapshot()
        }

        let projects = ProjectsStore(
            initialSnapshot: ProjectsCatalogSnapshot(
                projects: [],
                sessions: [makeDraftManifest(id: existingID, title: "Existing")]
            ),
            port: projectsPort
        )
        let chatSession = ChatSessionStore(port: chatPort)
        let promptComposer = PromptComposerStore()
        let dispatcher = WorkbenchEventDispatcher(
            context: AppWorkspaceContext(),
            projects: projects,
            chatSession: chatSession,
            promptComposer: promptComposer
        )
        projects.onSessionSelected = { sessionID in
            let previousID = promptComposer.activeSessionID ?? chatSession.activeSessionID
            promptComposer.switchSession(from: previousID, to: sessionID)
            if let sessionID {
                chatSession.prepareForSessionSwitch(sessionID)
            } else {
                chatSession.clearActiveSession()
            }
        }
        return NewChatDraftHarness(
            projects: projects,
            promptComposer: promptComposer,
            dispatcher: dispatcher,
            createdCount: { createdCount },
            submittedSessionIDs: { submittedSessionIDs }
        )
    }
}
