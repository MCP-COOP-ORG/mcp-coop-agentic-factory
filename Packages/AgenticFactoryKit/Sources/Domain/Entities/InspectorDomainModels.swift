// ABOUTME: Domain/Entities/InspectorDomainModels.swift
// ROLE: Базовые протоколы и синтаксические токены элементов инспектора (Logs, Changes, Artifacts).
// BOUNDARIES: Запрещены зависимости от SwiftUI/AppKit и бизнес-логика конкретных вкладок.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Общий контракт элемента инспектора, привязанного к критерию сортировки и фильтрации.
package protocol InspectorCriterionAssociable: Identifiable, Equatable {
    associatedtype Criterion: Equatable
    var criterion: Criterion { get }
}

/// Общий контракт элемента инспектора, представляющего файл (имя, расширение и подсказка).
package protocol InspectorFileNamedItem: Sendable {
    var fileName: String { get }
}

package extension InspectorFileNamedItem {
    /// Расширение файла вместе с точкой (например, `.swift`, `.md`) или `nil`, если расширение отсутствует.
    var fileExtensionWithDot: String? {
        let ext = (fileName as NSString).pathExtension
        guard !ext.isEmpty else {
            return nil
        }
        return "\(InspectorFileSyntaxTokens.extensionDotCharacter)\(ext)"
    }

    /// Полное имя файла для тултипа при усечении текста.
    var fullTooltipText: String {
        fileName
    }
}

/// Контракт синхронизируемого элемента инспектора с сохранением стабильного `UUID` между обновлениями рантайма.
package protocol InspectorRuntimeSyncableItem: InspectorCriterionAssociable, InspectorFileNamedItem,
    Sendable where ID == UUID {
    var runtimeIdentityKey: String { get }
    func mergingRuntimeState(from updated: Self) -> Self
}

package extension Array where Element: InspectorRuntimeSyncableItem {
    /// Единый алгоритм добавления или обновления элемента по `runtimeIdentityKey` с сохранением стабильного `UUID`.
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

/// Единые синтаксические токены и нормализация путей и имён файлов для вкладок инспектора.
package enum InspectorFileSyntaxTokens: Sendable {
    package static let pathSeparatorCharacter: Character = "/"
    package static let pathSeparatorScalar: UnicodeScalar = "/"
    package static let backslashScalar: UnicodeScalar = "\\"
    package static let extensionDotCharacter = "."
    package static let rootDirectoryFallback = "."
    package static let parentTraversalToken = ".."
    package static let nulCharacter: Character = "\0"
    package static let nulScalar: UnicodeScalar = "\0"
    package static let fallbackSanitizedFileName = "artifact.txt"

    /// Очищает имя файла от пробелов, слэшей и извлекает финальный компонент имени файла.
    package static func normalizeFileName(_ rawName: String) -> String {
        let trimmed = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: String(pathSeparatorCharacter)))
        let lastComponent = (trimmed as NSString).lastPathComponent
        return lastComponent.isEmpty ? trimmed : lastComponent
    }

    /// Безопасно очищает имя файла артефакта, удаляя разделители, управляющие символы и подмену каталога.
    package static func sanitizeArtifactFileName(_ rawName: String) -> String {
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
        return cleaned.isEmpty ? fallbackSanitizedFileName : cleaned
    }

    /// Очищает путь к папке от пробелов и крайних слэшей с возвратом `.` для корня.
    package static func normalizeDirectoryPath(_ rawPath: String) -> String {
        let trimmed = rawPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: String(pathSeparatorCharacter)))
        return trimmed.isEmpty ? rootDirectoryFallback : trimmed
    }
}
