// ABOUTME: DomainTests/AgentWorkflowGraphModelsTests.swift
// ROLE: Модульные тесты моделей графа воркфлоу, наследования ролей, токенов инструментов и лимита глубины проекта.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой/файловый ввод-вывод.
// CONTEXT: Проверяет Sendable/Codable-инварианты доменного слоя графа ролей и воркфлоу.

import Domain
import Foundation
import Testing

// MARK: - Тесты моделей графа воркфлоу и наследования ролей

@Suite("AgentWorkflowGraphModels & Delegation Depth")
struct AgentWorkflowGraphModelsTests {
    @Test
    func `AgentWorkflowDefinition сохраняет инварианты и проходит Codable round-trip`() throws {
        let definition = AgentWorkflowDefinition(
            id: .implement,
            parentWorkflowID: nil,
            inputRequirement: WorkflowInputRequirement(
                requiresObjective: true,
                requiresAllowedPaths: true
            ),
            phases: [
                WorkflowPhaseSpec(
                    id: .ground,
                    title: "Ground & Read",
                    preActions: [.queryTargetContextNodes],
                    allowedToolKinds: [.readFile, .searchCodebase, .queryContext, .advancePhase],
                    transition: .explicitAdvancePhase,
                    maxSteps: 4
                ),
                WorkflowPhaseSpec(
                    id: .mutate,
                    title: "Mutate",
                    allowedToolKinds: [.readFile, .editFile, .writeFile, .advancePhase],
                    transition: .explicitAdvancePhase,
                    maxSteps: 6
                ),
                WorkflowPhaseSpec(
                    id: .verify,
                    title: "Verify",
                    allowedToolKinds: [.runCommand],
                    transition: .automaticOnVerificationPass,
                    maxSteps: 3,
                    retryTargetPhaseID: .mutate
                ),
                WorkflowPhaseSpec(
                    id: .handoff,
                    title: "Handoff",
                    allowedToolKinds: [.completeHandoff],
                    transition: .terminalHandoff,
                    maxSteps: 1
                )
            ],
            outputRequirement: WorkflowOutputRequirement(
                requiresExactAnchors: true,
                requiresVerificationEvidence: true
            )
        )

        #expect(definition.maxSelfCorrectionAttempts == 2)
        #expect(definition.phases.count == 4)
        #expect(definition.phases[2].retryTargetPhaseID == .mutate)

        let data = try JSONEncoder().encode(definition)
        let decoded = try JSONDecoder().decode(AgentWorkflowDefinition.self, from: data)
        #expect(decoded == definition)
    }

    @Test
    func `WorkflowPhaseSpec и AgentWorkflowDefinition ограничивают отрицательные и нулевые лимиты`() {
        let phase = WorkflowPhaseSpec(
            id: .scan,
            title: "Scan",
            allowedToolKinds: [.readFile],
            transition: .explicitAdvancePhase,
            maxSteps: 0
        )
        let workflow = AgentWorkflowDefinition(
            id: .discovery,
            inputRequirement: .none,
            phases: [phase],
            outputRequirement: .none,
            maxSelfCorrectionAttempts: -3
        )

        #expect(phase.maxSteps == 1)
        #expect(workflow.maxSelfCorrectionAttempts == 0)
    }

    @Test
    func `SystemHarnessAgentRoleSpec поддерживает parentRoleSlug и workflowID в Codable`() throws {
        let spec = SystemHarnessAgentRoleSpec(
            id: "system.harness.role.docs",
            roleSlug: "docs",
            displayName: "Docs",
            department: .researchAndDiscovery,
            summary: "Documentation specialist",
            promptTemplateName: "system-harness-docs-prompt",
            allowedToolKinds: [.readFile, .writeFile, .editFile, .advancePhase, .completeHandoff],
            filesystemWriteAllowed: true,
            parentRoleSlug: "implementer",
            workflowID: .implement
        )

        let data = try JSONEncoder().encode(spec)
        let decoded = try JSONDecoder().decode(SystemHarnessAgentRoleSpec.self, from: data)
        #expect(decoded == spec)
        #expect(decoded.parentRoleSlug == "implementer")
        #expect(decoded.workflowID == AgentWorkflowID.implement)
    }

