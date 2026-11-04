//
//  InspectorDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Общие доменные контракты и файловые инварианты вкладок панели инспектора (SOLID / DRY / Zero Magic Strings)
//

import Foundation

/// Общий доменный контракт элемента потока инспектора, привязанного к критерию сортировки/фильтрации (`Criterion`).
/// Позволяет `InspectorTabFeatureViewModel` единообразно фильтровать записи и группы без дублирования кода (100% DRY).
public protocol InspectorCriterionAssociable: Identifiable, Equatable {
    associatedtype Criterion: Equatable
    var criterion: Criterion { get }
}

/// Единые синтаксические токены и нормализация путей/имён файлов для вкладок инспектора (`Changes` / `Artifacts`) (Zero Magic Strings / DRY).
nonisolated public enum InspectorFileSyntaxTokens: Sendable {
    public static let pathSeparatorCharacter: Character = "/"
    public static let extensionDotCharacter = "."
    public static let rootDirectoryFallback = "."

    /// Очищает имя файла от пробелов, слэшей и извлекает финальный компонент имени файла (`lastPathComponent`).
    public static func normalizeFileName(_ rawName: String) -> String {
        let trimmed = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: String(pathSeparatorCharacter)))
        let lastComponent = (trimmed as NSString).lastPathComponent
        return lastComponent.isEmpty ? trimmed : lastComponent
    }

    /// Очищает путь к папке от пробелов и ведущих/замыкающих слэшей (`/`).
    public static func normalizeDirectoryPath(_ rawPath: String) -> String {
        let trimmed = rawPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: String(pathSeparatorCharacter)))
        return trimmed.isEmpty ? rootDirectoryFallback : trimmed
    }
}

/// Общий контракт элемента инспектора, представляющего файл (`AgentChangedFileItem`, `AgentArtifactItem`).
/// Инкапсулирует извлечение расширения с точкой (`.ext`) для подсветки цветом `statusWarning` и текст тултипа (100% DRY).
nonisolated public protocol InspectorFileNamedItem: Sendable {
    var fileName: String { get }
}

nonisolated public extension InspectorFileNamedItem {
    /// Расширение файла вместе с ведущей точкой (например, `.swift`, `.md`, `.png`) для цветовой подсветки в UI, либо `nil`.
    var fileExtensionWithDot: String? {
        let ext = (fileName as NSString).pathExtension
        guard !ext.isEmpty else {
            return nil
        }
        return "\(InspectorFileSyntaxTokens.extensionDotCharacter)\(ext)"
    }

    /// Полное имя файла для нативного тултипа при усечении строки.
    var fullTooltipText: String {
        fileName
    }
}
