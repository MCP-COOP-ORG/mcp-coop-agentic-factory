// ABOUTME: Domain/ValueObjects/MCPToolAnnotationHints.swift
// ROLE: Значимые модели аннотаций деструктивности (read-only, mutating, dangerous) MCP-инструментов.
// BOUNDARIES: Запрещены зависимости от JSON-RPC и исполнение команд.
// CONTEXT: Аннотации и подсказки безопасного вызова MCP-инструментов с классификацией деструктивности.

import Foundation

/// Семантические подсказки поведения MCP-инструмента по стандарту ToolAnnotations для когнитивной маршрутизации.
package struct MCPToolAnnotationHints: Codable, Sendable, Equatable, Hashable {
    package let readOnlyHint: Bool
    package let destructiveHint: Bool
    package let idempotentHint: Bool
    package let openWorldHint: Bool

    package static let defaultUntrusted = MCPToolAnnotationHints(
        readOnlyHint: false,
        destructiveHint: false,
        idempotentHint: false,
        openWorldHint: true
    )

    package static let readOnlySafe = MCPToolAnnotationHints(
        readOnlyHint: true,
        destructiveHint: false,
        idempotentHint: true,
        openWorldHint: false
    )

    package init(
        readOnlyHint: Bool = false,
        destructiveHint: Bool = false,
        idempotentHint: Bool = false,
        openWorldHint: Bool = true
    ) {
        self.readOnlyHint = readOnlyHint
        self.destructiveHint = destructiveHint
        self.idempotentHint = idempotentHint
        self.openWorldHint = openWorldHint
    }
}
