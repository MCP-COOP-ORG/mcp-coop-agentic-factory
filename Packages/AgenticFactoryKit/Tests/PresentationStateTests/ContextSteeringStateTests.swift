// ABOUTME: PresentationStateTests/ContextSteeringStateTests.swift
// ROLE: Модульные тесты контекстного руления в AppWorkspaceContext, WorkbenchEventDispatcher и ContextGraphProjectionEngine.
// BOUNDARIES: Запрещены импорты SwiftUI, AppKit, Engine* и обращения к файловой системе.
// CONTEXT: Проверяет изоляцию политик руления по сессиям, очистку жизненного цикла и проекцию оверлеев графа.

@testable import Domain
import Foundation
@testable import PresentationState
import Testing

@Suite("ContextSteeringState")
struct ContextSteeringStateTests {
    private enum TestTokens {
        static let sessionOne = UUID(uuidString: "10000000-0000-4000-8000-000000000001") ?? UUID()
        static let sessionTwo = UUID(uuidString: "10000000-0000-4000-8000-000000000002") ?? UUID()
        static let projectID = UUID(uuidString: "20000000-0000-4000-8000-000000000001") ?? UUID()
        static let domainNodeID = "mod-domain"
        static let runtimeNodeID = "mod-engine-runtime"
        static let runtimeStem = "mod-engine-runtime-stem"
        static let implementerActor = AgentActorTag(roleSlug: "implementer", ordinal: 1)
        static let reviewerActor = AgentActorTag(roleSlug: "reviewer", ordinal: 1)
        static let handoffCount = 3
    }

