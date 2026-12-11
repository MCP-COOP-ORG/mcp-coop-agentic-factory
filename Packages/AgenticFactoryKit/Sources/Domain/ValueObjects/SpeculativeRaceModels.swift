// ABOUTME: Domain/ValueObjects/SpeculativeRaceModels.swift
// ROLE: Чистые доменные модели состояния, верификации, кандидатов и итога спекулятивной гонки APFS CoW.
// BOUNDARIES: Чистый Domain value-type; запрещены UI, SwiftUI, @MainActor и файловый I/O.
// CONTEXT: Передаётся через RuntimeDomainEvent от SpeculativeRaceOrchestrator в PresentationState и FeatureSourceControl.

package import Foundation

/// Жизненный цикл спекулятивной гонки двух изолированных кандидатов APFS CoW.
package enum SpeculativeRaceStatus: String, Codable, Sendable, Equatable, Hashable {
    case running
    case readyForReview
    case applied
    case discarded
    case failed
}

/// Исход автоматической верификации изменений кандидата в изолированном CoW-клоне.
package enum SpeculativeRaceVerificationStatus: String, Codable, Sendable, Equatable, Hashable {
    case passed
    case failed
    case skipped
}

/// Результат выполнения, верификации и оценки одного кандидата спекулятивной гонки.
package struct SpeculativeRaceCandidateResult: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let id: UUID
    package let label: String
    package let modelDisplayName: String
    package let delta: ShadowExecutionDelta
    package let verificationStatus: SpeculativeRaceVerificationStatus
    package let judgeScore: Double?
    package let totalTokens: Int
    package let summaryText: String

    package init(
        id: UUID = UUID(),
        label: String,
        modelDisplayName: String,
        delta: ShadowExecutionDelta,
        verificationStatus: SpeculativeRaceVerificationStatus = .skipped,
        judgeScore: Double? = nil,
        totalTokens: Int = 0,
        summaryText: String = ""
    ) {
        self.id = id
        self.label = label
        self.modelDisplayName = modelDisplayName
        self.delta = delta
        self.verificationStatus = verificationStatus
        self.judgeScore = judgeScore
        self.totalTokens = totalTokens
        self.summaryText = summaryText
    }
}

/// Консолидированный результат спекулятивной гонки для инспекции и выбора победителя.
package struct SpeculativeRaceOutcome: Codable, Sendable, Equatable, Hashable {
    package let raceID: UUID
    package let sessionID: UUID
    package let candidates: [SpeculativeRaceCandidateResult]
    package let recommendedCandidateID: UUID?
    package let status: SpeculativeRaceStatus
    package let errorMessage: String?

    package init(
        raceID: UUID,
        sessionID: UUID,
        candidates: [SpeculativeRaceCandidateResult],
        recommendedCandidateID: UUID? = nil,
        status: SpeculativeRaceStatus,
        errorMessage: String? = nil
    ) {
        self.raceID = raceID
        self.sessionID = sessionID
        self.candidates = candidates
        self.recommendedCandidateID = recommendedCandidateID
        self.status = status
        self.errorMessage = errorMessage
    }

    /// Возвращает кандидата по явному ID либо рекомендованного / первого кандидата при `id == nil`.
    package func candidate(id: UUID?) -> SpeculativeRaceCandidateResult? {
        if let id, let explicit = candidates.first(where: { $0.id == id }) {
            return explicit
        }
        if let recommendedCandidateID,
           let recommended = candidates.first(where: { $0.id == recommendedCandidateID }) {
            return recommended
        }
        return candidates.first
    }
}
