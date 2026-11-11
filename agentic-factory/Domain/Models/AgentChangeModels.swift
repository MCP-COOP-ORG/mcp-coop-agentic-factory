//
//  AgentChangeModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели отслеживания изменённых файлов ИИ-агента (AgentChanges): статус изменения, статистика строк, запись файла и группа папки без зависимости от SwiftUI (Clean Architecture / SOLID / DRY)
//

import Foundation

/// Тип операции над файлом рабочей области, выполненной ИИ-агентом (Clean Architecture Domain Layer).
/// Порядок кейсов задаёт канонический порядок кнопок в капсуле сортировки после кнопки «Все» (`All`):
/// `Added` -> `Modified` -> `Deleted`.
nonisolated public enum AgentChangeKind: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Новый созданный файл (`+N` зелёным).
    case added
    /// Изменённый существующий файл (`+N` зелёным и `-M` красным).
    case modified
    /// Удалённый файл (`-M` красным).
    case deleted

    public var id: String { rawValue }
}

/// Семантические синтаксические токены форматирования счётчиков строк диффа в `AgentChanges` (Zero Magic Strings / Single Source of Truth).
nonisolated public enum AgentChangeSyntaxTokens: Sendable {
    public static let addedLinesPrefix = "+"
    public static let deletedLinesPrefix = "-"
    public static let diffCountSeparator = "/"
    public static let commitShortHashMaxLength: Int = 7
    public static let commitTooltipSeparator = " — "
    public static let singleChildCompactionCount: Int = 1
}

/// Единый доменный контракт любой сущности, обладающей счётчиками добавленных (`+N`) и удалённых (`-M`) строк диффа (`AgentChangedFileItem`, `AgentUnpushedCommitItem` — `100% DRY`).
nonisolated public protocol AgentDiffLineMetricsItem: Sendable {
    /// Количество добавленных строк (`>= 0`).
    var addedLines: Int { get }
    /// Количество удалённых строк (`>= 0`).
    var deletedLines: Int { get }
}

nonisolated public extension AgentDiffLineMetricsItem {
    /// Независимый `Equatable`-счётчик добавленных строк (`+N`) для точечной перерисовки в UI.
    var addedStat: AgentDiffLineStat {
        .added(addedLines)
    }

    /// Независимый `Equatable`-счётчик удалённых строк (`-M`) для точечной перерисовки в UI.
    var deletedStat: AgentDiffLineStat {
        .deleted(deletedLines)
    }

    /// Форматированная строка добавленных линий (`+64`) или `nil`, если добавлений нет.
    var formattedAddedLines: String? {
        addedStat.formattedText
    }

    /// Форматированная строка удалённых линий (`-7`) или `nil`, если удалений нет.
    var formattedDeletedLines: String? {
        deletedStat.formattedText
    }

    /// Показывать ли разделитель `/` между зелёным (`+N`) и красным (`-M`) счётчиками.
    var showsDiffSeparator: Bool {
        addedStat.isVisible && deletedStat.isVisible
    }

    /// Краткая сводка диффа (`+64`, `+18/-7` или `-29`).
    var formattedDiffSummary: String {
        [formattedAddedLines, formattedDeletedLines]
            .compactMap { $0 }
            .joined(separator: AgentChangeSyntaxTokens.diffCountSeparator)
    }
}

/// Тип счётчика строк диффа у изменённого файла (`+N` добавленных или `-M` удалённых).
nonisolated public enum AgentDiffLineStatKind: String, Sendable, Equatable, Hashable, Codable {
    case added
    case deleted

    /// Канонический знаковый префикс счётчика (`+` или `-`).
    public var prefix: String {
        switch self {
        case .added:
            return AgentChangeSyntaxTokens.addedLinesPrefix
        case .deleted:
            return AgentChangeSyntaxTokens.deletedLinesPrefix
        }
    }
}

/// Независимая `Equatable`-модель счётчика строк диффа (`+N` или `-M`), а также парных метрик диффа (`+N / -M`).
/// Реализует `AgentDiffLineMetricsItem` для унифицированного отображения в `AgentDiffLineStatsPairView` и точечной перерисовки (`100% DRY`).
nonisolated public struct AgentDiffLineStat: AgentDiffLineMetricsItem, Sendable, Equatable, Hashable, Codable {
    public let kind: AgentDiffLineStatKind
    public let count: Int
    public let addedLines: Int
    public let deletedLines: Int

    public init(kind: AgentDiffLineStatKind, count: Int) {
        self.kind = kind
        let clamped = max(0, count)
        self.count = clamped
        self.addedLines = kind == .added ? clamped : 0
        self.deletedLines = kind == .deleted ? clamped : 0
    }

    public init(addedLines: Int = 0, deletedLines: Int = 0) {
        let clampedAdded = max(0, addedLines)
        let clampedDeleted = max(0, deletedLines)
        self.addedLines = clampedAdded
        self.deletedLines = clampedDeleted
        if clampedDeleted > 0 && clampedAdded == 0 {
            self.kind = .deleted
            self.count = clampedDeleted
        } else {
            self.kind = .added
            self.count = clampedAdded
        }
    }

    public static func added(_ count: Int) -> AgentDiffLineStat {
        AgentDiffLineStat(kind: .added, count: count)
    }

    public static func deleted(_ count: Int) -> AgentDiffLineStat {
        AgentDiffLineStat(kind: .deleted, count: count)
    }

    /// Отображается ли счётчик в строке файла (`count > 0`).
    public var isVisible: Bool {
        count > 0
    }

    /// Отформатированное строковое представление счётчика (`+64` или `-7`), либо `nil`, если `count == 0`.
    public var formattedText: String? {
        guard isVisible else {
            return nil
        }
        return "\(kind.prefix)\(count)"
    }
}

