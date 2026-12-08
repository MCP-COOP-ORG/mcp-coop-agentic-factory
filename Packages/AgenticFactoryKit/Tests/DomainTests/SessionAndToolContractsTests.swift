// ABOUTME: DomainTests/SessionAndToolContractsTests.swift
// ROLE: Модульные тесты событий сессии, манифеста сессии, контрактов исполнения тулов и вердиктов хуков.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой/файловый ввод-вывод.
// CONTEXT: Покрытие доменных контрактов событий, манифестов и инструментов агента в DomainTests.

import Domain
import Foundation
import Testing

// MARK: - Тестовый инструмент для проверки контракта AgentToolExecuting

private struct MockEchoTool: AgentToolExecuting {
    let kind: AgentToolKind = .readFile
    var definition: AgentToolDefinition {
        AgentToolDefinition(
            name: kind.rawValue,
            description: "Mock tool for testing execution context and validation",
            properties: [
                AgentToolParameterProperty(name: "path", type: "string", description: "Target file path")
            ],
            requiredParameters: ["path"]
        )
    }

    func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID,
                                   argumentsJSON: argumentsJSON) { (dict: [
            String: Any
        ]) throws(AgentToolValidationError) -> AgentToolResult in
            guard let path = dict["path"] as? String else {
                throw AgentToolValidationError("Missing required 'path' parameter")
            }
            if path.isEmpty {
                throw AgentToolValidationError("Path must not be empty")
            }
            return successResult(
                callID: callID,
                content: "Content of \(path)",
                modifiedRelativePaths: [path]
            )
        }
    }
}

// MARK: - Тесты контрактов инструментов

@Suite("AgentToolExecuting & Validation Contracts")
struct AgentToolContractsTests {
    private static func makeAuthority(path: String = "/test/workspace") -> WorkspaceAuthority {
        let sessionID = UUID()
        return WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: URL(fileURLWithPath: path)
        )
    }

    private let tool = MockEchoTool()
    private let context = AgentToolExecutionContext(
        workspaceAuthority: makeAuthority()
    )

    @Test
    func `Успешно выполняет инструмент при корректных аргументах`() async {
        let result = await tool.execute(
            callID: "call_1",
            argumentsJSON: #"{"path": "Sources/App.swift"}"#,
            context: context
        )

        #expect(result.toolCallID == "call_1")
        #expect(result.toolName == AgentToolKind.readFile.rawValue)
        #expect(!result.isError)
        #expect(result.content == "Content of Sources/App.swift")
        #expect(result.modifiedRelativePaths == ["Sources/App.swift"])
    }

    @Test
    func `Возвращает типизированную ошибку при отсутствии обязательного параметра`() async {
        let result = await tool.execute(
            callID: "call_2",
            argumentsJSON: #"{"unrelated": 123}"#,
            context: context
        )

        #expect(result.toolCallID == "call_2")
        #expect(result.isError)
        #expect(result.content == "Missing required 'path' parameter")
    }

    @Test
    func `Возвращает типизированную ошибку при невалидном значении параметра`() async {
        let result = await tool.execute(
            callID: "call_3",
            argumentsJSON: #"{"path": ""}"#,
            context: context
        )

        #expect(result.toolCallID == "call_3")
        #expect(result.isError)
        #expect(result.content == "Path must not be empty")
    }

    @Test
    func `Корректно обрабатывает повреждённый JSON аргументов`() async {
        let result = await tool.execute(
            callID: "call_4",
            argumentsJSON: "invalid json string",
            context: context
        )

        #expect(result.toolCallID == "call_4")
        #expect(result.isError)
        #expect(result.content.contains("Invalid JSON arguments"))
    }
}

// MARK: - Тесты сериализации событий сессии

@Suite("AgentSessionEvent Serialization & Round-Trip")
struct AgentSessionEventSerializationTests {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    @Test
    func `Выполняет полный round-trip для ключевых типов событий сессии`() throws {
        let events = makeSampleSessionEvents(sessionID: UUID())
        for original in events {
            let data = try encoder.encode(original)
            let decoded = try decoder.decode(AgentSessionEvent.self, from: data)

            #expect(decoded.id == original.id)
            #expect(decoded.sessionID == original.sessionID)
            #expect(decoded.actorTag == original.actorTag)
            #expect(decoded.payload == original.payload)
        }
    }

    private func makeSampleSessionEvents(sessionID: UUID) -> [AgentSessionEvent] {
        makeCoreSessionEvents(sessionID: sessionID) + makeSquadAndHandoffEvents(sessionID: sessionID)
    }

