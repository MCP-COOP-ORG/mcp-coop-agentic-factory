// ABOUTME: EngineRuntime/Execution/Workflow/WorkflowOutputValidator.swift
// ROLE: Детерминированный валидатор выходного контракта #H-N субагента по WorkflowOutputRequirement (Output Gate).
// BOUNDARIES: Nonisolated Sendable-тип; запрещены LLM-вызовы, дисковый I/O и UI-зависимости.
// CONTEXT: Вызывается в CompleteHandoffToolExecutor для проверки якорей, вердикта, блокеров и доказательств проверки.

package import Domain
import Foundation

/// Входные данные хэндоффа для проверки по `WorkflowOutputRequirement`.
struct HandoffOutputValidationInput: Sendable {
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

/// Детерминированный валидатор выходного контракта воркфлоу (`Output Gate`) для `complete_handoff`.
enum WorkflowOutputValidator: Sendable {
    private enum Tokens {
        static let approvedVerdict = "VERDICT: APPROVED"
        static let changesRequestedVerdict = "VERDICT: CHANGES_REQUESTED"
        static let errorPrefix = "Workflow output validation failed for workflow '"
        static let missingInfix = "': "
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
        static let verificationKeywords: [String] = [
            "verif", "test", "build", "pass", "exit 0", "exit_code",
            "lint", "audit", "check", "succeed", "failed",
            "провер", "тест", "сборк", "аудит"
        ]
    }

    /// Проверяет полезную нагрузку `complete_handoff` по `WorkflowOutputRequirement`; возвращает ошибку или `nil`.
    package static func validate(
        _ input: HandoffOutputValidationInput,
        requirement: WorkflowOutputRequirement,
        workflowID: AgentWorkflowID
    ) -> String? {
        if input.status == .architecturalBlocker {
            return nil
        }

        var violations: [String] = []
        let combinedVerdictText = "\(input.headline)\(AgentToolTokens.newlineString)\(input.summary)".uppercased()
        let hasApproved = combinedVerdictText.contains(Tokens.approvedVerdict)
        let hasChangesRequested = combinedVerdictText.contains(Tokens.changesRequestedVerdict)

        if requirement.requiresExactAnchors,
           input.status == .completed,
           input.exactAnchors.isEmpty {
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
           input.exactAnchors.isEmpty,
           input.openRisks.isEmpty {
            violations.append(Tokens.missingBlockingFindingsMessage)
        }

        if requirement.requiresVerificationEvidence,
           input.status == .completed,
           !containsVerificationEvidence(summary: input.summary, openRisks: input.openRisks) {
            violations.append(Tokens.missingVerificationEvidenceMessage)
        }

        guard !violations.isEmpty else {
            return nil
        }
        let details = violations.joined(separator: "; ")
        return "\(Tokens.errorPrefix)\(workflowID.rawValue)\(Tokens.missingInfix)\(details)\(Tokens.retrySuffix)"
    }

    private static func containsVerificationEvidence(summary: String, openRisks: [String]) -> Bool {
        let corpus = ([summary] + openRisks)
            .joined(separator: AgentToolTokens.newlineString)
            .lowercased()
        return Tokens.verificationKeywords.contains { corpus.contains($0) }
    }
}
