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
            actorTag: .mainAgent,
            message: TestTokens.logMessage
        )
        let event = AgentSessionEvent(
            sessionID: TestTokens.sessionID,
            actorTag: .mainAgent,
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
            delta: .activeModuleChanged(actorTag: .mainAgent, moduleKind: .execution)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.activeModuleSlot == .execution)
        #expect(container.orchestration.liveActivity(for: sessionID).isMainAgentWorking)

        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .chunkEmitted(actorTag: .mainAgent, text: TestTokens.chunkText)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.streamingAssistantText
            .contains(TestTokens.chunkText) == true)

        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .partialStepReset(actorTag: .mainAgent)
        ))

        let step = ConversationAgentStepItem(
            id: TestTokens.stepID,
            kind: .thinking,
            title: TestTokens.stepTitle,
            status: .running,
            actorTag: .mainAgent
        )
        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .stepStarted(actorTag: .mainAgent, step: step)
        ))
        #expect(container.chatSession.liveStateBySessionID[sessionID]?.liveStreamingSteps
            .contains(where: { $0.id == TestTokens.stepID }) == true)

        var completedStep = step
        completedStep.status = .succeeded
        container.dispatcher.reduce(.turnDelta(
            sessionID: sessionID,
            delta: .stepCompleted(actorTag: .mainAgent, step: completedStep)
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
            actorTag: .mainAgent,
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
        #expect(container.chatSession.liveStateBySessionID[TestTokens.sessionID]?.blockedSecurityEventsCount == 1)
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

        container.dispatcher.dispatch(.selectActor(.subAgent(index: 2)))
        #expect(container.context.activeActorTag == .subAgent(index: 2))
        #expect(container.chatSession.selectedActorTag == .subAgent(index: 2))
    }
}
