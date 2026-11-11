//
//  SystemHarnessTemplateRenderer.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/DatasetLoader
//  Чистый сервис рендеринга типобезопасных плейсхолдеров шаблонов и схем инструментов системного харнеса (SDD AC-1, AC-3 / DRY / Zero Magic)
//

import Foundation

/// Чистый статический сервис подстановки переменных шаблонов системного харнеса (`AC-3`).
nonisolated public enum SystemHarnessTemplateRenderer: Sendable {
    /// Выполняет замену динамических плейсхолдеров в шаблоне строки.
    /// Объединяет `SystemHarnessTokens.defaultSystemTemplateVariables` с переданными `additionalVariables`.
    public static func render(
        _ template: String,
        additionalVariables: [String: String] = [:]
    ) -> String {
        guard !template.isEmpty else { return template }
        var mergedVariables = SystemHarnessTokens.defaultSystemTemplateVariables
        for (placeholder, value) in additionalVariables {
            mergedVariables[placeholder] = value
        }

        var result = template
        let sortedPlaceholders = mergedVariables.keys.sorted { $0.count > $1.count }
        for placeholder in sortedPlaceholders {
            guard let replacement = mergedVariables[placeholder] else { continue }
            result = result.replacingOccurrences(of: placeholder, with: replacement)
        }
        return result
    }

    /// Рендерит плейсхолдеры внутри описания инструмента и описаний всех его свойств (`properties`).
    public static func renderToolDefinition(
        _ definition: AgentToolDefinition,
        additionalVariables: [String: String] = [:]
    ) -> AgentToolDefinition {
        let renderedDescription = render(definition.description, additionalVariables: additionalVariables)
        let renderedProperties = definition.properties.map { property in
            AgentToolParameterProperty(
                name: property.name,
                type: property.type,
                description: render(property.description, additionalVariables: additionalVariables)
            )
        }
        return AgentToolDefinition(
            name: definition.name,
            description: renderedDescription,
            properties: renderedProperties,
            requiredParameters: definition.requiredParameters,
            annotations: definition.annotations
        )
    }
}
