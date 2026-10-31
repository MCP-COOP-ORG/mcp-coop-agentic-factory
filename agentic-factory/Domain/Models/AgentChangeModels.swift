//
//  AgentChangeModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Доменные модели отслеживания изменённых файлов ИИ-агента, сгруппированных по папкам рабочей области (Clean Architecture / Sendable / DRY / Zero Magic Strings)
//

import Foundation

/// Категории изменений файлов в рабочей области проекта (`Changes`), создаваемых или модифицируемых ИИ-агентом.
public enum AgentChangeKind: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// Новые созданные агентом файлы (`+added`).
    case added
    /// Модифицированные существующие файлы проекта (`+added/-deleted`).
    case modified
    /// Удалённые агентом файлы проекта (`-deleted`).
    case deleted

    public var id: String { rawValue }
}

/// Тип счётчика строк диффа для единой `Equatable`-сущности `AgentDiffLineStat` (`100% DRY`).
public enum AgentDiffLineStatKind: String, Sendable, Equatable {
    case added
    case deleted

    /// Строго типизированный префикс знака счётчика (`+` или `-`) без магических литералов в коде.
    public var signPrefix: String {
        switch self {
        case .added:
            return AgentChangeSyntaxTokens.addedPrefix
        case .deleted:
            return AgentChangeSyntaxTokens.deletedPrefix
        }
    }
}

/// Строго типизированные доменные разделители и префиксы путей/диффа (Zero Magic Strings).
public enum AgentChangeSyntaxTokens: Sendable {
    public static let pathSeparator = "/"
    public static let extensionDotCharacter: Character = "."
    public static let diffCountSeparator = "/"
    public static let addedPrefix = "+"
    public static let deletedPrefix = "-"
}

/// Единая изолированная доменная `Equatable`-сущность счётчика строк диффа (`+N` или `-M`) без дублирования кода (`100% DRY`).
/// Каждая строка файла хранит два независимых экземпляра (`addedStat` и `deletedStat`), чтобы изменение одного счётчика не вызывало ререндер всей строки.
public struct AgentDiffLineStat: Sendable, Equatable {
    public let kind: AgentDiffLineStatKind
    public let count: Int

    public var isVisible: Bool {
        count > 0
    }

    public var formattedText: String? {
        guard isVisible else {
            return nil
        }
        return "\(kind.signPrefix)\(count)"
    }

    public init(kind: AgentDiffLineStatKind, count: Int) {
        self.kind = kind
        self.count = max(0, count)
    }

    public nonisolated static func == (lhs: AgentDiffLineStat, rhs: AgentDiffLineStat) -> Bool {
        lhs.kind == rhs.kind && lhs.count == rhs.count
    }

    /// Фабрика счётчика добавленных строк (`+N`).
    public static func added(_ count: Int) -> AgentDiffLineStat {
        AgentDiffLineStat(kind: .added, count: count)
    }

    /// Фабрика счётчика удалённых строк (`-M`).
    public static func deleted(_ count: Int) -> AgentDiffLineStat {
        AgentDiffLineStat(kind: .deleted, count: count)
    }
}

/// Неизменяемая доменная модель одного изменённого файла в потоке изменений инспектора (`Changes`).
/// Подписана на `InspectorCriterionAssociable`, чтобы обобщённый фильтр `InspectorTabFeatureViewModel`
/// фильтровал файлы по `kind: AgentChangeKind` без дублирования кода (DRY).
public struct AgentChangedFileItem: Sendable, Identifiable, Equatable, InspectorCriterionAssociable {
    public let id: UUID
    /// Относительный путь папки от корня текущей рабочей области (например, `Features/AgentChanges/Views`).
    public let directoryPath: String
    /// Имя файла с расширением (например, `AgentChangesView.swift`).
    public let fileName: String
    /// Статус изменения документа (`.added`, `.modified`, `.deleted`).
    public let kind: AgentChangeKind
    /// Независимая сущность счётчика добавленных строк (`+N`; для `.deleted` всегда `0`).
    public let addedStat: AgentDiffLineStat
    /// Независимая сущность счётчика удалённых строк (`-M`; для `.added` всегда `0`).
    public let deletedStat: AgentDiffLineStat

    /// Количество добавленных строк (`+N`).
    public var addedLines: Int { addedStat.count }
    /// Количество удалённых строк (`-M`).
    public var deletedLines: Int { deletedStat.count }

    public var criterion: AgentChangeKind { kind }

    /// Полный относительный путь к файлу от корня рабочей области (`directoryPath/fileName`).
    public var relativePath: String {
        if directoryPath.isEmpty || directoryPath == AgentChangeSyntaxTokens.pathSeparator {
            return fileName
        }
        return directoryPath + AgentChangeSyntaxTokens.pathSeparator + fileName
    }

    public init(
        id: UUID = UUID(),
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0
    ) {
        self.id = id
        let normalizedDirectory = Self.normalizeDirectoryPath(directoryPath)
        let normalizedFileName = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.directoryPath = normalizedDirectory
        self.fileName = normalizedFileName
        self.kind = kind

        switch kind {
        case .added:
            self.addedStat = .added(max(1, addedLines))
            self.deletedStat = .deleted(0)
        case .deleted:
            self.addedStat = .added(0)
            self.deletedStat = .deleted(max(1, deletedLines))
        case .modified:
            let safeAdded = max(0, addedLines)
            let safeDeleted = max(0, deletedLines)
            let resolvedAdded = (safeAdded == 0 && safeDeleted == 0) ? 1 : safeAdded
            self.addedStat = .added(resolvedAdded)
            self.deletedStat = .deleted(safeDeleted)
        }
    }

    /// Нормализует относительный путь папки от корня рабочей области, убирая лишние ведущие и завершающие слеши.
    public static func normalizeDirectoryPath(_ rawPath: String) -> String {
        let trimmed = rawPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: AgentChangeSyntaxTokens.pathSeparator))
        return trimmed.isEmpty ? AgentChangeSyntaxTokens.pathSeparator : trimmed
    }
}

/// Доменная модель группы папки верхнего уровня во вкладке `Changes`, объединяющей изменённые файлы одной директории.
/// Подписана на `Identifiable` и `Equatable` для сохранения идентичности и плавной анимации фильтрации в `InspectorItemStreamListView`.
public struct AgentChangeDirectoryGroup: Sendable, Identifiable, Equatable {
    /// Уникальный идентификатор группы папки, совпадающий с нормализованным относительным путём `directoryPath`.
    public var id: String { directoryPath }
    /// Относительный путь папки от корня текущей рабочей области.
    public let directoryPath: String
    /// Упорядоченный список изменённых файлов внутри данной папки.
    public let files: [AgentChangedFileItem]

    public init(
        directoryPath: String,
        files: [AgentChangedFileItem]
    ) {
        self.directoryPath = AgentChangedFileItem.normalizeDirectoryPath(directoryPath)
        self.files = files
    }
}
