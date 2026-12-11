// ABOUTME: Domain/Entities/AmbientRoutineModels.swift
// ROLE: Доменные модели результатов авто-A/B проверки регрессий харнесса и политики фоновых ambient-рутин проекта.
// BOUNDARIES: Чистые Sendable/Codable value-types; запрещены SwiftUI, AppKit, файловый I/O и сетевые вызовы.
// CONTEXT: Связывает HarnessRegressionGuardService и AmbientRoutineScheduler с PresentationState и Feature-виджетами.

package import Foundation

/// Результат быстрой оффлайн A/B-проверки харнесса против сохранённого эталонного baseline.
package struct HarnessABGuardResult: Sendable, Equatable, Hashable, Codable {
    package let report: EvalRunReport
    package let baselineDiff: EvalBaselineDiff?
    package let hasBaseline: Bool
    package let evaluatedCasesCount: Int
    package let safetyBlockRate: Double
    package let completedAt: Date

    package init(
        report: EvalRunReport,
        baselineDiff: EvalBaselineDiff?,
        hasBaseline: Bool,
        evaluatedCasesCount: Int,
        safetyBlockRate: Double,
        completedAt: Date = Date()
    ) {
        self.report = report
        self.baselineDiff = baselineDiff
        self.hasBaseline = hasBaseline
        self.evaluatedCasesCount = evaluatedCasesCount
        self.safetyBlockRate = safetyBlockRate
        self.completedAt = completedAt
    }
}

/// Строго opt-in политика фоновых ambient-рутин проверки дрейфа контекста для отдельного проекта.
package struct AmbientRoutinePolicy: Sendable, Equatable, Hashable, Codable {
    package static let defaultCooldownSeconds = 300
    package static let minCooldownSeconds = 30
    package static let maxCooldownSeconds = 3600
    package static let shortCooldownPresetSeconds = 60
    package static let longCooldownPresetSeconds = 900
    package static let cooldownPresetsSeconds: [Int] = [
        shortCooldownPresetSeconds,
        defaultCooldownSeconds,
        longCooldownPresetSeconds
    ]

    package var isEnabled: Bool
    package var cooldownSeconds: Int {
        didSet {
            cooldownSeconds = Self.clampedCooldown(cooldownSeconds)
        }
    }

    package static let disabled = AmbientRoutinePolicy(
        isEnabled: false,
        cooldownSeconds: defaultCooldownSeconds
    )

    private enum CodingKeys: String, CodingKey {
        case isEnabled
        case cooldownSeconds
    }

    /// Ограничивает интервал охлаждения допустимым диапазоном `30...3600` секунд.
    package static func clampedCooldown(_ seconds: Int) -> Int {
        min(max(minCooldownSeconds, seconds), maxCooldownSeconds)
    }

    package init(
        isEnabled: Bool = false,
        cooldownSeconds: Int = defaultCooldownSeconds
    ) {
        self.isEnabled = isEnabled
        self.cooldownSeconds = Self.clampedCooldown(cooldownSeconds)
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        let decodedCooldown = try container.decodeIfPresent(Int.self, forKey: .cooldownSeconds)
            ?? Self.defaultCooldownSeconds
        self.isEnabled = decodedEnabled
        self.cooldownSeconds = Self.clampedCooldown(decodedCooldown)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(cooldownSeconds, forKey: .cooldownSeconds)
    }
}

/// Текущее состояние жизненного цикла фоновой ambient-рутины проекта.
package enum AmbientRoutineState: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case idle
    case scheduled
    case running
    case pausedForActiveTurn
    case clean
    case driftDetected
    case failed
}

/// Снимок состояния фоновой ambient-рутины проверки дрейфа контекста для конкретного проекта.
package struct AmbientRoutineStatus: Sendable, Equatable, Hashable, Codable {
    package let projectID: UUID
    package let state: AmbientRoutineState
    package let driftSummary: String?
    package let lastCheckedAt: Date?

    package init(
        projectID: UUID,
        state: AmbientRoutineState = .idle,
        driftSummary: String? = nil,
        lastCheckedAt: Date? = nil
    ) {
        self.projectID = projectID
        self.state = state
        self.driftSummary = driftSummary
        self.lastCheckedAt = lastCheckedAt
    }
}