    private func makeCoreSessionEvents(sessionID: UUID) -> [AgentSessionEvent] {
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: URL(fileURLWithPath: "/workspace")
        )
        let blob = SessionBlobReference(sha256Hex: "abcdef123456", byteCount: 21, previewText: "Refactor architecture")
        let hookDecision = AgentHookDecision(hookID: "test.hook", eventKind: .sessionStart, verdict: .allow)
        return [
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .sessionStarted(authority: authority)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .hookExecuted(decision: hookDecision, durationMilliseconds: 42)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .userPromptSubmitted(promptPreview: "Refactor architecture", blobReference: blob)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .fileChanged(
                    directoryPath: "Sources",
                    fileName: "App.swift",
                    kind: .modified,
                    addedLines: 10,
                    deletedLines: 2
                )
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .artifactProduced(
                    fileName: "report.md",
                    kind: .plan,
                    byteCount: 512,
                    sha256Hex: "abcdef123456"
                )
            )
        ]
    }

    private func makeSquadAndHandoffEvents(sessionID: UUID) -> [AgentSessionEvent] {
        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let projection = HandoffChipProjection(
            id: HandoffID(sequenceNumber: 1),
            authorAgentID: explorerID,
            authorRoleSlug: "explorer",
            recipientAgentID: .defaultRoot,
            status: .completed,
            headline: "Mapped architecture contracts",
            anchorCount: 2,
            openRiskCount: 0
        )
        let spawnedAgent = AgentInstanceDescriptor(
            id: explorerID,
            roleSlug: "explorer",
            displayName: "Explorer",
            department: .researchAndDiscovery,
            parentAgentID: .defaultRoot,
            depth: 1,
            lifecycleState: .working
        )
        let member = SquadPlanMemberSpec(
            id: explorerID,
            roleSlug: "explorer",
            displayName: "Explorer",
            department: .researchAndDiscovery,
            parentAgentID: .defaultRoot,
            objectiveSummary: "Inspect Domain contracts"
        )
        let roster = SquadPlanRoster(title: "Phase 1 Squad", members: [member], isApprovedByUser: true)
        return [
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: explorerID,
                payload: .subagentStateChanged(state: .working, resetMemory: false)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .agentSpawned(agent: spawnedAgent)
            ),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: explorerID,
                payload: .handoffPublished(projection: projection)
            ),
            AgentSessionEvent(sessionID: sessionID, actorTag: .defaultRoot, payload: .squadPlanUpdated(roster: roster)),
            AgentSessionEvent(
                sessionID: sessionID,
                actorTag: .defaultRoot,
                payload: .agentDismissed(agentID: explorerID)
            )
        ]
    }
}

// MARK: - Тесты манифеста сессии и снимков состояния

@Suite("AgentSessionManifest & Snapshot Tests")
struct AgentSessionManifestTests {
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    @Test
    func `Определяет наличие кастомных снимков Workspace и Inspector`() {
        let sessionID = UUID()
        let authority = WorkspaceAuthority(
            sessionID: sessionID,
            mode: .scratch(sessionID: sessionID),
            rootDirectoryURL: URL(fileURLWithPath: "/workspace")
        )

        let emptyManifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Clean Session",
            authority: authority
        )
        #expect(!emptyManifest.hasCustomWorkspaceOrInspectorState)

        let customizedManifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Custom Session",
            authority: authority,
            workspaceSnapshot: SessionWorkspaceSnapshot(selectedAgentCode: "explorer-1")
        )
        #expect(customizedManifest.hasCustomWorkspaceOrInspectorState)
    }

    @Test
    func `Выполняет round-trip кодирования и декодирования AgentSessionManifest`() throws {
        let sessionID = UUID()
        let manifest = AgentSessionManifest(
            sessionID: sessionID,
            title: "Architectural Migration",
            authority: WorkspaceAuthority(
                sessionID: sessionID,
                mode: .scratch(sessionID: sessionID),
                rootDirectoryURL: URL(fileURLWithPath: "/workspace")
            ),
            activeAgentCodes: ["coordinator-1", "explorer-1"],
            projectID: UUID(),
            isPinned: true,
            isArchived: false,
            isUnread: true,
            isCustomTitle: true,
            workspaceSnapshot: SessionWorkspaceSnapshot(
                selectedAgentCode: "coordinator-1",
                agentsByCode: [
                    "coordinator-1": SessionAgentWorkspaceSnapshot(
                        selectedTabRawValue: "composer",
                        promptDraftText: "Draft prompt"
                    )
                ]
            ),
            inspectorSnapshot: SessionInspectorSnapshot(
                selectedTabRawValue: "changes",
                collapsedChangeDirectories: ["Pods", "Carthage"]
            )
        )

        let data = try encoder.encode(manifest)
        let decoded = try decoder.decode(AgentSessionManifest.self, from: data)

        #expect(decoded.sessionID == manifest.sessionID)
        #expect(decoded.title == manifest.title)
        #expect(decoded.authority == manifest.authority)
        #expect(decoded.isPinned == manifest.isPinned)
        #expect(decoded.isCustomTitle == manifest.isCustomTitle)
        #expect(decoded.activeAgentCodes == manifest.activeAgentCodes)
        #expect(decoded.workspaceSnapshot?.selectedAgentCode == "coordinator-1")
        #expect(decoded.inspectorSnapshot?.collapsedChangeDirectories == ["Pods", "Carthage"])
    }
}

// MARK: - Тесты вердиктов и фильтрации хуков

@Suite("AgentHookDecision & Verdict Rules")
struct AgentHookDecisionTests {
    @Test
    func `Проверяет свойство isAllowed для различных вердиктов`() {
        let allowDecision = AgentHookDecision(
            hookID: "allow.hook",
            eventKind: .sessionStart,
            verdict: .allow
        )
        #expect(allowDecision.isAllowed)

        let blockDecision = AgentHookDecision(
            hookID: "block.hook",
            eventKind: .sessionStart,
            verdict: .block,
            reason: "Policy violation"
        )
        #expect(!blockDecision.isAllowed)
    }

    @Test
    func `Определяет необходимость отображения хука в таймлайне чата`() {
        let builtInDecision = AgentHookDecision(
            hookID: AgentHookTokens.builtInSessionStartID,
            eventKind: .sessionStart,
            verdict: .allow,
            isExternalScript: false
        )
        #expect(!builtInDecision.shouldDisplayInChatTimeline)

        let externalScriptDecision = AgentHookDecision(
            hookID: AgentHookTokens.builtInSessionStartID,
            eventKind: .sessionStart,
            verdict: .allow,
            isExternalScript: true
        )
        #expect(externalScriptDecision.shouldDisplayInChatTimeline)

        let customHookDecision = AgentHookDecision(
            hookID: "custom.security.check",
            eventKind: .preToolUse,
            verdict: .allow,
            isExternalScript: false
        )
        #expect(customHookDecision.shouldDisplayInChatTimeline)
    }
}
