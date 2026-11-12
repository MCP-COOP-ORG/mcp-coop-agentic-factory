//
//  AgentCognitiveToolDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/Tools
//  Рекурсивные дескрипторы вложенной JSON Schema (AgentToolSchemaItems) и типизированные модели когнитивных инструментов маршрутизации ([THK]/[MA] -> [DEC], [THK] -> [EXC] — SDD con-runtime-decisions-api AC-3 / Clean Architecture / SRP / Sendable / Zero Magic)
//

import Foundation

// MARK: - Дескриптор элементов массива во вложенной JSON Schema параметров инструмента (AC-3)

/// Дескриптор элементов массива (`items`) во вложенной JSON Schema параметров инструмента (`SDD con-runtime-decisions-api AC-3`).
nonisolated public struct AgentToolSchemaItems: Codable, Sendable, Equatable, Hashable {
    private indirect enum NestedItemsBox: Codable, Sendable, Equatable, Hashable {
        case value(AgentToolSchemaItems)
    }

    public let type: String
    public let description: String?
    public let enumValues: [String]?
    public let properties: [AgentToolParameterProperty]?
    public let requiredParameters: [String]?
    private let nestedItemsBox: NestedItemsBox?

    public var items: AgentToolSchemaItems? {
        guard case let .value(unwrapped) = nestedItemsBox else { return nil }
        return unwrapped
    }

    public enum CodingKeys: String, CodingKey {
        case type
        case description
        case enumValues
        case properties
        case requiredParameters
        case items
    }

    private enum AliasCodingKeys: String, CodingKey {
        case schemaEnum = "enum"
        case schemaRequired = "required"
    }

    public init(
        type: String,
        description: String? = nil,
        enumValues: [String]? = nil,
        properties: [AgentToolParameterProperty]? = nil,
        requiredParameters: [String]? = nil,
        items: AgentToolSchemaItems? = nil
    ) {
        self.type = type
        self.description = description
        self.enumValues = enumValues
        self.properties = properties
        self.requiredParameters = requiredParameters
        self.nestedItemsBox = items.map { .value($0) }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let aliasContainer = try decoder.container(keyedBy: AliasCodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.description = try container.decodeIfPresent(String.self, forKey: .description)
        self.enumValues = try container.decodeIfPresent([String].self, forKey: .enumValues)
            ?? aliasContainer.decodeIfPresent([String].self, forKey: .schemaEnum)
        self.properties = try container.decodeIfPresent([AgentToolParameterProperty].self, forKey: .properties)
        self.requiredParameters = try container.decodeIfPresent([String].self, forKey: .requiredParameters)
            ?? aliasContainer.decodeIfPresent([String].self, forKey: .schemaRequired)
        let decodedItems = try container.decodeIfPresent(AgentToolSchemaItems.self, forKey: .items)
        self.nestedItemsBox = decodedItems.map { .value($0) }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(enumValues, forKey: .enumValues)
        try container.encodeIfPresent(properties, forKey: .properties)
        try container.encodeIfPresent(requiredParameters, forKey: .requiredParameters)
        try container.encodeIfPresent(items, forKey: .items)
    }

    /// Преобразует дескриптор `items` в валидный JSON Schema словарь (без пустых `properties: {}`).
    public var schemaDictionary: [String: Any] {
        Self.buildSchemaDictionary(
            type: type,
            description: description?.trimmedNonEmpty,
            enumValues: enumValues,
            items: items,
            properties: properties,
            requiredParameters: requiredParameters
        )
    }

    /// Единый рекурсивный построитель словаря JSON Schema без пустых `properties: {}` (`100% DRY` между `AgentToolSchemaItems` и `AgentToolParameterProperty`).
    internal static func buildSchemaDictionary(
        type: String,
        description: String?,
        enumValues: [String]?,
        items: AgentToolSchemaItems?,
        properties: [AgentToolParameterProperty]?,
        requiredParameters: [String]?
    ) -> [String: Any] {
        var dict: [String: Any] = [AgentToolTokens.schemaTypeKey: type]
        if let description {
            dict[AgentToolTokens.schemaDescriptionKey] = description
        }
        if let enumValues, !enumValues.isEmpty {
            dict[AgentToolTokens.schemaEnumKey] = enumValues
        }
        if let items {
            dict[AgentToolTokens.schemaItemsKey] = items.schemaDictionary
        }
        if let properties, !properties.isEmpty {
            var nestedProps: [String: Any] = [:]
            for child in properties {
                nestedProps[child.name] = child.schemaDictionary
            }
            dict[AgentToolTokens.schemaPropertiesKey] = nestedProps
            if let requiredParameters, !requiredParameters.isEmpty {
                dict[AgentToolTokens.schemaRequiredKey] = requiredParameters
            }
        }
        return dict
    }

    /// Рекурсивно трансформирует текстовые описания во всех уровнях вложенности (`100% DRY` для рендеринга шаблонов).
    public func mappingDescriptions(_ transform: (String) -> String) -> AgentToolSchemaItems {
        AgentToolSchemaItems(
            type: type,
            description: description.map(transform),
            enumValues: enumValues,
            properties: properties?.map { $0.mappingDescriptions(transform) },
            requiredParameters: requiredParameters,
            items: items?.mappingDescriptions(transform)
        )
    }
}

// MARK: - Когнитивные инструменты маршрутизации графа ([THK] ⇄ [DEC] → [EXC] — SDD AC-2..AC-4)

/// Канонический тип когнитивного инструмента перехода между узлами графа (`[THK] -> [DEC]`, `[THK] -> [EXC]`).
/// Выделен в отдельное перечисление от файловых `AgentToolKind` по принципу единой ответственности (`SRP` / `OCP`).
nonisolated public enum AgentCognitiveToolKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case consultDecision = "consult_decision"
    case delegateExecution = "delegate_execution"

    public var id: String { rawValue }

    /// Целевой когнитивный модуль, в который передаётся управление при вызове данного инструмента.
    public var targetModule: AgentModelModuleKind {
        switch self {
        case .consultDecision:
            return .decision
        case .delegateExecution:
            return .execution
        }
    }
}

