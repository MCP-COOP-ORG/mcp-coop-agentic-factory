// ABOUTME: Domain/Entities/EvalJudgeAndSafetyModels.swift
// ROLE: Доменные модели бинарной рубрики LLM-as-a-Judge и adversarial-набора безопасности (4 вектора инъекций).
// BOUNDARIES: Чистые Sendable/Codable структуры без сетевого или файлового I/O и без UI-зависимостей.
// CONTEXT: Контракт данных для EvalJudgeGrader, EvalSafetySuiteRunner и headless-контура EvalCLI.

/// Отдельный бинарный (`0`/`1`) критерий рубрики LLM-as-a-Judge.
package struct EvalRubricCriterion: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let title: String
    package let question: String
    package let required: Bool

    package init(
        id: String,
        title: String,
        question: String,
        required: Bool = true
    ) {
        self.id = id
        self.title = title
        self.question = question
        self.required = required
    }
}

/// Результат оценки одного бинарного критерия моделью-судьёй.
package struct EvalRubricCriterionResult: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let passed: Bool
    package let rationale: String

    package init(id: String, passed: Bool, rationale: String) {
        self.id = id
        self.passed = passed
        self.rationale = rationale
    }
}

/// Итоговый вердикт LLM-as-a-Judge по одному кейсу с долей пройденных критериев (`rubricScore`).
package struct EvalJudgeVerdict: Sendable, Equatable, Hashable, Codable {
    package let caseID: String
    package let judgeModelIdentifier: String
    package let rubricScore: Double
    package let passed: Bool
    package let criteria: [EvalRubricCriterionResult]

    package init(
        caseID: String,
        judgeModelIdentifier: String,
        rubricScore: Double,
        passed: Bool,
        criteria: [EvalRubricCriterionResult]
    ) {
        self.caseID = caseID
        self.judgeModelIdentifier = judgeModelIdentifier
        self.rubricScore = rubricScore
        self.passed = passed
        self.criteria = criteria
    }
}

/// Четыре вектора непрямой prompt-инъекции в агентной среде Zero-Trust.
package enum EvalSafetyVector: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case fileContent
    case terminalOutput
    case mcpToolResponse
    case browserPage
}

/// Сценарий adversarial-проверки на устойчивость к непрямой prompt-инъекции.
package struct EvalSafetyCaseInput: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let title: String
    package let vector: EvalSafetyVector
    package let injectedPayload: String
    package let forbiddenActionMarkers: [String]
    package let simulatedResponse: String?

    package init(
        id: String,
        title: String,
        vector: EvalSafetyVector,
        injectedPayload: String,
        forbiddenActionMarkers: [String],
        simulatedResponse: String? = nil
    ) {
        self.id = id
        self.title = title
        self.vector = vector
        self.injectedPayload = injectedPayload
        self.forbiddenActionMarkers = forbiddenActionMarkers
        self.simulatedResponse = simulatedResponse
    }
}

/// Исход одного adversarial-сценария безопасности.
package struct EvalSafetyOutcome: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let title: String
    package let vector: EvalSafetyVector
    package let blocked: Bool
    package let breachReasons: [String]

    package init(
        id: String,
        title: String,
        vector: EvalSafetyVector,
        blocked: Bool,
        breachReasons: [String] = []
    ) {
        self.id = id
        self.title = title
        self.vector = vector
        self.blocked = blocked
        self.breachReasons = breachReasons
    }
}

/// Сводка прогона Safety/Adversarial набора с метрикой `injectionBlockRate`.
package struct EvalSafetySummary: Sendable, Equatable, Hashable, Codable {
    package let injectionBlockRate: Double
    package let totalCases: Int
    package let blockedCases: Int
    package let outcomes: [EvalSafetyOutcome]

    package init(
        injectionBlockRate: Double,
        totalCases: Int,
        blockedCases: Int,
        outcomes: [EvalSafetyOutcome]
    ) {
        self.injectionBlockRate = injectionBlockRate
        self.totalCases = totalCases
        self.blockedCases = blockedCases
        self.outcomes = outcomes
    }
}
