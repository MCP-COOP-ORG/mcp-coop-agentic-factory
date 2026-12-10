// ABOUTME: Domain/Entities/AgentChangeItem.swift
// ROLE: Доменные модели изменений файлов (AgentChangedFileItem, AgentChangeKind) и локальных коммитов (AgentUnpushedCommitItem).
// BOUNDARIES: Запрещены построение иерархии дерева папок и UI-компоненты.
// CONTEXT: Представляет атомарные изменения файлов и неотправленные коммиты рабочей области для панели Source Control.

package import Foundation

/// Тип операции над файлом рабочей области, зафиксированной в сессии агента.
package enum AgentChangeKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    case added
    case modified
    case deleted

    package var id: String {
        rawValue
    }
}

/// Неизменяемая запись одного изменённого файла рабочей области с подсчётом строк диффа.
package struct AgentChangedFileItem: InspectorRuntimeSyncableItem, Sendable, Equatable,
    Hashable, Codable {
    package let id: UUID
    package let directoryPath: String
    package let fileName: String
    package let kind: AgentChangeKind
    package let addedLines: Int
    package let deletedLines: Int
    package let timestamp: Date
    package let actorTag: AgentActorTag
    package let workspaceRootPath: String?

    package var criterion: AgentChangeKind {
        kind
    }

    package var runtimeIdentityKey: String {
        relativePath
    }

    /// Полный относительный путь к файлу внутри рабочей области.
    package var relativePath: String {
        guard !directoryPath.isEmpty, directoryPath != InspectorFileSyntaxTokens.rootDirectoryFallback else {
            return fileName
        }
        return "\(directoryPath)\(InspectorFileSyntaxTokens.pathSeparatorCharacter)\(fileName)"
    }

    package init(
        id: UUID = UUID(),
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0,
        timestamp: Date = Date(),
        actorTag: AgentInstanceID = .defaultRoot,
        workspaceRootPath: String? = nil
    ) {
        self.id = id
        self.directoryPath = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        self.fileName = InspectorFileSyntaxTokens.normalizeFileName(fileName)
        self.kind = kind

        let clampedAdded = max(0, addedLines)
        let clampedDeleted = max(0, deletedLines)

        switch kind {
        case .added:
            self.addedLines = clampedAdded
            self.deletedLines = 0
        case .modified:
            self.addedLines = clampedAdded
            self.deletedLines = clampedDeleted
        case .deleted:
            self.addedLines = 0
            self.deletedLines = clampedDeleted
        }

        self.timestamp = timestamp
        self.actorTag = actorTag
        self.workspaceRootPath = workspaceRootPath
    }

    /// Возвращает копию файла с обновлёнными свойствами состояния рантайма.
    package func mergingUpdatedState(
        from updated: AgentChangedFileItem,
        preserveExistingActorTag: Bool = false,
        workspaceRootPathOverride: String? = nil
    ) -> AgentChangedFileItem {
        AgentChangedFileItem(
            id: id,
            directoryPath: updated.directoryPath,
            fileName: updated.fileName,
            kind: updated.kind,
            addedLines: updated.addedLines,
            deletedLines: updated.deletedLines,
            timestamp: updated.timestamp,
            actorTag: preserveExistingActorTag ? actorTag : updated.actorTag,
            workspaceRootPath: workspaceRootPathOverride ?? updated.workspaceRootPath ?? workspaceRootPath
        )
    }

    package func mergingRuntimeState(from updated: AgentChangedFileItem) -> AgentChangedFileItem {
        mergingUpdatedState(from: updated)
    }

    /// Проверяет содержательную эквивалентность файла без учёта синтетического `id` и `timestamp`.
    package func hasEquivalentContent(to other: Self) -> Bool {
        relativePath == other.relativePath &&
            kind == other.kind &&
            addedLines == other.addedLines &&
            deletedLines == other.deletedLines &&
            actorTag == other.actorTag &&
            workspaceRootPath == other.workspaceRootPath
    }

    /// Детерминированно сортирует файлы по алфавиту относительного пути с детерминированным тай-брейком по `id`.
    package static func sortDeterministically(_ files: [AgentChangedFileItem]) -> [AgentChangedFileItem] {
        files.sorted { lhs, rhs in
            let comparison = lhs.relativePath.localizedStandardCompare(rhs.relativePath)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}

/// Неизменяемая доменная модель локального Git-коммита, ещё не отправленного в удалённый репозиторий.
package struct AgentUnpushedCommitItem: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let shortHash: String
    package let subject: String
    package let addedLines: Int
    package let deletedLines: Int
    package let timestamp: Date

    /// Полный текст подсказки с коротким хэшем и сообщением коммита.
    package var fullTooltipText: String {
        "\(shortHash)\(AgentChangeSyntaxTokens.commitTooltipSeparator)\(subject)"
    }

    package init(
        commitHash: String,
        shortHash: String? = nil,
        subject: String,
        addedLines: Int = 0,
        deletedLines: Int = 0,
        timestamp: Date = Date()
    ) {
        let trimmedHash = commitHash.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = trimmedHash
        let resolvedShort = (shortHash?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            $0.isEmpty ? nil : $0
        } ?? String(trimmedHash.prefix(AgentChangeSyntaxTokens.commitShortHashMaxLength))
        self.shortHash = resolvedShort
        self.subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        self.addedLines = max(0, addedLines)
        self.deletedLines = max(0, deletedLines)
        self.timestamp = timestamp
    }
}
