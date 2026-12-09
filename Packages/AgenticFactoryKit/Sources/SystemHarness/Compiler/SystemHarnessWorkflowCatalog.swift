// ABOUTME: SystemHarness/Compiler/SystemHarnessWorkflowCatalog.swift
// ROLE: Декларативный каталог 7 базовых детерминированных воркфлоу ролей системного харнеса.
// BOUNDARIES: nonisolated; запрещены I/O с диска, UI-фреймворки и хардкод промптов ролей.
// CONTEXT: Источник истины для фазовых пайплайнов (discovery, plan, implement, debug, review, qa, browser) в SystemHarness.

package import Domain

/// Декларативный каталог встроенных детерминированных воркфлоу ролей субагентов.
package enum SystemHarnessWorkflowCatalog: Sendable {
    private enum StepLimits {
        static let preActionOnly: Int = 1
        static let handoff: Int = 2
        static let evidence: Int = 3
        static let focused: Int = 4
        static let isolate: Int = 5
        static let standard: Int = 6
        static let extended: Int = 8
    }

    private enum PhaseTitles {
        static let ground = "Ground"
        static let groundAndRead = "Ground & Read"
        static let scan = "Scan"
        static let design = "Design"
        static let mutate = "Mutate"
        static let verify = "Verify"
        static let reproduce = "Reproduce"
        static let isolate = "Isolate"
        static let minimalFix = "Minimal Fix"
        static let verifyFix = "Verify Fix"
        static let diffIntake = "Diff Intake"
        static let audit = "Audit"
        static let readSpecAndDiff = "Read Spec & Diff"
        static let authorTests = "Author Tests"
        static let executeSuite = "Execute Suite"
        static let navigateAndInspect = "Navigate & Inspect"
        static let evidence = "Evidence"
        static let handoff = "Handoff"
        static let specHandoff = "Spec Handoff"
        static let verdictHandoff = "Verdict Handoff"
    }

    private static let readOnlyCodeTools: [AgentToolKind] = [.readFile, .searchCodebase, .queryContext]

    /// Все встроенные определения воркфлоу в порядке каталога.
    package static let allDefinitions: [AgentWorkflowDefinition] = [
        discovery,
        plan,
        implement,
        debug,
        review,
        qa,
        browser
    ]

    /// Возвращает декларативное определение воркфлоу по его идентификатору.
    package static func definition(for workflowID: AgentWorkflowID) -> AgentWorkflowDefinition {
        switch workflowID {
        case .discovery:
            discovery
        case .plan:
            plan
        case .implement:
            implement
        case .debug:
            debug
        case .review:
            review
        case .qa:
            qa
        case .browser:
            browser
        }
    }

    // MARK: - Базовые воркфлоу

    package static let discovery = AgentWorkflowDefinition(
        id: .discovery,
        inputRequirement: WorkflowInputRequirement(requiresObjective: true),
        phases: [
            automaticGroundPhase(preActions: [.queryTargetContextNodes]),
            WorkflowPhaseSpec(
                id: .scan,
                title: PhaseTitles.scan,
                allowedToolKinds: readOnlyCodeTools + [.advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.standard
            ),
            terminalHandoffPhase()
        ],
        outputRequirement: WorkflowOutputRequirement(requiresExactAnchors: true)
    )

    package static let plan = AgentWorkflowDefinition(
        id: .plan,
        inputRequirement: WorkflowInputRequirement(requiresObjective: true),
        phases: [
            automaticGroundPhase(preActions: [.queryTargetContextNodes, .loadInboundHandoffs]),
            WorkflowPhaseSpec(
                id: .design,
                title: PhaseTitles.design,
                allowedToolKinds: readOnlyCodeTools + [.advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.standard
            ),
            terminalHandoffPhase(title: PhaseTitles.specHandoff)
        ],
        outputRequirement: WorkflowOutputRequirement(requiresExactAnchors: true)
    )

    package static let implement = AgentWorkflowDefinition(
        id: .implement,
        inputRequirement: WorkflowInputRequirement(
            requiresObjective: true,
            requiresAllowedPaths: true
        ),
        phases: [
            WorkflowPhaseSpec(
                id: .ground,
                title: PhaseTitles.groundAndRead,
                preActions: [.queryTargetContextNodes, .loadInboundHandoffs],
                allowedToolKinds: readOnlyCodeTools + [.advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.focused
            ),
            WorkflowPhaseSpec(
                id: .mutate,
                title: PhaseTitles.mutate,
                allowedToolKinds: readOnlyCodeTools + [.writeFile, .editFile, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.extended
            ),
            WorkflowPhaseSpec(
                id: .verify,
                title: PhaseTitles.verify,
                allowedToolKinds: [.readFile, .runCommand, .advancePhase],
                transition: .automaticOnVerificationPass,
                maxSteps: StepLimits.focused,
                retryTargetPhaseID: .mutate
            ),
            terminalHandoffPhase()
        ],
        outputRequirement: WorkflowOutputRequirement(
            requiresExactAnchors: true,
            requiresVerificationEvidence: true
        )
    )

    package static let debug = AgentWorkflowDefinition(
        id: .debug,
        inputRequirement: WorkflowInputRequirement(
            requiresObjective: true,
            requiresAllowedPaths: true
        ),
        phases: [
            WorkflowPhaseSpec(
                id: .reproduce,
                title: PhaseTitles.reproduce,
                preActions: [.queryTargetContextNodes, .loadInboundHandoffs],
                allowedToolKinds: readOnlyCodeTools + [.runCommand, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.focused
            ),
            WorkflowPhaseSpec(
                id: .isolate,
                title: PhaseTitles.isolate,
                allowedToolKinds: readOnlyCodeTools + [.advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.isolate
            ),
            WorkflowPhaseSpec(
                id: .minimalFix,
                title: PhaseTitles.minimalFix,
                allowedToolKinds: [.readFile, .writeFile, .editFile, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.focused
            ),
            WorkflowPhaseSpec(
                id: .verifyFix,
                title: PhaseTitles.verifyFix,
                allowedToolKinds: [.readFile, .runCommand],
                transition: .automaticOnVerificationPass,
                maxSteps: StepLimits.focused,
                retryTargetPhaseID: .minimalFix
            ),
            terminalHandoffPhase()
        ],
        outputRequirement: WorkflowOutputRequirement(
            requiresExactAnchors: true,
            requiresVerificationEvidence: true
        )
    )

    package static let review = AgentWorkflowDefinition(
        id: .review,
        inputRequirement: WorkflowInputRequirement(requiresInboundHandoffOrScope: true),
        phases: [
            WorkflowPhaseSpec(
                id: .diffIntake,
                title: PhaseTitles.diffIntake,
                preActions: [.collectGitDiff, .loadInboundHandoffs],
                allowedToolKinds: readOnlyCodeTools,
                transition: .automaticOnPreActions,
                maxSteps: StepLimits.preActionOnly
            ),
            WorkflowPhaseSpec(
                id: .audit,
                title: PhaseTitles.audit,
                allowedToolKinds: readOnlyCodeTools + [.runCommand, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.standard
            ),
            terminalHandoffPhase(title: PhaseTitles.verdictHandoff)
        ],
        outputRequirement: WorkflowOutputRequirement(
            requiresExactAnchors: true,
            requiresVerdict: true,
            requiresBlockingFindingsOnReject: true
        )
    )

    package static let qa = AgentWorkflowDefinition(
        id: .qa,
        inputRequirement: WorkflowInputRequirement(
            requiresObjective: true,
            requiresAllowedPaths: true,
            requiresInboundHandoffOrScope: true
        ),
        phases: [
            WorkflowPhaseSpec(
                id: .read,
                title: PhaseTitles.readSpecAndDiff,
                preActions: [.collectGitDiff, .loadInboundHandoffs],
                allowedToolKinds: readOnlyCodeTools + [.advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.focused
            ),
            WorkflowPhaseSpec(
                id: .authorTests,
                title: PhaseTitles.authorTests,
                allowedToolKinds: [.readFile, .writeFile, .editFile, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.standard
            ),
            WorkflowPhaseSpec(
                id: .executeSuite,
                title: PhaseTitles.executeSuite,
                allowedToolKinds: [.readFile, .runCommand],
                transition: .automaticOnVerificationPass,
                maxSteps: StepLimits.focused,
                retryTargetPhaseID: .authorTests
            ),
            terminalHandoffPhase()
        ],
        outputRequirement: WorkflowOutputRequirement(
            requiresExactAnchors: true,
            requiresVerificationEvidence: true
        )
    )

    package static let browser = AgentWorkflowDefinition(
        id: .browser,
        inputRequirement: WorkflowInputRequirement(requiresObjective: true),
        phases: [
            WorkflowPhaseSpec(
                id: .navigateInspect,
                title: PhaseTitles.navigateAndInspect,
                allowedToolKinds: [.browserNavigate, .browserSnapshot, .browserAct, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.extended
            ),
            WorkflowPhaseSpec(
                id: .captureEvidence,
                title: PhaseTitles.evidence,
                allowedToolKinds: [.browserSnapshot, .browserScreenshot, .advancePhase],
                transition: .explicitAdvancePhase,
                maxSteps: StepLimits.evidence
            ),
            terminalHandoffPhase()
        ],
        outputRequirement: WorkflowOutputRequirement()
    )

    // MARK: - Переиспользуемые фабрики фаз

    private static func automaticGroundPhase(preActions: [WorkflowPreActionKind]) -> WorkflowPhaseSpec {
        WorkflowPhaseSpec(
            id: .ground,
            title: PhaseTitles.ground,
            preActions: preActions,
            allowedToolKinds: readOnlyCodeTools,
            transition: .automaticOnPreActions,
            maxSteps: StepLimits.preActionOnly
        )
    }

    private static func terminalHandoffPhase(title: String = PhaseTitles.handoff) -> WorkflowPhaseSpec {
        WorkflowPhaseSpec(
            id: .handoff,
            title: title,
            allowedToolKinds: [.completeHandoff],
            transition: .terminalHandoff,
            maxSteps: StepLimits.handoff
        )
    }
}
