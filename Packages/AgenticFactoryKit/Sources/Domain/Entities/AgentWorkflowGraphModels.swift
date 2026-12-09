// ABOUTME: Domain/Entities/AgentWorkflowGraphModels.swift
// ROLE: Декларативные модели графа воркфлоу, фаз, переходов, пред-действий и контрактов I/O субагентов.
// BOUNDARIES: Запрещены исполнители фаз, загрузка датасетов с диска и зависимости от Engine*/UI.
// CONTEXT: Чистые Sendable/Codable-структуры для детерминированного фазового конвейера SystemHarness и EngineRuntime.

// MARK: - Идентификаторы воркфлоу и фаз

/// Канонический идентификатор базового детерминированного воркфлоу роли.
package enum AgentWorkflowID: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case discovery
    case plan
    case implement
    case debug
    case review
    case qa
    case browser

    package var id: String {
        rawValue
    }
}

/// Канонический идентификатор фазы внутри детерминированного воркфлоу агента.
package enum WorkflowPhaseID: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case ground
    case scan
    case design
    case read
    case mutate
    case verify
    case reproduce
    case isolate
    case minimalFix = "minimal_fix"
    case verifyFix = "verify_fix"
    case diffIntake = "diff_intake"
    case audit
    case authorTests = "author_tests"
    case executeSuite = "execute_suite"
    case navigateInspect = "navigate_inspect"
    case captureEvidence = "capture_evidence"
    case handoff

    package var id: String {
        rawValue
    }
}

// MARK: - Пред-действия и правила переходов фаз

/// Детерминированное пред-действие, выполняемое движком до первого шага LLM в фазе.
package enum WorkflowPreActionKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case queryTargetContextNodes = "query_target_context_nodes"
    case collectGitDiff = "collect_git_diff"
    case loadInboundHandoffs = "load_inbound_handoffs"

    package var id: String {
        rawValue
    }
}

/// Правило перехода из текущей фазы воркфлоу к следующей фазе или завершению.
package enum WorkflowTransitionKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case automaticOnPreActions = "automatic_on_pre_actions"
    case explicitAdvancePhase = "explicit_advance_phase"
    case automaticOnVerificationPass = "automatic_on_verification_pass"
    case terminalHandoff = "terminal_handoff"

    package var id: String {
        rawValue
    }
}

// MARK: - Спецификация фазы и контрактов ввода/вывода

/// Декларативная спецификация одной фазы детерминированного воркфлоу.
package struct WorkflowPhaseSpec: Identifiable, Codable, Sendable, Equatable, Hashable {
    package static let minMaxSteps: Int = 1

    package let id: WorkflowPhaseID
    package let title: String
    package let preActions: [WorkflowPreActionKind]
    package let allowedToolKinds: [AgentToolKind]
    package let transition: WorkflowTransitionKind
    package let maxSteps: Int
    package let retryTargetPhaseID: WorkflowPhaseID?

    package init(
        id: WorkflowPhaseID,
        title: String,
        preActions: [WorkflowPreActionKind] = [],
        allowedToolKinds: [AgentToolKind],
        transition: WorkflowTransitionKind,
        maxSteps: Int,
        retryTargetPhaseID: WorkflowPhaseID? = nil
    ) {
        self.id = id
        self.title = title
        self.preActions = preActions
        self.allowedToolKinds = allowedToolKinds
        self.transition = transition
        self.maxSteps = max(Self.minMaxSteps, maxSteps)
        self.retryTargetPhaseID = retryTargetPhaseID
    }
}

/// Декларативные требования к входным данным при делегировании субагента (Input Gate).
package struct WorkflowInputRequirement: Codable, Sendable, Equatable, Hashable {
    package static let none = WorkflowInputRequirement()

    package let requiresObjective: Bool
    package let requiresAllowedPaths: Bool
    package let requiresInboundHandoffOrScope: Bool
    package let requiresVerificationCommand: Bool

    package init(
        requiresObjective: Bool = false,
        requiresAllowedPaths: Bool = false,
        requiresInboundHandoffOrScope: Bool = false,
        requiresVerificationCommand: Bool = false
    ) {
        self.requiresObjective = requiresObjective
        self.requiresAllowedPaths = requiresAllowedPaths
        self.requiresInboundHandoffOrScope = requiresInboundHandoffOrScope
        self.requiresVerificationCommand = requiresVerificationCommand
    }
}

/// Декларативные требования к итоговому хэндоффу `#H-N` субагента (Output Gate).
package struct WorkflowOutputRequirement: Codable, Sendable, Equatable, Hashable {
    package static let none = WorkflowOutputRequirement()

    package let requiresExactAnchors: Bool
    package let requiresVerdict: Bool
    package let requiresBlockingFindingsOnReject: Bool
    package let requiresVerificationEvidence: Bool

    package init(
        requiresExactAnchors: Bool = false,
        requiresVerdict: Bool = false,
        requiresBlockingFindingsOnReject: Bool = false,
        requiresVerificationEvidence: Bool = false
    ) {
        self.requiresExactAnchors = requiresExactAnchors
        self.requiresVerdict = requiresVerdict
        self.requiresBlockingFindingsOnReject = requiresBlockingFindingsOnReject
        self.requiresVerificationEvidence = requiresVerificationEvidence
    }
}

// MARK: - Полное определение воркфлоу

/// Полное декларативное описание детерминированного воркфлоу роли агента.
package struct AgentWorkflowDefinition: Identifiable, Codable, Sendable, Equatable, Hashable {
    package static let defaultMaxSelfCorrectionAttempts: Int = 2
    package static let minSelfCorrectionAttempts: Int = 0

    package let id: AgentWorkflowID
    package let parentWorkflowID: AgentWorkflowID?
    package let inputRequirement: WorkflowInputRequirement
    package let phases: [WorkflowPhaseSpec]
    package let outputRequirement: WorkflowOutputRequirement
    package let maxSelfCorrectionAttempts: Int

    package init(
        id: AgentWorkflowID,
        parentWorkflowID: AgentWorkflowID? = nil,
        inputRequirement: WorkflowInputRequirement,
        phases: [WorkflowPhaseSpec],
        outputRequirement: WorkflowOutputRequirement,
        maxSelfCorrectionAttempts: Int = defaultMaxSelfCorrectionAttempts
    ) {
        self.id = id
        self.parentWorkflowID = parentWorkflowID
        self.inputRequirement = inputRequirement
        self.phases = phases
        self.outputRequirement = outputRequirement
        self.maxSelfCorrectionAttempts = max(Self.minSelfCorrectionAttempts, maxSelfCorrectionAttempts)
    }
}
