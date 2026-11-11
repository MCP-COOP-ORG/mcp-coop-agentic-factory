//
//  AtMentionDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/AtMentions
//  Чистые доменные модели подсистемы `@`-меншенов (At-Mentions): токены, категории, бейджи, цели привязки, дескрипторы кандидатов палитры, паспорта чипов и структуры резолвинга контекста (SDD AC-1..AC-8 / Clean Architecture / Swift 6 / Sendable / Zero Magic)
//

import Foundation

// MARK: - Непереводимые синтаксические и протокольные токены At-Mentions (Single Source of Truth / Zero Magic)

/// Централизованный реестр непереводимых маркеров, XML-конвертов и лимитов подсистемы `@`-меншенов (`AC-1 .. AC-8`).
nonisolated public enum AtMentionTokens: Sendable {
    public static let leadingAt = "@"
    public static let leadingAtCharacter: Character = "@"
    public static let gitDiffTokenBody = "git:diff"
    public static let gitCommitPrefix = "git:"
    public static let symbolLineAnchorInfix = "#L"
    public static let colonSeparator = ":"
    public static let spaceSeparator = " "

    // XML-теги и имена атрибутов хвостового контекста (<mentioned_context> — AC-4, AC-5, AC-6)
    public static let mentionedContextTagName = "mentioned_context"
    public static let mentionedContextOpenTag = "<\(mentionedContextTagName)>"
    public static let mentionedContextCloseTag = "</\(mentionedContextTagName)>"

    public static let mentionTagName = "mention"
    public static let mentionCloseTag = "</\(mentionTagName)>"

    public static let subagentDirectiveTagName = "subagent_delegation_directive"
    public static let subagentDirectiveCloseTag = "</\(subagentDirectiveTagName)>"

    public static let attributeKind = "kind"
    public static let attributeToken = "token"
    public static let attributePath = "path"
    public static let attributeInjection = "injection"
    public static let attributeLines = "lines"
    public static let attributeSHA256 = "sha256"
    public static let attributeReadOnly = "read_only"
    public static let readOnlyTrue = "true"
    public static let readOnlyFalse = "false"

    // Числовые бюджеты прогрессивного раскрытия (Single Source of Truth / Zero Magic Numbers — AC-4, AC-5)
    public static let maxFuzzyResults: Int = 30
    public static let maxPriorityItems: Int = 5
    public static let maxFullFileBytes: Int = 32_768
    public static let maxFullFileLines: Int = 400
    public static let oversizedFilePreviewLines: Int = 60
    public static let symbolContextLeadingLines: Int = 10
    public static let symbolContextTrailingLines: Int = 45
    public static let maxDirectoryPassportEntries: Int = 60
    public static let maxFullGitDiffBytes: Int = 24_576
    public static let maxGitPassportHunkBytes: Int = 16_384
    public static let maxArtifactInlineBytes: Int = 32_768

    /// Проверяет, допустим ли символ внутри поискового запроса автодополнения `@` (буквы, цифры и `/`, `.`, `:`, `-`, `_`, `#`).
    public static func isValidAutocompleteQueryCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "/" || character == "." || character == ":" || character == "-" || character == "_" || character == "#"
    }

    /// Находит активный токен `@запрос` перед текущей позицией курсора для всплывающей палитры автодополнения (`AC-2`).
    public static func activeAutocompleteMatch(
        in text: String,
        caretUTF16Offset: Int? = nil
    ) -> ActiveAtMentionAutocompleteMatch? {
        guard let match = ComposerTriggerScanner.activeMatch(
            in: text,
            caretUTF16Offset: caretUTF16Offset,
            triggerCharacter: leadingAtCharacter,
            isValidQueryCharacter: isValidAutocompleteQueryCharacter
        ) else {
            return nil
        }
        return ActiveAtMentionAutocompleteMatch(
            tokenRange: match.tokenRange,
            query: match.query,
            atUTF16Location: match.triggerUTF16Location
        )
    }

    /// За один линейный проход извлекает все валидные самостоятельные `@`-токены вне обратных кавычек `` `...` `` (`AC-3`, `AC-7`).
    public static func extractStandaloneMentions(
        in text: String
    ) -> [ActiveAtMentionAutocompleteMatch] {
        ComposerTriggerScanner.extractStandaloneTokens(
            in: text,
            triggerCharacter: leadingAtCharacter,
            isValidQueryCharacter: isValidAutocompleteQueryCharacter
        ).map { match in
            ActiveAtMentionAutocompleteMatch(
                tokenRange: match.tokenRange,
                query: match.query,
                atUTF16Location: match.triggerUTF16Location
            )
        }
    }
}

