// ABOUTME: EngineRuntime/Execution/Workflow/WorkflowOutputValidator.swift
// ROLE: Детерминированный валидатор выходного контракта #H-N субагента по WorkflowOutputRequirement (Output Gate).
// BOUNDARIES: Nonisolated Sendable-тип; запрещены LLM-вызовы, дисковый I/O и UI-зависимости.
// CONTEXT: Вызывается в CompleteHandoffToolExecutor для проверки якорей, вердикта, блокеров и доказательств проверки.

package import Domain
import Foundation

/// Валидированная полезная нагрузка `complete_handoff` для проверки Output Gate и публикации `#H-N`.
package struct HandoffOutputPayload: Sendable {
    package let status: HandoffOutcomeStatus
    package let headline: String
    package let summary: String
    package let exactAnchors: [HandoffExactAnchor]
    package let openRisks: [String]

    package init(
        status: HandoffOutcomeStatus,
        headline: String,
        summary: String,
        exactAnchors: [HandoffExactAnchor],
        openRisks: [String]
    ) {
        self.status = status
        self.headline = headline
        self.summary = summary
        self.exactAnchors = exactAnchors
        self.openRisks = openRisks
    }
}

/// Контекст проверки выходного контракта воркфлоу с учётом прав роли и статуса верификации.
package struct WorkflowOutputValidationContext: Sendable {
    package let workflowID: AgentWorkflowID
    package let requirement: WorkflowOutputRequirement
    package let roleSupportsShellVerification: Bool
    package let verificationState: WorkflowVerificationState

    package init(
        workflowID: AgentWorkflowID,
        requirement: WorkflowOutputRequirement,
        roleSupportsShellVerification: Bool = true,
        verificationState: WorkflowVerificationState = .notApplicable
    ) {
        self.workflowID = workflowID
        self.requirement = requirement
        self.roleSupportsShellVerification = roleSupportsShellVerification
        self.verificationState = verificationState
    }
}

/// Детерминированный валидатор выходного контракта воркфлоу (`Output Gate`) для `complete_handoff`.
enum WorkflowOutputValidator: Sendable {
    private enum Tokens {
        static let approvedVerdict = "VERDICT: APPROVED"
        static let changesRequestedVerdict = "VERDICT: CHANGES_REQUESTED"
        static let errorPrefix = "Workflow output validation failed for workflow '"
        static let missingInfix = "': "
        static let violationSeparator = "; "
        static let retrySuffix = " Fix the complete_handoff payload and retry."
        static let missingAnchorsMessage =
            "missing required non-empty 'exact_anchors' with file paths/line ranges"
        static let missingVerdictMessage =
            "missing required verdict marker ('VERDICT: APPROVED' or 'VERDICT: CHANGES_REQUESTED') in headline/summary"
        static let ambiguousVerdictMessage =
            "ambiguous verdict: specify only one of 'VERDICT: APPROVED' or 'VERDICT: CHANGES_REQUESTED'"
        static let missingBlockingFindingsMessage =
            "missing blocking findings ('exact_anchors' or 'open_risks') for 'VERDICT: CHANGES_REQUESTED'"
        static let missingVerificationEvidenceMessage =
            "missing verification evidence (command/test/build/check outcome) in summary or open_risks"
        static let positiveVerificationMarkers: [String] = [
            "exit 0", "exit_code: 0", "passed", "succeeded", "verified",
            "0 warnings", "0 errors", "build ok", "tests pass", "checks pass",
            "проверка пройдена", "тесты прошли", "сборка успешна", "аудит пройден"
        ]
        static let negationMarkers: [String] = [
            "did not run", "didn't run", "not run", "skipped verification",
            "no verification", "failed to verify", "without running",
            "не запускал", "не проверял", "пропущена проверка"
        ]
    }

    /// Проверяет полезную нагрузку `complete_handoff` по `WorkflowOutputRequirement`; возвращает ошибку или `nil`.
    package static func validate(
        _ payload: HandoffOutputPayload,
        context: WorkflowOutputValidationContext
    ) -> String? {
        if payload.status == .architecturalBlocker {
            return nil
        }

        let requirement = context.requirement
        var violations: [String] = []
        let combinedVerdictText = "\(payload.headline)\(AgentToolTokens.newlineString)\(payload.summary)".uppercased()
        let hasApproved = combinedVerdictText.contains(Tokens.approvedVerdict)
        let hasChangesRequested = combinedVerdictText.contains(Tokens.changesRequestedVerdict)

        if requirement.requiresExactAnchors,
           payload.status == .completed,
           payload.exactAnchors.isEmpty {
            violations.append(Tokens.missingAnchorsMessage)
        }

        if requirement.requiresVerdict {
            if hasApproved, hasChangesRequested {
                violations.append(Tokens.ambiguousVerdictMessage)
            } else if !hasApproved, !hasChangesRequested {
                violations.append(Tokens.missingVerdictMessage)
            }
        }

        if requirement.requiresBlockingFindingsOnReject,
           hasChangesRequested,
           payload.exactAnchors.isEmpty,
           payload.openRisks.isEmpty {
            violations.append(Tokens.missingBlockingFindingsMessage)
        }

        if requirement.requiresVerificationEvidence,
           payload.status == .completed,
           context.roleSupportsShellVerification,
           !isVerificationSatisfied(payload: payload, state: context.verificationState) {
            violations.append(Tokens.missingVerificationEvidenceMessage)
        }

        guard !violations.isEmpty else {
            return nil
        }
        let details = violations.joined(separator: Tokens.violationSeparator)
        return "\(Tokens.errorPrefix)\(context.workflowID.rawValue)\(Tokens.missingInfix)\(details)\(Tokens.retrySuffix)"
    }

    private static func isVerificationSatisfied(
        payload: HandoffOutputPayload,
        state: WorkflowVerificationState
    ) -> Bool {
        switch state {
        case .passed:
            true
        case .pending:
            hasPositiveVerificationEvidence(in: payload.summary) || !payload.openRisks.isEmpty
        case .notApplicable:
            hasPositiveVerificationEvidence(in: payload.summary)
        }
    }

    private static func hasPositiveVerificationEvidence(in summary: String) -> Bool {
        let lowercased = summary.lowercased()
        if Tokens.negationMarkers.contains(where: { lowercased.contains($0) }) {
            return false
        }
        return Tokens.positiveVerificationMarkers.contains { lowercased.contains($0) }
    }
}
