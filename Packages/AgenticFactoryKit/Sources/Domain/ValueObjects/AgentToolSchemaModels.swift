// ABOUTME: Domain/ValueObjects/AgentToolSchemaModels.swift
// ROLE: Рекурсивные дескрипторы JSON Schema параметров инструментов, декларации и вызовы (AgentToolDefinition, AgentToolCall).
// BOUNDARIES: Запрещены сетевые клиенты и кодеки SSE-стримов.
// CONTEXT: Описание схем параметров инструментов в формате JSON Schema и структуры входящих вызовов тулов.

import Foundation

/// Описание одного свойства входного JSON-объекта параметров инструмента с поддержкой рекурсивных схем.
package struct AgentToolParameterProperty: Codable, Sendable, Equatable, Hashable {
    package let name: String
    package let type: String
    package let description: String
    package let enumValues: [String]?
    package let items: AgentToolSchemaItems?
    package let properties: [AgentToolParameterProperty]?
    package let requiredParameters: [String]?

    package enum CodingKeys: String, CodingKey {
        case name
        case type
        case description
        case enumValues
        case items
        case properties
        case requiredParameters
    }

    private enum AliasCodingKeys: String, CodingKey {
        case schemaEnum = "enum"
        case schemaRequired = "required"
    }

    package init(
        name: String,
        type: String,
        description: String,
        enumValues: [String]? = nil,
        items: AgentToolSchemaItems? = nil,
        properties: [AgentToolParameterProperty]? = nil,
        requiredParameters: [String]? = nil
    ) {
        self.name = name
        self.type = type
        self.description = description
        self.enumValues = enumValues
        self.items = items
        self.properties = properties
        self.requiredParameters = requiredParameters
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let aliasContainer = try decoder.container(keyedBy: AliasCodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.type = try container.decode(String.self, forKey: .type)
        self.description = try container.decode(String.self, forKey: .description)
        self.enumValues = try container.decodeIfPresent([String].self, forKey: .enumValues)
            ?? aliasContainer.decodeIfPresent([String].self, forKey: .schemaEnum)
        self.items = try container.decodeIfPresent(AgentToolSchemaItems.self, forKey: .items)
        self.properties = try container.decodeIfPresent([AgentToolParameterProperty].self, forKey: .properties)
        self.requiredParameters = try container.decodeIfPresent([String].self, forKey: .requiredParameters)
            ?? aliasContainer.decodeIfPresent([String].self, forKey: .schemaRequired)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(type, forKey: .type)
        try container.encode(description, forKey: .description)
        try container.encodeIfPresent(enumValues, forKey: .enumValues)
        try container.encodeIfPresent(items, forKey: .items)
        try container.encodeIfPresent(properties, forKey: .properties)
        try container.encodeIfPresent(requiredParameters, forKey: .requiredParameters)
    }

    /// Единое рекурсивное представление свойства в формате JSON Schema.
    package var schemaDictionary: [String: Any] {
        AgentToolSchemaItems.buildSchemaDictionary(
            type: type,
            description: description,
            enumValues: enumValues,
            items: items,
            properties: properties,
            requiredParameters: requiredParameters
        )
    }

    /// Рекурсивно трансформирует description на всех уровнях вложенности свойства.
    package func mappingDescriptions(_ transform: (String) -> String) -> AgentToolParameterProperty {
        AgentToolParameterProperty(
            name: name,
            type: type,
            description: transform(description),
            enumValues: enumValues,
            items: items?.mappingDescriptions(transform),
            properties: properties?.map { $0.mappingDescriptions(transform) },
            requiredParameters: requiredParameters
        )
    }
}

/// Дескриптор элементов массива во вложенной JSON Schema параметров инструмента.
package struct AgentToolSchemaItems: Codable, Sendable, Equatable, Hashable {
    private indirect enum NestedItemsBox: Codable, Sendable, Equatable, Hashable {
        case value(AgentToolSchemaItems)
    }

    package let type: String
    package let description: String?
    package let enumValues: [String]?
    package let properties: [AgentToolParameterProperty]?
    package let requiredParameters: [String]?
    private let nestedItemsBox: NestedItemsBox?

    package var items: AgentToolSchemaItems? {
        guard case let .value(unwrapped) = nestedItemsBox else { return nil }
        return unwrapped
    }

    package enum CodingKeys: String, CodingKey {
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

    package init(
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

    package init(from decoder: any Decoder) throws {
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

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(enumValues, forKey: .enumValues)
        try container.encodeIfPresent(properties, forKey: .properties)
        try container.encodeIfPresent(requiredParameters, forKey: .requiredParameters)
        try container.encodeIfPresent(items, forKey: .items)
    }

    /// Преобразует дескриптор items в валидный JSON Schema словарь.
    package var schemaDictionary: [String: Any] {
        let trimmedDesc = description?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Self.buildSchemaDictionary(
            type: type,
            description: (trimmedDesc?.isEmpty == false) ? trimmedDesc : nil,
            enumValues: enumValues,
            items: items,
            properties: properties,
            requiredParameters: requiredParameters
        )
    }

    /// Единый рекурсивный построитель словаря JSON Schema без пустых properties: {}.
    package static func buildSchemaDictionary(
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

    /// Рекурсивно трансформирует текстовые описания во всех уровнях вложенности.
    package func mappingDescriptions(_ transform: (String) -> String) -> AgentToolSchemaItems {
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

/// Универсальная декларация инструмента для сериализации в tools (OpenAI / Anthropic).
package struct AgentToolDefinition: Codable, Sendable, Equatable, Hashable, Identifiable {
    package var id: String {
        name
    }

    package let name: String
    package let description: String
    package let properties: [AgentToolParameterProperty]
    package let requiredParameters: [String]
    package let annotations: MCPToolAnnotationHints?

    private enum CodingKeys: String, CodingKey {
        case name
        case description
        case properties
        case requiredParameters
        case annotations
    }

    package init(
        name: String,
        description: String,
        properties: [AgentToolParameterProperty],
        requiredParameters: [String] = [],
        annotations: MCPToolAnnotationHints? = nil
    ) {
        self.name = name
        self.description = description
        self.properties = properties
        self.requiredParameters = requiredParameters
        self.annotations = annotations
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.description = try container.decode(String.self, forKey: .description)
        self.properties = try container.decode([AgentToolParameterProperty].self, forKey: .properties)
        self.requiredParameters = try container.decodeIfPresent([String].self, forKey: .requiredParameters) ?? []
        self.annotations = try container.decodeIfPresent(MCPToolAnnotationHints.self, forKey: .annotations)
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(description, forKey: .description)
        try container.encode(properties, forKey: .properties)
        try container.encode(requiredParameters, forKey: .requiredParameters)
        try container.encodeIfPresent(annotations, forKey: .annotations)
    }

    /// Единое представление JSON Schema входных параметров.
    package var inputSchemaDictionary: [String: Any] {
        var propsDict: [String: Any] = [:]
        for prop in properties {
            propsDict[prop.name] = prop.schemaDictionary
        }
        return [
            AgentToolTokens.schemaTypeKey: AgentToolTokens.objectSchemaType,
            AgentToolTokens.schemaPropertiesKey: propsDict,
            AgentToolTokens.schemaRequiredKey: requiredParameters
        ]
    }
}

/// Запрос модели на вызов инструмента с JSON-строкой аргументов и опциональной подписью мысли.
package struct AgentToolCall: Codable, Sendable, Equatable, Hashable, Identifiable {
    package let id: String
    package let toolName: String
    package let argumentsJSON: String
    package let thoughtSignature: String?

    package init(
        id: String,
        toolName: String,
        argumentsJSON: String,
        thoughtSignature: String? = nil
    ) {
        self.id = id
        self.toolName = toolName
        self.argumentsJSON = argumentsJSON
        self.thoughtSignature = thoughtSignature
    }
}

/// Детерминированный результат выполнения инструмента для возврата в LLM.
package struct AgentToolResult: Codable, Sendable, Equatable, Hashable {
    package let toolCallID: String
    package let toolName: String
    package let content: String
    package let isError: Bool
    package let modifiedRelativePaths: [String]

    package init(
        toolCallID: String,
        toolName: String,
        content: String,
        isError: Bool = false,
        modifiedRelativePaths: [String] = []
    ) {
        self.toolCallID = toolCallID
        self.toolName = toolName
        self.content = content
        self.isError = isError
        self.modifiedRelativePaths = modifiedRelativePaths
    }
}

/// Событие потокового ответа LLM: текстовый дельта-фрагмент, вызов инструмента либо сводка токенов.
package enum LLMStreamEvent: Sendable, Equatable, Hashable {
    case textDelta(String)
    case toolCall(AgentToolCall)
    case usage(LLMTokenUsage)
}