/// Результат поиска активного токена `@запрос` относительно текущей позиции каретки в композере (`AC-2`).
nonisolated public struct ActiveAtMentionAutocompleteMatch: Sendable, Equatable {
    /// Диапазон всего слова от `@` до правой границы токена (для точечной замены при выборе кандидата).
    public let tokenRange: Range<String.Index>
    /// Поисковый префикс от `@` до курсора.
    public let query: String
    /// Смещение символа `@` в UTF-16 кодовых единицах `NSTextView`.
    public let atUTF16Location: Int

    public init(
        tokenRange: Range<String.Index>,
        query: String,
        atUTF16Location: Int
    ) {
        self.tokenRange = tokenRange
        self.query = query
        self.atUTF16Location = atUTF16Location
    }
}

// MARK: - Категории и бейджи контуров At-Mentions (AC-1, AC-2)

/// Канонические 7 контуров обнаружения сущностей для `@`-меншенов фабрики (`AC-1`).
nonisolated public enum AtMentionCategoryKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case filesAndFolders = "files_folders"
    case astSymbols = "ast_symbols"
    case contextGraph = "context_graph"
    case git = "git"
    case subagents = "subagents"
    case artifacts = "artifacts"
    case mcpResources = "mcp_resources"

    public var id: String { rawValue }

    /// Требует ли данная категория открытого чекаута проекта (в режиме `Scratch` скрываются проектные контуры — `AC-1`).
    public var requiresProjectWorkspace: Bool {
        switch self {
        case .filesAndFolders, .astSymbols, .contextGraph, .git:
            return true
        case .subagents, .artifacts, .mcpResources:
            return false
        }
    }

    /// Требует ли данная категория активного режима графа контекста (`AgentContextGraphMode.enabled` — `AC-1`).
    public var requiresEnabledContextGraph: Bool {
        switch self {
        case .contextGraph:
            return true
        case .filesAndFolders, .astSymbols, .git, .subagents, .artifacts, .mcpResources:
            return false
        }
    }

    /// Бейдж контура по умолчанию для категории.
    public var defaultBadge: AtMentionBadgeKind {
        switch self {
        case .filesAndFolders: .file
        case .astSymbols: .symbol
        case .contextGraph: .contextNode
        case .git: .git
        case .subagents: .subagent
        case .artifacts: .artifact
        case .mcpResources: .mcpResource
        }
    }
}

/// Визуальные бейджи контуров `@`-меншенов (Zero Magic Strings — `AC-2`).
nonisolated public enum AtMentionBadgeKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case file = "FILE"
    case directory = "DIR"
    case symbol = "SYM"
    case contextNode = "CTX"
    case git = "GIT"
    case subagent = "AGENT"
    case artifact = "ART"
    case mcpResource = "MCP"
}

// MARK: - Целевая сущность меншена (AtMentionTarget — Single Source of Truth / AC-1..AC-7)

/// Типизированная доменная цель привязки меншена к конкретному объекту одного из 7 контуров рантайма.
nonisolated public enum AtMentionTarget: Codable, Sendable, Equatable, Hashable {
    case workspaceFile(relativePath: String)
    case workspaceDirectory(relativePath: String)
    case astSymbol(relativeFilePath: String, symbolName: String, kindRawValue: String, line: Int)
    case contextNode(nodeID: String, relativeFilePath: String)
    case gitWorkingDiff
    case gitCommit(shortSHA: String, fullSHA: String, subject: String)
    case subagent(actorTag: AgentActorTag, roleSlug: String, displayName: String, allowsFilesystemWrite: Bool)
    case sessionArtifact(runtimeIdentityKey: String, fileName: String, kind: AgentArtifactKind, artifactFilePath: String?)
    case mcpResource(serverID: String, serverName: String, uri: String, name: String, mimeType: String?)

    /// Детерминированный канонический строковый ключ цели для дедупликации чипов и персистентности (`100% DRY`).
    public var canonicalTargetKey: String {
        switch self {
        case let .workspaceFile(relativePath):
            return "file:\(relativePath)"
        case let .workspaceDirectory(relativePath):
            return "dir:\(relativePath)"
        case let .astSymbol(relativeFilePath, symbolName, _, line):
            return "sym:\(relativeFilePath)#L\(line):\(symbolName)"
        case let .contextNode(nodeID, _):
            return "ctx:\(nodeID)"
        case .gitWorkingDiff:
            return AtMentionTokens.gitDiffTokenBody
        case let .gitCommit(shortSHA, fullSHA, _):
            let resolvedHash = fullSHA.isEmpty ? shortSHA : fullSHA
            return "\(AtMentionTokens.gitCommitPrefix)\(resolvedHash)"
        case let .subagent(_, roleSlug, _, _):
            return "agent:\(roleSlug)"
        case let .sessionArtifact(runtimeIdentityKey, _, _, _):
            return "art:\(runtimeIdentityKey)"
        case let .mcpResource(serverID, _, uri, _, _):
            return "mcp:\(serverID):\(uri)"
        }
    }

    /// Соответствующий визуальный бейдж сущности.
    public var defaultBadgeKind: AtMentionBadgeKind {
        switch self {
        case .workspaceFile: .file
        case .workspaceDirectory: .directory
        case .astSymbol: .symbol
        case .contextNode: .contextNode
        case .gitWorkingDiff, .gitCommit: .git
        case .subagent: .subagent
        case .sessionArtifact: .artifact
        case .mcpResource: .mcpResource
        }
    }
}

