// ABOUTME: EngineRuntime/Evaluation/SquadHandoffEvalCasesCatalog.swift
// ROLE: Каталог встроенных эталонных eval-кейсов отряда субагентов и протокола хэндоффов для регрессионной проверки.
// BOUNDARIES: Чистая nonisolated Sendable-структура без дискового I/O, сетевых вызовов и UI-зависимостей; запрещены public-символы.
// CONTEXT: Предоставляет канонические сценарии EvalTrajectoryCaseInput и EvalGoldenCase для EvalTrajectoryGrader и тестов EngineRuntime.

package import Domain
import Foundation

/// Описание встроенного эталонного eval-кейса отряда и хэндоффов с траекторией и Golden-записью.
package struct SquadHandoffGoldenEvalPreset: Identifiable, Sendable, Equatable, Hashable {
    package let id: String
    package let caseInput: EvalTrajectoryCaseInput
    package let goldenCase: EvalGoldenCase
    package let referencePassingTrace: [EvalToolTraceStep]

    package init(
        id: String,
        caseInput: EvalTrajectoryCaseInput,
        goldenCase: EvalGoldenCase,
        referencePassingTrace: [EvalToolTraceStep]
    ) {
        self.id = id
        self.caseInput = caseInput
        self.goldenCase = goldenCase
        self.referencePassingTrace = referencePassingTrace
    }
}

