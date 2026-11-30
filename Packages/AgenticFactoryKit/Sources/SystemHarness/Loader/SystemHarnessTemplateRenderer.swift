// ABOUTME: SystemHarness/Loader/SystemHarnessTemplateRenderer.swift
// ROLE: Сервис подстановки плейсхолдеров шаблонов и рендеринга схем инструментов системного харнеса.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: Форматирует промпты и описания инструментов по токенам SystemHarnessTokens для SystemHarnessPromptCompiler.

package import Domain
import Foundation

/// Чистый статический сервис подстановки переменных шаблонов системного харнеса.
package enum SystemHarnessTemplateRenderer: Sendable {
    /// Выполняет замену динамических плейсхолдеров в шаблоне строки.
    package static func render(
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

    /// Рендерит плейсхолдеры внутри описания инструмента и описаний всех его свойств.
    package static func renderToolDefinition(
        _ definition: AgentToolDefinition,
        additionalVariables: [String: String] = [:]
    ) -> AgentToolDefinition {
        let renderedDescription = render(definition.description, additionalVariables: additionalVariables)
        let renderedProperties = definition.properties.map { property in
            property.mappingDescriptions { render($0, additionalVariables: additionalVariables) }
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