    @Test
    func `WorkbenchEventDispatcher управляет политиками и очищает скоуп сессии`() {
        let container = WorkbenchStateContainer.makeNoop()
        let dispatcher = container.dispatcher
        let context = container.context

        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionOne,
            nodeID: TestTokens.domainNodeID,
            mode: .writable
        ))
        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionOne,
            nodeID: TestTokens.runtimeNodeID,
            mode: .frozen
        ))

        let scope = context.steeringScope(for: TestTokens.sessionOne)
        #expect(scope.policy(for: TestTokens.domainNodeID) == .writable)
        #expect(scope.policy(for: TestTokens.runtimeNodeID) == .frozen)

        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionOne,
            nodeID: TestTokens.domainNodeID,
            mode: nil
        ))
        #expect(context.steeringScope(for: TestTokens.sessionOne).policy(for: TestTokens.domainNodeID) == nil)
        #expect(context.steeringScope(for: TestTokens.sessionOne).policy(for: TestTokens.runtimeNodeID) == .frozen)

        dispatcher.dispatch(.clearContextSteeringScope(sessionID: TestTokens.sessionOne))
        #expect(context.steeringScope(for: TestTokens.sessionOne).isEmpty)
        #expect(context.steeringScopeBySessionID[TestTokens.sessionOne] == nil)
    }

    @Test
    func `Изоляция политик между сессиями и очистка при deleteSession и clearSessionScopedState`() {
        let container = WorkbenchStateContainer.makeNoop()
        let dispatcher = container.dispatcher
        let context = container.context

        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionOne,
            nodeID: TestTokens.domainNodeID,
            mode: .readOnly
        ))
        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionTwo,
            nodeID: TestTokens.domainNodeID,
            mode: .writable
        ))

        #expect(context.steeringScope(for: TestTokens.sessionOne).policy(for: TestTokens.domainNodeID) == .readOnly)
        #expect(context.steeringScope(for: TestTokens.sessionTwo).policy(for: TestTokens.domainNodeID) == .writable)

        dispatcher.dispatch(.clearSessionScopedState(sessionID: TestTokens.sessionOne))
        #expect(context.steeringScope(for: TestTokens.sessionOne).isEmpty)
        #expect(context.steeringScope(for: TestTokens.sessionTwo).policy(for: TestTokens.domainNodeID) == .writable)

        dispatcher.dispatch(.deleteSession(TestTokens.sessionTwo))
        #expect(context.steeringScope(for: TestTokens.sessionTwo).isEmpty)

        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionOne,
            nodeID: TestTokens.runtimeNodeID,
            mode: .frozen
        ))
        context.reset()
        #expect(context.steeringScopeBySessionID.isEmpty)
    }

    @Test
    func `submitCurrentPrompt передаёт активный steeringScope в PromptTurnSubmission`() async {
        var capturedSubmission: PromptTurnSubmission?
        var chatPort = ChatSessionActionPort.noop
        chatPort.submitTurn = { _, submission in
            capturedSubmission = submission
            return .empty
        }

        let context = AppWorkspaceContext(
            selectedProjectID: TestTokens.projectID,
            selectedSessionID: TestTokens.sessionOne
        )
        let chatSession = ChatSessionStore(port: chatPort)
        chatSession.prepareForSessionSwitch(TestTokens.sessionOne)
        let promptComposer = PromptComposerStore()
        promptComposer.updateDraftText("Refactor steering UI", cursorUTF16Offset: 20)
        let dispatcher = WorkbenchEventDispatcher(
            context: context,
            chatSession: chatSession,
            promptComposer: promptComposer
        )

        dispatcher.dispatch(.setContextSteeringPolicy(
            sessionID: TestTokens.sessionOne,
            nodeID: TestTokens.domainNodeID,
            mode: .writable
        ))
        dispatcher.dispatch(.submitCurrentPrompt(sessionID: TestTokens.sessionOne))
        await Task.yield()

        #expect(capturedSubmission?.steeringScope?.policy(for: TestTokens.domainNodeID) == .writable)
    }

    @Test
    func `ContextGraphProjectionEngine проецирует steeringMode, activeAgentActors и handoffTouchCount`() throws {
        let domainNode = Self.makeNode(id: TestTokens.domainNodeID, fileStem: TestTokens.domainNodeID)
        let runtimeNode = Self.makeNode(id: TestTokens.runtimeNodeID, fileStem: TestTokens.runtimeStem)
        let snapshot = ContextGraphSnapshot(
            rootIndexNode: domainNode,
            nodesByID: [domainNode.id: domainNode, runtimeNode.id: runtimeNode],
            orderedNodes: [domainNode, runtimeNode]
        )

        let steeringScope = ContextSteeringScope(nodePolicies: [
            TestTokens.domainNodeID: .writable,
            TestTokens.runtimeStem: .frozen
        ])
        let activeAgents: [String: [AgentActorTag]] = [
            TestTokens.domainNodeID: [
                TestTokens.implementerActor,
                TestTokens.implementerActor,
                TestTokens.reviewerActor
            ]
        ]
        let handoffCounts: [String: Int] = [
            TestTokens.runtimeNodeID: TestTokens.handoffCount
        ]

        let scene = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            lens: .healthAndLive
        )
        let overlays = ContextGraphProjectionEngine.projectOverlays(
            for: scene,
            in: snapshot,
            steeringScope: steeringScope,
            activeAgentsByNodeID: activeAgents,
            handoffTouchCountByNodeID: handoffCounts
        )

        let domainOverlay = try #require(overlays[TestTokens.domainNodeID])
        let runtimeOverlay = try #require(overlays[TestTokens.runtimeNodeID])

        #expect(domainOverlay.steeringMode == .writable)
        #expect(domainOverlay.activeAgentActors == [TestTokens.implementerActor, TestTokens.reviewerActor])
        #expect(domainOverlay.handoffTouchCount == 0)

        #expect(runtimeOverlay.steeringMode == .frozen)
        #expect(runtimeOverlay.activeAgentActors.isEmpty)
        #expect(runtimeOverlay.handoffTouchCount == TestTokens.handoffCount)
    }

    private static func makeNode(id: String, fileStem: String) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: fileStem,
            kind: .module,
            layer: .domain,
            title: "Node \(id)",
            summaryText: "Summary",
            markdownBody: "",
            updatedAt: "2026-12-11",
            tags: ["core"],
            sourceFiles: [],
            missingSourceFiles: [],
            treeDepth: 1,
            parentNodeID: nil,
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/\(id).md",
            relativeDisplayPath: ".context/\(id).md",
            markdownTokens: 100,
            querySliceTokens: 50
        )
    }
}
