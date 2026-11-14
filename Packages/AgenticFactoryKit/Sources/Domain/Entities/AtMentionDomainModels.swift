// ABOUTME: Domain/Entities/AtMentionDomainModels.swift
// ROLE: Доменные модели @-меншенов: категории, цели, кандидаты палитры, паспорта чипов и резолвинг.
// BOUNDARIES: Запрещены сервисы файлового чтения с диска, git CLI и поиск по кодовой базе.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

// MARK: - Токены At-Mentions

/// Централизованный реестр непереводимых маркеров, XML-конвертов и лимитов подсистемы `@`-меншенов.
package enum AtMentionTokens: Sendable {
    package static let leadingAt = "@"
    package static let leadingAtCharacter: Character = "@"
    package static let gitDiffTokenBody = "git:diff"
    package static let gitCommitPrefix = "git:"
    package static let symbolLineAnchorInfix = "#L"
    package static let colonSeparator = ":"
    package static let spaceSeparator = " "

    package static let mentionedContextTagName = "mentioned_context"
    package static let mentionedContextOpenTag = "<\(mentionedContextTagName)>"
    package static let mentionedContextCloseTag = "</\(mentionedContextTagName)>"

    package static let mentionTagName = "mention"
    package static let mentionCloseTag = "</\(mentionTagName)>"

    package static let subagentDirectiveTagName = "subagent_delegation_directive"
    package static let subagentDirectiveCloseTag = "</\(subagentDirectiveTagName)>"

    package static let attributeKind = "kind"
    package static let attributeToken = "token"
    package static let attributePath = "path"
    package static let attributeInjection = "injection"
    package static let attributeLines = "lines"
    package static let attributeSHA256 = "sha256"
    package static let attributeReadOnly = "read_only"
    package static let readOnlyTrue = "true"
    package static let readOnlyFalse = "false"

    package static let maxFuzzyResults: Int = 30
    package static let maxPriorityItems: Int = 5
    package static let maxFullFileBytes: Int = 32_768
    package static let maxFullFileLines: Int = 400
    package static let oversizedFilePreviewLines: Int = 60
    package static let symbolContextLeadingLines: Int = 10
    package static let symbolContextTrailingLines: Int = 45
    package static let maxDirectoryPassportEntries: Int = 60
    package static let maxFullGitDiffBytes: Int = 24_576
    package static let maxGitPassportHunkBytes: Int = 16_384
    package static let maxArtifactInlineBytes: Int = 32_768

    /// Проверяет, допустим ли символ внутри поискового запроса автодополнения `@`.
    package static func isValidAutocompleteQueryCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "/" || character == "."
            || character == ":" || character == "-" || character == "_" || character == "#"
    }

    /// Находит активный токен `@запрос` перед текущей позицией курсора.
    package static func activeAutocompleteMatch(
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

    /// Извлекает все самостоятельные `@`-токены вне обратных кавычек.
    package static func extractStandaloneMentions(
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

// MARK: - Активный токен автодополнения

/// Результат поиска активного токена `@запрос` относительно текущей позиции каретки.
package struct ActiveAtMentionAutocompleteMatch: Sendable, Equatable {
    package let tokenRange: Range<String.Index>
    package let query: String
    package let atUTF16Location: Int

    package init(
        tokenRange: Range<String.Index>,
        query: String,
        atUTF16Location: Int
    ) {
        self.tokenRange = tokenRange
        self.query = query
        self.atUTF16Location = atUTF16Location
    }
}

// MARK: - Категории и бейджи контуров At-Mentions

/// Канонические 7 контуров обнаружения сущностей для `@`-меншенов фабрики.
package enum AtMentionCategoryKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case filesAndFolders = "files_folders"
    case astSymbols = "ast_symbols"
    case contextGraph = "context_graph"
    case git = "git"
    case subagents = "subagents"
    case artifacts = "artifacts"
    case mcpResources = "mcp_resources"

    package var id: String { rawValue }

    package var requiresProjectWorkspace: Bool {
        switch self {
        case .filesAndFolders, .astSymbols, .contextGraph, .git:
            return true
        case .subagents, .artifacts, .mcpResources:
            return false
        }
    }

    package var requiresEnabledContextGraph: Bool {
        switch self {
        case .contextGraph:
            return true
        case .filesAndFolders, .astSymbols, .git, .subagents, .artifacts, .mcpResources:
            return false
        }
    }

    package var defaultBadge: AtMentionBadgeKind {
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

/// Визуальные бейджи контуров `@`-меншенов.
package enum AtMentionBadgeKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case file = "FILE"
    case directory = "DIR"
    case symbol = "SYM"
    case contextNode = "CTX"
    case git = "GIT"
    case subagent = "AGENT"
    case artifact = "ART"
    case mcpResource = "MCP"
}

// MARK: - Целевая сущность меншена

/// Типизированная доменная цель привязки меншена к объекту одного из 7 контуров.
package enum AtMentionTarget: Codable, Sendable, Equatable, Hashable {
    case workspaceFile(relativePath: String)
    case workspaceDirectory(relativePath: String)
    case astSymbol(relativeFilePath: String, symbolName: String, kindRawValue: String, line: Int)
    case contextNode(nodeID: String, relativeFilePath: String)
    case gitWorkingDiff
    case gitCommit(shortSHA: String, fullSHA: String, subject: String)
    case subagent(actorTag: AgentActorTag, roleSlug: String, displayName: String, allowsFilesystemWrite: Bool)
    case sessionArtifact(runtimeIdentityKey: String, fileName: String, kind: AgentArtifactKind, artifactFilePath: String?)
    case mcpResource(serverID: String, serverName: String, uri: String, name: String, mimeType: String?)

    /// Детерминированный канонический строковый ключ цели для дедупликации чипов.
    package var canonicalTargetKey: String {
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
    package var defaultBadgeKind: AtMentionBadgeKind {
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

// MARK: - Дескриптор кандидата палитры автодополнения

/// Описание элемента палитры быстрого выбора `@`-меншенов в композере.
package struct AtMentionCandidateDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let category: AtMentionCategoryKind
    package let badge: AtMentionBadgeKind
    package let insertionToken: String
    package let title: String
    package let subtitle: String?
    package let target: AtMentionTarget
    package let isPrioritySessionItem: Bool

    package var displayTokenWithAt: String {
        "\(AtMentionTokens.leadingAt)\(insertionToken)"
    }

    package init(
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

// MARK: - Компактный паспорт привязанного меншена

/// Иммутабельный паспорт выбранного `@`-меншена для чипов композера и сообщений чата.
package struct AtMentionAttachment: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let badge: AtMentionBadgeKind
    package let insertionToken: String
    package let displayTitle: String
    package let subtitle: String?
    package let target: AtMentionTarget
    package let revealableFilePath: String?

    package var displayTokenWithAt: String {
        "\(AtMentionTokens.leadingAt)\(insertionToken)"
    }

    package init(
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

    package init(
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

// MARK: - Модели резолвинга прогрессивного контекста

/// Режим внедрения полезной нагрузки меншена в `<mentioned_context>`.
package enum AtMentionInjectionMode: String, Codable, Sendable, Equatable, Hashable {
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

/// Предупреждение безопасности при валидации или чтении целевого меншена.
package enum AtMentionSecurityWarningKind: Codable, Sendable, Equatable, Hashable {
    case symlinkEscapeRejected(path: String)
    case protectedPathBlocked(path: String)
    case nonexistentTarget(token: String)
    case readFailed(path: String, reason: String)
    case tokenBudgetExceeded(token: String, estimatedTokens: Int)
}

/// Запись предварительно прогретого Read Cache.
package struct PreloadedReadCacheEntry: Codable, Sendable, Equatable, Hashable {
    package let toolName: String
    package let targetKey: String
    package let outputContent: String
    package let sha256Hex: String

    package init(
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

/// Разрешённый элемент контекста меншена с готовым XML-представлением.
package struct ResolvedAtMentionItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let attachment: AtMentionAttachment
    package let injectionMode: AtMentionInjectionMode
    package let renderedXML: String
    package let estimatedTokens: Int
    package let seededCacheKey: String?

    package init(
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

/// Итоговый результат резолвинга всех меншенов запроса для отправки в когнитивный пайплайн.
package struct AtMentionResolutionOutcome: Sendable, Equatable {
    package let renderedMentionedContextXML: String?
    package let resolvedAttachments: [AtMentionAttachment]
    package let delegatedSubagentSpecs: [AtMentionTarget]
    package let warnings: [AtMentionSecurityWarningKind]
    package let preloadedReadCacheEntries: [PreloadedReadCacheEntry]

    package init(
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

    package static let empty = AtMentionResolutionOutcome()
}