    @Test
    func `AgentToolTokens задаёт дефолтную глубину делегирования 1 и токен advance_phase`() {
        #expect(AgentToolTokens.defaultMaxDelegationDepth == 1)
        #expect(AgentToolTokens.minDelegationDepth == 0)
        #expect(AgentToolTokens.maxConfigurableDelegationDepth == 3)
        #expect(AgentToolTokens.advancePhaseToolName == "advance_phase")
        #expect(AgentToolTokens.targetPhaseParam == "target_phase")
        #expect(AgentToolTokens.reasonParam == "reason")
        #expect(AgentToolKind.advancePhase.rawValue == "advance_phase")
        #expect(AgentHarnessCommandKind.advancePhase.rawValue == "advance_phase")
        #expect(!AgentToolKind.advancePhase.isBrowserTool)
        #expect(!AgentToolKind.advancePhase.isReadOnlyDiscovery)
    }

    @Test
    func `ProjectResourceConfig использует maxDelegationDepth 1 по умолчанию и ограничивает диапазон 0...3`() throws {
        let rootURL = URL(fileURLWithPath: "/tmp/mcp-coop-depth-test")
        var config = ProjectResourceConfig(name: "DepthTest", rootDirectoryURL: rootURL)
        #expect(config.maxDelegationDepth == 1)

        config.maxDelegationDepth = 10
        #expect(config.maxDelegationDepth == 3)

        config.maxDelegationDepth = -2
        #expect(config.maxDelegationDepth == 0)

        config.maxDelegationDepth = 2
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let data = try encoder.encode(config)
        let decoded = try decoder.decode(ProjectResourceConfig.self, from: data)
        #expect(decoded.maxDelegationDepth == 2)

        // Проверка декодирования конфига без поля maxDelegationDepth (фолбэк к дефолту 1)
        let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        var legacyDict = try #require(jsonObject)
        legacyDict.removeValue(forKey: "maxDelegationDepth")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyDict)
        let decodedLegacy = try decoder.decode(ProjectResourceConfig.self, from: legacyData)
        #expect(decodedLegacy.maxDelegationDepth == 1)
    }

    @Test
    func `SystemHarnessProviding по умолчанию резолвит воркфлоу роли через workflowDefinition`() {
        let provider = MockWorkflowHarnessProvider()
        #expect(provider.workflowDefinition(for: .review)?.id == .review)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "reviewer"))?.id == .review)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "coordinator")) == nil)
    }
}

// MARK: - Мок провайдера харнеса для проверки резолвинга воркфлоу

private struct MockBlueprint: SystemHarnessBlueprintProtocol {
    let promptNodes: [SystemHarnessPromptNode] = SystemHarnessPromptNode.defaultStandardNodes
    let allowedToolKinds: [AgentToolKind] = [.readFile, .completeHandoff]
    let enabledCommandKinds: [AgentHarnessCommandKind] = [.readFile, .completeHandoff]
    let routePolicy = SystemHarnessCognitiveRoutePolicy()
}

private struct MockWorkflowHarnessProvider: SystemHarnessProviding {
    let skillsCatalogIntroInstruction = ""
    let toolUseGuidelinesText = ""
    let maxReActIterationsReachedNotice = ""

    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        [
            SystemHarnessAgentRoleSpec(
                id: "system.harness.role.reviewer",
                roleSlug: "reviewer",
                displayName: "Reviewer",
                summary: "Code reviewer",
                promptTemplateName: "system-harness-reviewer-prompt",
                allowedToolKinds: [.readFile, .advancePhase, .completeHandoff],
                workflowID: .review
            )
        ]
    }

    func blueprint(for actorTag: AgentInstanceID) -> any SystemHarnessBlueprintProtocol {
        MockBlueprint()
    }

    func defaultRoleDescription(for actorTag: AgentInstanceID) -> String {
        ""
    }

    func defaultSystemPrompt(for actorTag: AgentInstanceID) -> String {
        ""
    }

    func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition {
        AgentToolDefinition(name: kind.rawValue, description: "", properties: [])
    }

    func commandSummary(for kind: AgentHarnessCommandKind) -> String {
        ""
    }

    func workflowDefinition(for workflowID: AgentWorkflowID) -> AgentWorkflowDefinition? {
        guard workflowID == .review else {
            return nil
        }
        return AgentWorkflowDefinition(
            id: .review,
            inputRequirement: WorkflowInputRequirement(requiresInboundHandoffOrScope: true),
            phases: [
                WorkflowPhaseSpec(
                    id: .diffIntake,
                    title: "Diff Intake",
                    preActions: [.collectGitDiff, .loadInboundHandoffs],
                    allowedToolKinds: [.readFile],
                    transition: .automaticOnPreActions,
                    maxSteps: 1
                )
            ],
            outputRequirement: WorkflowOutputRequirement(
                requiresVerdict: true,
                requiresBlockingFindingsOnReject: true
            )
        )
    }
}