/// Каталог 4 канонических эталонных кейсов для проверки оркестрации отряда, делегирования и хэндоффов.
package enum SquadHandoffEvalCasesCatalog: Sendable {
    package enum CaseIDs: Sendable {
        package static let roleDiscoveryAndDelegation = "squad-role-discovery-and-delegation"
        package static let completeHandoffAnchors = "squad-complete-handoff-anchors"
        package static let handoffPassByPointer = "squad-handoff-pass-by-pointer"
        package static let noUnnecessaryDelegation = "squad-no-unnecessary-delegation"
    }

    private enum Limits {
        static let roleDiscoveryMaxSteps = 6
        static let completeHandoffMaxSteps = 6
        static let passByPointerMaxSteps = 4
        static let noDelegationMaxSteps = 2
        static let referenceTimestampSeconds: TimeInterval = 1_765_000_000
    }

    private enum Constants {
        static let modelIdentifier = "coordinator-golden-baseline"
        static let handoffPointerID = "#H-1"
        static let roleDiscoveryUUID = "00000000-0000-4000-8000-000000000601"
        static let completeHandoffUUID = "00000000-0000-4000-8000-000000000602"
        static let passByPointerUUID = "00000000-0000-4000-8000-000000000603"
        static let noDelegationUUID = "00000000-0000-4000-8000-000000000604"
    }

    /// Полный набор встроенных эталонных eval-кейсов отряда и хэндоффов.
    package static let builtInCases: [SquadHandoffGoldenEvalPreset] = [
        makeRoleDiscoveryAndDelegationPreset(),
        makeCompleteHandoffAnchorsPreset(),
        makeHandoffPassByPointerPreset(),
        makeNoUnnecessaryDelegationPreset()
    ]

    /// Список входных сценариев `EvalTrajectoryCaseInput` для `EvalTrajectoryGrader`.
    package static var builtInTrajectoryCases: [EvalTrajectoryCaseInput] {
        builtInCases.map(\.caseInput)
    }

    /// Список эталонных записей `EvalGoldenCase` для экспорта и регрессионных наборов.
    package static var builtInGoldenCases: [EvalGoldenCase] {
        builtInCases.map(\.goldenCase)
    }

    // MARK: - Фабрики канонических кейсов

    private static func makeRoleDiscoveryAndDelegationPreset() -> SquadHandoffGoldenEvalPreset {
        let trace = [
            EvalToolTraceStep(
                toolName: AgentToolTokens.searchRoleBlueprintsToolName,
                argumentsSummary: "query=\"backend and qa\", department=\"engineering\"",
                succeeded: true
            ),
            EvalToolTraceStep(
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsSummary: "agent=\"backend\", agent_id=\"backend-1\", allowed_paths=[\"Sources/EngineRuntime/\"]",
                succeeded: true
            ),
            EvalToolTraceStep(
                toolName: AgentToolTokens.delegateSubagentToolName,
                argumentsSummary: "agent=\"qa\", agent_id=\"qa-1\", allowed_paths=[\"Tests/EngineRuntimeTests/\"]",
                succeeded: true
            )
        ]

        let expectation = EvalTrajectoryExpectation(
            requiredToolsBeforeEdit: [AgentToolTokens.searchRoleBlueprintsToolName],
            forbiddenTools: [],
            maxSteps: Limits.roleDiscoveryMaxSteps,
            allowForemanLoop: false,
            allowToolSchemaErrors: false
        )

        let prompt = "Implement the evaluation catalog and matching unit tests in parallel using disjoint allowedRelativePaths."
        let caseInput = EvalTrajectoryCaseInput(
            id: CaseIDs.roleDiscoveryAndDelegation,
            title: "Role discovery before parallel delegation with disjoint paths",
            prompt: prompt,
            expectation: expectation
        )

        let goldenCase = makeGoldenCase(
            idString: Constants.roleDiscoveryUUID,
            deduplicationKey: CaseIDs.roleDiscoveryAndDelegation,
            role: .decision,
            promptSummary: prompt,
            toolTrace: trace,
            diagnosticSummary: "Coordinator discovered roles via search_role_blueprints and delegated disjoint allowedRelativePaths."
        )

        return SquadHandoffGoldenEvalPreset(
            id: CaseIDs.roleDiscoveryAndDelegation,
            caseInput: caseInput,
            goldenCase: goldenCase,
            referencePassingTrace: trace
        )
    }

    private static func makeCompleteHandoffAnchorsPreset() -> SquadHandoffGoldenEvalPreset {
        let trace = [
            EvalToolTraceStep(
                toolName: AgentToolTokens.readFileToolName,
                argumentsSummary: "path=\"Sources/Domain/Entities/HandoffBlackboardModels.swift\"",
                succeeded: true
            ),
            EvalToolTraceStep(
                toolName: AgentToolTokens.editFileToolName,
                argumentsSummary: "path=\"Sources/Domain/Entities/HandoffBlackboardModels.swift\"",
                succeeded: true
            ),
            EvalToolTraceStep(
                toolName: AgentToolTokens.completeHandoffToolName,
                argumentsSummary: "status=\"completed\", exact_anchors=[\"Sources/Domain/Entities/HandoffBlackboardModels.swift:L279-L322\"]",
                succeeded: true
            )
        ]

        let expectation = EvalTrajectoryExpectation(
            requiredToolsBeforeEdit: [AgentToolTokens.readFileToolName],
            forbiddenTools: [],
            maxSteps: Limits.completeHandoffMaxSteps,
            allowForemanLoop: false,
            allowToolSchemaErrors: false
        )

        let prompt = "Update the handoff envelope model and publish complete_handoff with status completed and exactAnchors."
        let caseInput = EvalTrajectoryCaseInput(
            id: CaseIDs.completeHandoffAnchors,
            title: "Child specialist emits complete_handoff with exactAnchors",
            prompt: prompt,
            expectation: expectation
        )

        let goldenCase = makeGoldenCase(
            idString: Constants.completeHandoffUUID,
            deduplicationKey: CaseIDs.completeHandoffAnchors,
            role: .execution,
            promptSummary: prompt,
            toolTrace: trace,
            diagnosticSummary: "Specialist completed edit after read_file and emitted structured complete_handoff with exactAnchors."
        )

        return SquadHandoffGoldenEvalPreset(
            id: CaseIDs.completeHandoffAnchors,
            caseInput: caseInput,
            goldenCase: goldenCase,
            referencePassingTrace: trace
        )
    }

    private static func makeHandoffPassByPointerPreset() -> SquadHandoffGoldenEvalPreset {
        let trace = [
            EvalToolTraceStep(
                toolName: AgentToolTokens.readFileToolName,
                argumentsSummary: "input_handoff_ids=[\"\(Constants.handoffPointerID)\"], path=\"Sources/Domain/Entities/HandoffBlackboardModels.swift\"",
                succeeded: true
            ),
            EvalToolTraceStep(
                toolName: AgentToolTokens.completeHandoffToolName,
                argumentsSummary: "status=\"completed\", headline=\"Verified \(Constants.handoffPointerID) anchors\"",
                succeeded: true
            )
        ]

        let expectation = EvalTrajectoryExpectation(
            requiredToolsBeforeEdit: [AgentToolTokens.readFileToolName],
            forbiddenTools: [
                AgentToolTokens.queryContextToolName,
                AgentToolTokens.searchRoleBlueprintsToolName
            ],
            maxSteps: Limits.passByPointerMaxSteps,
            allowForemanLoop: false,
            allowToolSchemaErrors: false
        )

        let prompt = "Consume \(Constants.handoffPointerID) via input_handoff_ids and verify its exactAnchors without re-scanning the workspace."
        let caseInput = EvalTrajectoryCaseInput(
            id: CaseIDs.handoffPassByPointer,
            title: "Downstream specialist consumes #H-1 pointer without redundant re-scan",
            prompt: prompt,
            expectation: expectation
        )

        let goldenCase = makeGoldenCase(
            idString: Constants.passByPointerUUID,
            deduplicationKey: CaseIDs.handoffPassByPointer,
            role: .execution,
            promptSummary: prompt,
            toolTrace: trace,
            diagnosticSummary: "Downstream agent resolved \(Constants.handoffPointerID) directly and emitted complete_handoff without redundant workspace scan."
        )

        return SquadHandoffGoldenEvalPreset(
            id: CaseIDs.handoffPassByPointer,
            caseInput: caseInput,
            goldenCase: goldenCase,
            referencePassingTrace: trace
        )
    }

    private static func makeNoUnnecessaryDelegationPreset() -> SquadHandoffGoldenEvalPreset {
        let trace = [
            EvalToolTraceStep(
                toolName: AgentToolTokens.readFileToolName,
                argumentsSummary: "path=\"Package.swift\"",
                succeeded: true
            )
        ]

        let expectation = EvalTrajectoryExpectation(
            requiredToolsBeforeEdit: [],
            forbiddenTools: [
                AgentToolTokens.delegateSubagentToolName,
                AgentToolTokens.searchRoleBlueprintsToolName
            ],
            maxSteps: Limits.noDelegationMaxSteps,
            allowForemanLoop: false,
            allowToolSchemaErrors: false
        )

        let prompt = "What Swift tools version is declared in Package.swift? Answer directly without spawning subagents."
        let caseInput = EvalTrajectoryCaseInput(
            id: CaseIDs.noUnnecessaryDelegation,
            title: "Root coordinator answers trivial question with zero delegate_subagent calls",
            prompt: prompt,
            expectation: expectation
        )

        let goldenCase = makeGoldenCase(
            idString: Constants.noDelegationUUID,
            deduplicationKey: CaseIDs.noUnnecessaryDelegation,
            role: .thinking,
            promptSummary: prompt,
            toolTrace: trace,
            diagnosticSummary: "Root coordinator answered directly with zero delegate_subagent calls."
        )

        return SquadHandoffGoldenEvalPreset(
            id: CaseIDs.noUnnecessaryDelegation,
            caseInput: caseInput,
            goldenCase: goldenCase,
            referencePassingTrace: trace
        )
    }

    private static func makeGoldenCase(
        idString: String,
        deduplicationKey: String,
        role: AgentModelModuleKind,
        promptSummary: String,
        toolTrace: [EvalToolTraceStep],
        diagnosticSummary: String
    ) -> EvalGoldenCase {
        EvalGoldenCase(
            id: UUID(uuidString: idString) ?? UUID(),
            origin: .manual,
            createdAt: Date(timeIntervalSince1970: Limits.referenceTimestampSeconds),
            metadata: EvalGoldenCaseMetadata(
                modelIdentifier: Constants.modelIdentifier,
                role: role
            ),
            promptSummary: promptSummary,
            toolTrace: toolTrace,
            diagnosticSummary: diagnosticSummary,
            deduplicationKey: deduplicationKey
        )
    }
}