// MARK: - Дескриптор кандидата палитры автодополнения (AtMentionCandidateDescriptor — AC-2)

/// Описание элемента палитры быстрого выбора `@`-меншенов в `PromptComposer`.
nonisolated public struct AtMentionCandidateDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    /// Уникальный стабильный идентификатор кандидата.
    public let id: String
    /// Категория контура.
    public let category: AtMentionCategoryKind
    /// Визуальный бейдж типа сущности.
    public let badge: AtMentionBadgeKind
    /// Токен вставки в редактор без ведущего `@` (например, `"agentic-factory/Core/Kernel.swift"`, `"PathCanonicalizer#L13"`, `"git:diff"`).
    public let insertionToken: String
    /// Заголовок элемента в палитре (имя файла, имя символа, slug агента).
    public let title: String
    /// Вторичная строка описания (относительный путь, сигнатура, статус diff).
    public let subtitle: String?
    /// Связанная типизированная цель меншена.
    public let target: AtMentionTarget
    /// Относится ли кандидат к приоритетным элементам текущей сессии (изменённый файл из `Changes`, свежий артефакт).
    public let isPrioritySessionItem: Bool

    /// Полный строковый токен для отображения в тексте с ведущим знаком `@`.
    public var displayTokenWithAt: String {
        "\(AtMentionTokens.leadingAt)\(insertionToken)"
    }

    public init(
        id: String,
        category: AtMentionCategoryKind,
        badge: AtMentionBadgeKind,
        insertionToken: String,
        title: String,
        subtitle: String? = nil,
        target: AtMentionTarget,
        isPrioritySessionItem: Bool = false
    ) {
        self.id = id
        self.category = category
        self.badge = badge
        self.insertionToken = insertionToken
        self.title = title
        self.subtitle = subtitle
        self.target = target
        self.isPrioritySessionItem = isPrioritySessionItem
    }
}

// MARK: - Компактный персистентный паспорт привязанного меншена (AtMentionAttachment — AC-3, AC-8)

/// Иммутабельный паспорт выбранного `@`-меншена для верхних чипов `PromptComposer`,
/// сообщения `ConversationMessage.mentions` и персистентного журнала `events-MA.jsonl`.
nonisolated public struct AtMentionAttachment: Identifiable, Codable, Sendable, Equatable, Hashable {
    /// Канонический ключ дедупликации (соответствует `target.canonicalTargetKey`).
    public let id: String
    /// Бейдж типа сущности (`FILE`, `DIR`, `SYM`, `CTX`, `GIT`, `AGENT`, `ART`, `MCP`).
    public let badge: AtMentionBadgeKind
    /// Токен вставки без ведущего `@`.
    public let insertionToken: String
    /// Отображаемый заголовок в чипе.
    public let displayTitle: String
    /// Дополнительное пояснение (относительный путь, хэш коммита).
    public let subtitle: String?
    /// Целевой объект меншена.
    public let target: AtMentionTarget
    /// Опциональный путь к файлу на диске для действий Reveal in Finder / Copy Path в UI.
    public let revealableFilePath: String?

    /// Полный строковый токен с ведущим знаком `@`.
    public var displayTokenWithAt: String {
        "\(AtMentionTokens.leadingAt)\(insertionToken)"
    }

    public init(
        id: String,
        badge: AtMentionBadgeKind,
        insertionToken: String,
        displayTitle: String,
        subtitle: String? = nil,
        target: AtMentionTarget,
        revealableFilePath: String? = nil
    ) {
        self.id = id
        self.badge = badge
        self.insertionToken = insertionToken
        self.displayTitle = displayTitle
        self.subtitle = subtitle
        self.target = target
        self.revealableFilePath = revealableFilePath
    }

    public init(
        candidate: AtMentionCandidateDescriptor,
        revealableFilePath: String? = nil
    ) {
        self.init(
            id: candidate.target.canonicalTargetKey,
            badge: candidate.badge,
            insertionToken: candidate.insertionToken,
            displayTitle: candidate.title,
            subtitle: candidate.subtitle,
            target: candidate.target,
            revealableFilePath: revealableFilePath
        )
    }
}