/// Неизменяемая доменная модель одного изменённого файла внутри папки рабочей области.
/// Соблюдает строгие доменные инварианты счётчиков строк:
/// - для `.added` учитываются только добавленные строки (`deletedLines == 0`),
/// - для `.deleted` учитываются только удалённые строки (`addedLines == 0`),
/// - для `.modified` допускаются и добавленные (`+N`), и удалённые (`-M`) строки.
nonisolated public struct AgentChangedFileItem: InspectorRuntimeSyncableItem, AgentDiffLineMetricsItem, Sendable, Equatable, Hashable, Codable {
    public let id: UUID
    /// Относительный путь к папке рабочей области без завершающего слэша (например, `Features/Inspector/Views`).
    public let directoryPath: String
    /// Имя файла с расширением (например, `InspectorView.swift`).
    public let fileName: String
    /// Статус изменения файла (`.added`, `.modified`, `.deleted`).
    public let kind: AgentChangeKind
    /// Количество добавленных строк (`>= 0`). Для `.deleted` всегда равно `0`.
    public let addedLines: Int
    /// Количество удалённых строк (`>= 0`). Для `.added` всегда равно `0`.
    public let deletedLines: Int
    /// Временная метка фиксации изменения.
    public let timestamp: Date
    /// Агент, зафиксировавший изменение файла (`[MA]`, `[SA-1..3]`).
    public let actorTag: AgentActorTag
    /// Канонический путь к корневой рабочей директории (чекаут проекта, изолированный `worktree` или `Scratch` — `AC-7`).
    public let workspaceRootPath: String?

    /// Соответствие `InspectorCriterionAssociable`: критерием фильтрации файла выступает его `kind`.
    public var criterion: AgentChangeKind { kind }

    /// Соответствие `InspectorRuntimeSyncableItem`: уникальным ключом изменённого файла выступает `relativePath` (`100% DRY`).
    public var runtimeIdentityKey: String { relativePath }

    /// Полный относительный путь к файлу внутри рабочей области (`directoryPath/fileName`).
    public var relativePath: String {
        guard !directoryPath.isEmpty, directoryPath != InspectorFileSyntaxTokens.rootDirectoryFallback else {
            return fileName
        }
        return "\(directoryPath)\(InspectorFileSyntaxTokens.pathSeparatorCharacter)\(fileName)"
    }

    public init(
        id: UUID = UUID(),
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0,
        timestamp: Date = Date(),
        actorTag: AgentActorTag = .mainAgent,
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

    /// Возвращает обновлённую копию записи файла, сохраняя стабильный `id` для `EquatableView` и при необходимости исходный `actorTag` или `workspaceRootPath` (`100% DRY`).
    public func mergingUpdatedState(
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

    public func mergingRuntimeState(from updated: AgentChangedFileItem) -> AgentChangedFileItem {
        mergingUpdatedState(from: updated)
    }

    /// Детерминированно сортирует массив изменённых файлов в алфавитном порядке (`A -> Z`) по `relativePath` (`100% DRY` — `AC-1`).
    public static func sortDeterministically(
        _ files: [AgentChangedFileItem]
    ) -> [AgentChangedFileItem] {
        files.sorted { lhs, rhs in
            let comparison = lhs.relativePath.localizedStandardCompare(rhs.relativePath)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}

/// Группа изменённых файлов, объединённых общей папкой рабочей области (`directoryPath`).
/// Используется для рендеринга раскрывающихся карточек папок во вкладке `Changes`.
nonisolated public struct AgentChangeDirectoryGroup: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Стабильный идентификатор группы, совпадающий с нормализованным путём папки (`directoryPath`).
    public var id: String { directoryPath }
    /// Относительный путь к папке рабочей области (используется как стабильный ключ группы).
    public let directoryPath: String
    /// Упорядоченный список файлов внутри данной папки.
    public let files: [AgentChangedFileItem]

    /// Отображаемый заголовок карточки папки в UI: для корневой директории (`.`) возвращает имя корневой папки рабочей области из `workspaceRootPath` (например, `agentic-factory`), а для вложенных папок — относительный путь `directoryPath`.
    public var displayTitle: String {
        guard directoryPath == InspectorFileSyntaxTokens.rootDirectoryFallback else {
            return directoryPath
        }
        return Self.resolveRootDirectoryDisplayTitle(from: files)
    }

    /// Извлекает имя корневой директории рабочей области из `workspaceRootPath` переданных файлов с фолбэком на `.` (`100% DRY`).
    public static func resolveRootDirectoryDisplayTitle(from files: [AgentChangedFileItem]) -> String {
        if let rootPath = files.lazy.compactMap(\.workspaceRootPath).first(where: { !$0.isEmpty }) {
            let folderName = (rootPath as NSString).lastPathComponent
            if !folderName.isEmpty,
               folderName != String(InspectorFileSyntaxTokens.pathSeparatorCharacter),
               folderName != InspectorFileSyntaxTokens.rootDirectoryFallback {
                return folderName
            }
        }
        return InspectorFileSyntaxTokens.rootDirectoryFallback
    }

    /// Суммарное количество добавленных строк по всем файлам папки.
    public var totalAddedLines: Int {
        files.reduce(0) { $0 + $1.addedLines }
    }

    /// Суммарное количество удалённых строк по всем файлам папки.
    public var totalDeletedLines: Int {
        files.reduce(0) { $0 + $1.deletedLines }
    }

    public init(
        directoryPath: String,
        files: [AgentChangedFileItem]
    ) {
        self.directoryPath = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        self.files = files
    }
}

/// Иерархический узел компактного префиксного дерева изменённых папок рабочей области (`Compact Folders`).
/// Строится строго по непустым путям изменённых файлов: одиночные промежуточные папки без собственных файлов
/// компактно склеиваются через `/` (например, `Core/Theme/Models`), а общие родительские пакеты разветвляются в поддерево (`Features` -> `AgentChanges/Views`, `Inspector/Views`).
nonisolated public struct AgentChangeDirectoryTreeNode: Identifiable, Sendable, Equatable, Hashable, Codable {
    /// Стабильный идентификатор узла, совпадающий с полным нормализованным путём папки от корня рабочей области (`directoryPath`).
    public var id: String { directoryPath }
    /// Полный нормализованный относительный путь папки от корня рабочей области (совместим с `SessionInspectorSnapshot.collapsedChangeDirectories`).
    public let directoryPath: String
    /// Компактный отображаемый заголовок узла относительно родительской папки дерева.
    public let displayTitle: String
    /// Упорядоченные по алфавиту (`A -> Z`) дочерние подпапки с изменёнными файлами.
    public let children: [AgentChangeDirectoryTreeNode]
    /// Упорядоченные по алфавиту (`A -> Z`) изменённые файлы, лежащие непосредственно в данной папке.
    public let files: [AgentChangedFileItem]

    /// Суммарное количество добавленных строк по файлам узла и всех вложенных подпапок.
    public var totalAddedLines: Int {
        files.reduce(.zero) { $0 + $1.addedLines } + children.reduce(.zero) { $0 + $1.totalAddedLines }
    }

    /// Суммарное количество удалённых строк по файлам узла и всех вложенных подпапок.
    public var totalDeletedLines: Int {
        files.reduce(.zero) { $0 + $1.deletedLines } + children.reduce(.zero) { $0 + $1.totalDeletedLines }
    }

    /// Общее количество изменённых файлов в узле и всех его дочерних подпапках.
    public var totalFileCount: Int {
        files.count + children.reduce(.zero) { $0 + $1.totalFileCount }
    }

    public init(
        directoryPath: String,
        displayTitle: String,
        children: [AgentChangeDirectoryTreeNode] = [],
        files: [AgentChangedFileItem] = []
    ) {
        self.directoryPath = InspectorFileSyntaxTokens.normalizeDirectoryPath(directoryPath)
        self.displayTitle = displayTitle
        self.children = children
        self.files = files
    }

    /// Строит компактное префиксное дерево (`Compact Trie`) исключительно для директорий, содержащих изменённые файлы (`AC-1`).
    public static func buildTree(from files: [AgentChangedFileItem]) -> [AgentChangeDirectoryTreeNode] {
        guard !files.isEmpty else {
            return []
        }

        let separator = String(InspectorFileSyntaxTokens.pathSeparatorCharacter)
        let trieRoot = TrieDirectoryNode(segment: "", fullDirectoryPath: "")
        var rootFiles: [AgentChangedFileItem] = []

        for file in files {
            guard file.directoryPath != InspectorFileSyntaxTokens.rootDirectoryFallback else {
                rootFiles.append(file)
                continue
            }

            let segments = file.directoryPath
                .split(separator: InspectorFileSyntaxTokens.pathSeparatorCharacter, omittingEmptySubsequences: true)
                .map(String.init)
            guard !segments.isEmpty else {
                rootFiles.append(file)
                continue
            }

            var current = trieRoot
            var accumulatedPath = ""
            for segment in segments {
                accumulatedPath = accumulatedPath.isEmpty ? segment : "\(accumulatedPath)\(separator)\(segment)"
                current = current.child(for: segment, fullDirectoryPath: accumulatedPath)
            }
            current.directFiles.append(file)
        }

        let sortedTopKeys = trieRoot.childrenBySegment.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        let topLevelSubtrees = sortedTopKeys.compactMap { key in
            trieRoot.childrenBySegment[key].map(buildCompactedNode(from:))
        }

        guard !rootFiles.isEmpty else {
            return topLevelSubtrees
        }

        let sortedRootFiles = sortFilesInDirectory(rootFiles)
        let rootDisplayTitle = AgentChangeDirectoryGroup.resolveRootDirectoryDisplayTitle(from: files)
        return [
            AgentChangeDirectoryTreeNode(
                directoryPath: InspectorFileSyntaxTokens.rootDirectoryFallback,
                displayTitle: rootDisplayTitle,
                children: topLevelSubtrees,
                files: sortedRootFiles
            )
        ]
    }

    private static func buildCompactedNode(from startNode: TrieDirectoryNode) -> AgentChangeDirectoryTreeNode {
        let separator = String(InspectorFileSyntaxTokens.pathSeparatorCharacter)
        var current = startNode
        var compactedSegments = [startNode.segment]

        while current.directFiles.isEmpty,
              current.childrenBySegment.count == AgentChangeSyntaxTokens.singleChildCompactionCount,
              let singleChild = current.childrenBySegment.values.first {
            current = singleChild
            compactedSegments.append(singleChild.segment)
        }

        let sortedChildKeys = current.childrenBySegment.keys.sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        let childNodes = sortedChildKeys.compactMap { key in
            current.childrenBySegment[key].map(buildCompactedNode(from:))
        }
        let sortedFiles = sortFilesInDirectory(current.directFiles)

        return AgentChangeDirectoryTreeNode(
            directoryPath: current.fullDirectoryPath,
            displayTitle: compactedSegments.joined(separator: separator),
            children: childNodes,
            files: sortedFiles
        )
    }

    private static func sortFilesInDirectory(_ items: [AgentChangedFileItem]) -> [AgentChangedFileItem] {
        items.sorted { lhs, rhs in
            let comparison = lhs.fileName.localizedStandardCompare(rhs.fileName)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private final class TrieDirectoryNode {
        let segment: String
        let fullDirectoryPath: String
        var childrenBySegment: [String: TrieDirectoryNode] = [:]
        var directFiles: [AgentChangedFileItem] = []

        init(segment: String, fullDirectoryPath: String) {
            self.segment = segment
            self.fullDirectoryPath = fullDirectoryPath
        }

        func child(for segment: String, fullDirectoryPath: String) -> TrieDirectoryNode {
            if let existing = childrenBySegment[segment] {
                return existing
            }
            let created = TrieDirectoryNode(segment: segment, fullDirectoryPath: fullDirectoryPath)
            childrenBySegment[segment] = created
            return created
        }
    }
}

/// Неизменяемая доменная модель одного незапушенного локального Git-коммита (`Unpushed Commit` — `AC-9`, `AC-10`).
/// Отображается в нижней скроллируемой секции (`160pt`) вкладки `Inspector -> Changes` и переиспользует
/// единый протокол счётчиков строк диффа `AgentDiffLineMetricsItem` (`+N / -M`, `100% DRY`).
nonisolated public struct AgentUnpushedCommitItem: Identifiable, AgentDiffLineMetricsItem, Sendable, Equatable, Hashable, Codable {
    /// Полный SHA-1/SHA-256 хэш коммита (стабильный `Identifiable.id`).
    public let id: String
    /// Короткий 7-символьный хэш коммита (например, `cad7456`).
    public let shortHash: String
    /// Заголовок коммита (первая строка commit message).
    public let subject: String
    /// Суммарное количество добавленных строк по всем файлам коммита (`>= 0`).
    public let addedLines: Int
    /// Суммарное количество удалённых строк по всем файлам коммита (`>= 0`).
    public let deletedLines: Int
    /// Временная метка создания коммита.
    public let timestamp: Date

    /// Полный текст всплывающей подсказки (`.help(...)`) для строки коммита (`shortHash — subject`).
    public var fullTooltipText: String {
        "\(shortHash)\(AgentChangeSyntaxTokens.commitTooltipSeparator)\(subject)"
    }

    public init(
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
