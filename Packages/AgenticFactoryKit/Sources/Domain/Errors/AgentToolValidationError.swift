// ABOUTME: Domain/Errors/AgentToolValidationError.swift
// ROLE: Ошибка декодирования и валидации аргументов вызова кодинг-инструментов в ReAct-цикле.
// BOUNDARIES: Запрещены неструктурированные строковые ошибки без сохранения сообщения валидатора.
// CONTEXT: Доменная ошибка валидации схемы и аргументов вызова инструментов агента в когнитивном цикле.

package import Foundation

/// Типизированная ошибка декодирования аргументов или проверки параметров вызова инструмента.
package struct AgentToolValidationError: Error, Sendable, Equatable, CustomStringConvertible, LocalizedError {
    package let message: String

    package init(_ message: String) {
        self.message = message
    }

    package var description: String {
        message
    }

    package var errorDescription: String? {
        message
    }
}