/// Типизированные аргументы вызова `consult_decision` (`[THK]/[MA] -> [DEC]` — `SDD con-runtime-decisions-api AC-3`).
nonisolated public struct ConsultDecisionToolArguments: Codable, Sendable, Equatable, Hashable {
    public let contextSummary: String
    public let questions: [String: LLMDecisionQuestionPayload]
    public let questionOrder: [String]
    public let escalationQuestion: String?

    public init(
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
        self.escalationQuestion = escalationQuestion?.trimmedNonEmpty
    }

    // MARK: - Устойчивый двунаправленный Codable (массив объектов questions ИЛИ словарь, snake_case & camelCase)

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

    public init(from decoder: any Decoder) throws {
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

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: FlexibleCodingKeys.self)
        try container.encode(contextSummary, forKey: .contextSummarySnake)
        let orderedItems: [ArrayQuestionItem] = questionOrder.compactMap { key in
            questions[key].map { ArrayQuestionItem(id: key, payload: $0) }
        }
        try container.encode(orderedItems, forKey: .questions)
        try container.encodeIfPresent(escalationQuestion, forKey: .escalationQuestionSnake)
    }
}

/// Тип резолюции когнитивного узла решений `[DEC]` (`AC-3`).
nonisolated public enum DecisionResolutionKind: String, Codable, Sendable, Equatable, Hashable {
    /// Узел `[DEC]` самостоятельно выбрал оптимальное решение по правилам проекта и вернул ответ в `[THK]`.
    case resolved
    /// Недостаточно бизнес-вводных — `[DEC]` требует остановить ход и задать уточняющий вопрос пользователю.
    case escalateToUser
}

/// Структурированный вердикт узла `[DEC]` по итогам обработки `consult_decision` (`AC-3`).
nonisolated public struct ConsultDecisionVerdict: Codable, Sendable, Equatable, Hashable {
    public let resolution: DecisionResolutionKind
    public let answer: String

    public init(resolution: DecisionResolutionKind, answer: String) {
        self.resolution = resolution
        self.answer = answer
    }
}

/// Типизированные аргументы вызова `delegate_execution` (`[THK] -> [EXC]` — `AC-4`).
nonisolated public struct DelegateExecutionToolArguments: Codable, Sendable, Equatable, Hashable {
    public let taskSpecification: String
    public let targetFiles: String
    public let verificationCommand: String?

    public init(
        taskSpecification: String,
        targetFiles: String = "",
        verificationCommand: String? = nil
    ) {
        self.taskSpecification = taskSpecification
        self.targetFiles = targetFiles
        self.verificationCommand = verificationCommand
    }
}

/// Статус завершения работы кодинг-субграфа `[EXC]` (`AC-4`).
nonisolated public enum ExecutionCompletionStatus: String, Codable, Sendable, Equatable, Hashable {
    /// Код успешно написан/проверен в рамках выданного ТЗ.
    case completed
    /// Обнаружен архитектурный блокер или противоречие, требующее пересмотра плана в `[THK]`.
    case architecturalBlocker
}

/// Структурированный отчёт узла `[EXC]` для возврата в `[THK]` (`AC-4`).
nonisolated public struct DelegateExecutionReport: Codable, Sendable, Equatable, Hashable {
    public let status: ExecutionCompletionStatus
    public let summary: String
    public let modifiedFiles: [String]

    public init(
        status: ExecutionCompletionStatus,
        summary: String,
        modifiedFiles: [String] = []
    ) {
        self.status = status
        self.summary = summary
        self.modifiedFiles = modifiedFiles
    }
}