// MARK: - Модели резолвинга прогрессивного контекста (AtMentionResolution — AC-4..AC-7)

/// Режим внедрения полезной нагрузки меншена в `<mentioned_context>`.
nonisolated public enum AtMentionInjectionMode: String, Codable, Sendable, Equatable, Hashable {
    case full = "full"
    case symbolSlice = "symbol_slice"
    case structuralPassport = "structural_passport"
    case gitDiff = "git_diff"
    case gitPassport = "git_passport"
    case artifactContent = "artifact_content"
    case artifactMetadata = "artifact_metadata"
    case mcpResourceContent = "mcp_resource_content"
    case subagentDirective = "subagent_directive"
}

/// Предупреждение безопасности при валидации или чтении целевого меншена (`AC-7`).
nonisolated public enum AtMentionSecurityWarningKind: Codable, Sendable, Equatable, Hashable {
    case symlinkEscapeRejected(path: String)
    case protectedPathBlocked(path: String)
    case nonexistentTarget(token: String)
    case readFailed(path: String, reason: String)
    case tokenBudgetExceeded(token: String, estimatedTokens: Int)
}

/// Запись предварительно прогретого Read Cache для Contour #4 (`AC-4`).
nonisolated public struct PreloadedReadCacheEntry: Codable, Sendable, Equatable, Hashable {
    public let toolName: String
    public let targetKey: String
    public let outputContent: String
    public let sha256Hex: String

    public init(
        toolName: String = AgentToolTokens.readFileToolName,
        targetKey: String,
        outputContent: String,
        sha256Hex: String
    ) {
        self.toolName = toolName
        self.targetKey = targetKey
        self.outputContent = outputContent
        self.sha256Hex = sha256Hex
    }
}

/// Разрешённый элемент контекста меншена с готовым XML-представлением (`AC-4`).
nonisolated public struct ResolvedAtMentionItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let attachment: AtMentionAttachment
    public let injectionMode: AtMentionInjectionMode
    public let renderedXML: String
    public let estimatedTokens: Int
    public let seededCacheKey: String?

    public init(
        id: String,
        attachment: AtMentionAttachment,
        injectionMode: AtMentionInjectionMode,
        renderedXML: String,
        estimatedTokens: Int = 0,
        seededCacheKey: String? = nil
    ) {
        self.id = id
        self.attachment = attachment
        self.injectionMode = injectionMode
        self.renderedXML = renderedXML
        self.estimatedTokens = max(0, estimatedTokens)
        self.seededCacheKey = seededCacheKey
    }
}

/// Итоговый результат резолвинга всех меншенов запроса для отправки в когнитивный пайплайн (`AC-4..AC-7`).
nonisolated public struct AtMentionResolutionOutcome: Sendable, Equatable {
    /// Готовый XML-блок `<mentioned_context>...</mentioned_context>` для добавления в хвост сообщения пользователя (или `nil`, если меншенов нет).
    public let renderedMentionedContextXML: String?
    /// Список успешно разрешённых привязанных паспортов для персистентности в `ConversationMessage.mentions`.
    public let resolvedAttachments: [AtMentionAttachment]
    /// Список спецификаций саб-агентов, делегированных через директивы меншенов (`AC-5`).
    public let delegatedSubagentSpecs: [AtMentionTarget]
    /// Предупреждения безопасности или ошибок чтения (логируются в `Inspector -> Logs` без падения хода).
    public let warnings: [AtMentionSecurityWarningKind]
    /// Записи для прогрева Contour #4 `SHA-256` Read Cache.
    public let preloadedReadCacheEntries: [PreloadedReadCacheEntry]

    public init(
        renderedMentionedContextXML: String? = nil,
        resolvedAttachments: [AtMentionAttachment] = [],
        delegatedSubagentSpecs: [AtMentionTarget] = [],
        warnings: [AtMentionSecurityWarningKind] = [],
        preloadedReadCacheEntries: [PreloadedReadCacheEntry] = []
    ) {
        self.renderedMentionedContextXML = renderedMentionedContextXML
        self.resolvedAttachments = resolvedAttachments
        self.delegatedSubagentSpecs = delegatedSubagentSpecs
        self.warnings = warnings
        self.preloadedReadCacheEntries = preloadedReadCacheEntries
    }

    public static let empty = AtMentionResolutionOutcome()
}
