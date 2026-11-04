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

/// Единый доменный контракт элементов инспектора (`AgentChangedFileItem`, `AgentArtifactItem`),
/// поддерживающих синхронизацию с рантаймом с сохранением существующего `UUID` для предотвращения лишних перерисовок `EquatableView` (`100% DRY`).
nonisolated public protocol InspectorRuntimeSyncableItem: InspectorCriterionAssociable, InspectorFileNamedItem, Sendable where ID == UUID {
    /// Уникальный доменный ключ элемента (например, `relativePath` для изменений или `kind/fileName` для артефактов).
    var runtimeIdentityKey: String { get }
    /// Объединяет обновлённое состояние рантайма с текущим элементом, сохраняя его стабильный `id`.
    func mergingRuntimeState(from updated: Self) -> Self
}

nonisolated public extension Array where Element: InspectorRuntimeSyncableItem {
    /// Единый алгоритм добавления или обновления элемента по `runtimeIdentityKey` с сохранением стабильного `UUID` (`100% DRY`).
    @discardableResult
    mutating func upsertRuntimeItem(_ candidate: Element) -> Element {
        if let existingIndex = firstIndex(where: { $0.runtimeIdentityKey == candidate.runtimeIdentityKey }) {
            let updated = self[existingIndex].mergingRuntimeState(from: candidate)
            self[existingIndex] = updated
            return updated
        }
        append(candidate)
        return candidate
    }
}

/// Единые синтаксические токены и нормализация путей/имён файлов для вкладок инспектора (`Changes` / `Artifacts`) (Zero Magic Strings / DRY).
nonisolated public enum InspectorFileSyntaxTokens: Sendable {
    public static let pathSeparatorCharacter: Character = "/"
    public static let pathSeparatorScalar: UnicodeScalar = "/"
    public static let backslashScalar: UnicodeScalar = "\\"
    public static let extensionDotCharacter = "."
    public static let rootDirectoryFallback = "."
    public static let parentTraversalToken = ".."
    public static let nulCharacter: Character = "\0"
    public static let nulScalar: UnicodeScalar = "\0"
    public static let fallbackSanitizedFileName = "artifact.txt"

    /// Очищает имя файла от пробелов, слэшей и извлекает финальный компонент имени файла (`lastPathComponent`).
    public static func normalizeFileName(_ rawName: String) -> String {
        let trimmed = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: String(pathSeparatorCharacter)))
        let lastComponent = (trimmed as NSString).lastPathComponent
        return lastComponent.isEmpty ? trimmed : lastComponent
    }

    /// Безопасно санитизирует имя файла артефакта/вложения (`AC-4`):
    /// удаляет путевые разделители, управляющие символы, `NUL`-байты, `..` и ведущие точки (чтобы исключить создание скрытых дот-файлов вроде `.env`).
    public static func sanitizeArtifactFileName(_ rawName: String) -> String {
        let baseName = normalizeFileName(rawName)
        let filteredScalars = baseName.unicodeScalars.filter { scalar in
            !CharacterSet.controlCharacters.contains(scalar) &&
            !CharacterSet.illegalCharacters.contains(scalar) &&
            scalar != pathSeparatorScalar &&
            scalar != backslashScalar &&
            scalar != nulScalar
        }
        let cleaned = String(String.UnicodeScalarView(filteredScalars))
            .replacingOccurrences(of: parentTraversalToken, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: extensionDotCharacter))
        return cleaned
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
