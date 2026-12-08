// ABOUTME: Domain/ValueObjects/AgentCognitiveToolModels.swift
// ROLE: Типизированные аргументы и отчёты когнитивных переходов графа (Think ⇄ Decide → Execute).
// BOUNDARIES: Запрещены сервисные раннеры субграфа и исполнители Decisions API.
// CONTEXT: Модели когнитивных переходов графа рассуждений агента между размышлением, решением и исполнением.

import Foundation

/// Канонический тип когнитивного инструмента перехода между узлами графа.
package enum AgentCognitiveToolKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case consultDecision = "consult_decision"
    case delegateExecution = "delegate_execution"

    package var id: String {
        rawValue
    }

    /// Целевой когнитивный модуль, в который передаётся управление.
    package var targetModule: AgentModelModuleKind {
        switch self {
        case .consultDecision:
            .decision
        case .delegateExecution:
            .execution
        }
    }
}

/// Типизированные аргументы вызова consult_decision (Think -> Decide).
package struct ConsultDecisionToolArguments: Codable, Sendable, Equatable, Hashable {
    package let contextSummary: String
    package let questions: [String: LLMDecisionQuestionPayload]
    package let questionOrder: [String]
    package let escalationQuestion: String?

    package init(
        contextSummary: String = "",
        questions: [String: LLMDecisionQuestionPayload],
        questionOrder: [String]? = nil,
        escalationQuestion: String? = nil
    ) {
        self.contextSummary = contextSummary
        self.questions = questions
        if let questionOrder {
            var ordered: [String] = []
            for key in questionOrder where questions[key] != nil && !ordered.contains(key) {
                ordered.append(key)
            }
            for key in questions.keys.sorted() where !ordered.contains(key) {
                ordered.append(key)
            }
            self.questionOrder = ordered
        } else {
            self.questionOrder = questions.keys.sorted()
        }
        let trimmedEsc = escalationQuestion?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.escalationQuestion = (trimmedEsc?.isEmpty == false) ? trimmedEsc : nil
    }

    private struct ArrayQuestionItem: Codable {
        let id: String
        let payload: LLMDecisionQuestionPayload

        private enum IDCodingKeys: String, CodingKey {
            case id
        }

        init(id: String, payload: LLMDecisionQuestionPayload) {
            self.id = id
            self.payload = payload
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: IDCodingKeys.self)
            self.id = try container.decode(String.self, forKey: .id)
            self.payload = try LLMDecisionQuestionPayload(from: decoder)
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: IDCodingKeys.self)
            try container.encode(id, forKey: .id)
            try payload.encode(to: encoder)
        }
    }

    private enum FlexibleCodingKeys: String, CodingKey {
        case contextSummarySnake = "context_summary"
        case contextSummaryCamel = "contextSummary"
        case questions
        case escalationQuestionSnake = "escalation_question"
        case escalationQuestionCamel = "escalationQuestion"
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: FlexibleCodingKeys.self)
        let decodedContext = try container.decodeIfPresent(String.self, forKey: .contextSummarySnake)
            ?? container.decodeIfPresent(String.self, forKey: .contextSummaryCamel)
            ?? ""
        let decodedEscalation = try container.decodeIfPresent(String.self, forKey: .escalationQuestionSnake)
            ?? container.decodeIfPresent(String.self, forKey: .escalationQuestionCamel)

        if container.contains(.questions) {
            if (try? container.nestedUnkeyedContainer(forKey: .questions)) != nil {
                let arrayItems = try container.decode([ArrayQuestionItem].self, forKey: .questions)
                var parsedMap: [String: LLMDecisionQuestionPayload] = [:]
                var orderedIDs: [String] = []
                for item in arrayItems {
                    let cleanID = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanID.isEmpty else { continue }
                    parsedMap[cleanID] = item.payload
                    if !orderedIDs.contains(cleanID) {
                        orderedIDs.append(cleanID)
                    }
                }
                self.init(
                    contextSummary: decodedContext,
                    questions: parsedMap,
                    questionOrder: orderedIDs,
                    escalationQuestion: decodedEscalation
                )
                return
            }

            let mapItems = try container.decode([String: LLMDecisionQuestionPayload].self, forKey: .questions)
            self.init(
                contextSummary: decodedContext,
                questions: mapItems,
                questionOrder: mapItems.keys.sorted(),
                escalationQuestion: decodedEscalation
            )
            return
        }

        self.init(
            contextSummary: decodedContext,
            questions: [:],
            questionOrder: [],
            escalationQuestion: decodedEscalation
        )
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: FlexibleCodingKeys.self)
        try container.encode(contextSummary, forKey: .contextSummarySnake)
        let orderedItems: [ArrayQuestionItem] = questionOrder.compactMap { key in
            questions[key].map { ArrayQuestionItem(id: key, payload: $0) }
        }
        try container.encode(orderedItems, forKey: .questions)
        try container.encodeIfPresent(escalationQuestion, forKey: .escalationQuestionSnake)
    }
}

/// Тип резолюции когнитивного узла решений Decide.
package enum DecisionResolutionKind: String, Codable, Sendable, Equatable, Hashable {
    case resolved
    case escalateToUser
}

/// Структурированный вердикт узла Decide по итогам обработки consult_decision.
package struct ConsultDecisionVerdict: Codable, Sendable, Equatable, Hashable {
    package let resolution: DecisionResolutionKind
    package let answer: String

    package init(resolution: DecisionResolutionKind, answer: String) {
        self.resolution = resolution
        self.answer = answer
    }
}

/// Типизированные аргументы вызова delegate_execution (Think -> Execute).
package struct DelegateExecutionToolArguments: Codable, Sendable, Equatable, Hashable {
    package let taskSpecification: String
    package let targetFiles: String
    package let verificationCommand: String?

    package init(
        taskSpecification: String,
        targetFiles: String = "",
        verificationCommand: String? = nil
    ) {
        self.taskSpecification = taskSpecification
        self.targetFiles = targetFiles
        self.verificationCommand = verificationCommand
    }
}

/// Статус завершения работы кодинг-субграфа Execute.
package enum ExecutionCompletionStatus: String, Codable, Sendable, Equatable, Hashable {
    case completed
    case architecturalBlocker
}

/// Структурированный отчёт узла Execute для возврата в Think.
package struct DelegateExecutionReport: Codable, Sendable, Equatable, Hashable {
    package let status: ExecutionCompletionStatus
    package let summary: String
    package let modifiedFiles: [String]

    package init(
        status: ExecutionCompletionStatus,
        summary: String,
        modifiedFiles: [String] = []
    ) {
        self.status = status
        self.summary = summary
        self.modifiedFiles = modifiedFiles
    }
}
