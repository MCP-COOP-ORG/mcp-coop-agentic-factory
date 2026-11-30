// ABOUTME: Domain/Errors/SystemHarnessDatasetLoaderError.swift
// ROLE: Ошибки обнаружения, чтения и парсинга встроенного датасета системного харнеса.
// BOUNDARIES: Запрещены обращения к Bundle.main и строковым ресурсам AppStrings.
// CONTEXT: Сигнализирует о сбоях загрузки манифестов и встроенных инструкций системного харнеса.

package import Foundation

/// Ошибки чтения и декодирования встроенного датасета системного харнеса.
package enum SystemHarnessDatasetLoaderError: Error, Sendable, Equatable, LocalizedError {
    case missingResource(String)
    case invalidJSON(String)

    package var errorDescription: String? {
        switch self {
        case let .missingResource(name):
            "Required SystemHarness bundled resource '\(name)' is missing."
        case let .invalidJSON(details):
            "Failed to decode SystemHarness JSON manifest: \(details)"
        }
    }
}
