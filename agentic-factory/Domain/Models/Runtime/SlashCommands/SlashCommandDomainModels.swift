//
//  SlashCommandDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime/SlashCommands
//  Чистые доменные модели и синтаксические токены подсистемы Slash-команд (`SystemHarness` `[SYS]` + открытый стандарт AAIF `SKILL.md` `[SKILL]`): дескрипторы палитры, липкий режим `Sticky Read-Only`, конверты интерактивного интервью `/grill-me`, черновика `/learn` и чекпоинта сжатия `/compact` (SDD AC-1..AC-11 / Clean Architecture / SOLID / DRY / Sendable / Zero Magic)
//

import Foundation

// MARK: - Непереводимые синтаксические и протокольные токены Slash-команд (Single Source of Truth / Zero Magic)

/// Централизованный реестр непереводимых маркеров, XML-конвертов и лимитов подсистемы `/` команд (`AC-1 .. AC-11`).
nonisolated public enum SlashCommandTokens: Sendable {
    public static let leadingSlash = "/"
    public static let leadingSlashCharacter: Character = "/"
    public static let spaceSeparator = " "
    public static let spaceCharacter: Character = " "
    public static let dashSeparator = "-"
    public static let dashCharacter: Character = "-"
    public static let underscoreCharacter: Character = "_"
    public static let backtickCharacter: Character = "`"
    public static let argumentsPlaceholder = "$ARGUMENTS"

    public static let systemBadgeCode = "SYS"
    public static let skillBadgeCode = "SKILL"
    public static let systemIDPrefix = "sys:slash:"
    public static let skillIDPrefix = "skill:slash:"

    public static let directiveTagName = "slash_command_directive"
    public static let directiveCloseTag = "</slash_command_directive>"
    public static let directiveSourceSystem = "system"
    public static let directiveSourceSkill = "skill"
    public static let directiveReadOnlyTrue = "true"
    public static let directiveReadOnlyFalse = "false"

    public static let grillQuestionOpenTag = "<grill_me_question>"
    public static let grillQuestionCloseTag = "</grill_me_question>"

    public static let learnProposalOpenTag = "<harness_learn_proposal>"
    public static let learnProposalCloseTag = "</harness_learn_proposal>"

    public static let processStepPrefix = "slash_command:"
    public static let processStepPlan = "slash_command:plan"
    public static let processStepGrillMe = "slash_command:grill-me"
    public static let processStepGoal = "slash_command:goal"
    public static let processStepCompact = "slash_command:compact"
    public static let processStepLearn = "slash_command:learn"
    public static let processStepReadOnlyGate = "slash_command:read-only-gate"

    public static let defaultStandardIterationMultiplier: Int = 1
    public static let defaultGoalIterationMultiplier: Int = 3
    public static let fallbackOptionIDPrefix = "opt_"
    public static let fallbackSlug = "learned-item"
    public static let compactedSummaryUserHeader = "[Compacted Session Context Summary]\n\n"
    public static let compactedSummaryAgentAck = "Understood. Continuing from the compacted session context summary."

    private static let allowedSlugScalars = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-"
    )

    /// Нормализует произвольное имя навыка или команды в валидный kebab-case slug (`[a-z0-9-]`, без двойных и краевых дефисов — `100% DRY`).
    public static func sanitizeSlug(_ rawValue: String) -> String {
        let lowercased = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        var buffer = ""
        var previousWasDash = false

        for scalar in lowercased.unicodeScalars {
            if allowedSlugScalars.contains(scalar), scalar != "-" {
                buffer.unicodeScalars.append(scalar)
                previousWasDash = false
            } else if !buffer.isEmpty && !previousWasDash {
                buffer.append(dashSeparator)
                previousWasDash = true
            }
        }

        let trimmed = buffer.trimmingCharacters(in: CharacterSet(charactersIn: dashSeparator))
        return trimmed.isEmpty ? fallbackSlug : trimmed
    }

    /// Собирает канонический открывающий XML-тег хвостовой директивы `<slash_command_directive ...>` (`AC-4`).
    public static func makeDirectiveOpenTag(
        slug: String,
        sourceAttribute: String,
        lifecycleAttribute: String,
        isReadOnly: Bool
    ) -> String {
        let readOnlyText = isReadOnly ? directiveReadOnlyTrue : directiveReadOnlyFalse
        return "<\(directiveTagName) name=\"\(slug)\" source=\"\(sourceAttribute)\" lifecycle=\"\(lifecycleAttribute)\" read_only=\"\(readOnlyText)\">"
    }

    /// Проверяет, допустим ли символ внутри поискового запроса автодополнения `/` (отсекает вложенные пути `/Users/foo`, URL и пунктуацию).
    public static func isValidAutocompleteQueryCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == dashCharacter || character == underscoreCharacter
    }

    /// Находит активный токен `/запрос` перед текущей позицией курсора в начале текста или после пробела/переноса строки (`100% DRY`).
    public static func activeAutocompleteMatch(
        in text: String,
        caretUTF16Offset: Int? = nil
    ) -> ActiveSlashAutocompleteMatch? {
        guard !text.isEmpty else {
            return nil
        }
        let caretIndex = resolveCharacterBoundaryIndex(in: text, caretUTF16Offset: caretUTF16Offset)

        // Не открываем палитру внутри инлайн- или блочного кода (`...`)
        var backtickCount = 0
        for character in text[..<caretIndex] where character == backtickCharacter {
            backtickCount += 1
        }
        guard backtickCount.isMultiple(of: 2) else {
            return nil
        }

        // Ищем начало текущего слова слева от курсора до начала текста или первого пробела/переноса строки
        var wordStart = caretIndex
        while wordStart > text.startIndex {
            let previousIndex = text.index(before: wordStart)
            let previousChar = text[previousIndex]
            if previousChar.isWhitespace || previousChar.isNewline {
                break
            }
            wordStart = previousIndex
        }

        // Токен обязан начинаться с `/` (в самом начале сообщения или сразу после пробельного разделителя)
        guard wordStart < caretIndex, text[wordStart] == leadingSlashCharacter else {
            return nil
        }

        // Расширяем правую границу слова до следующего пробела/переноса строки на случай правки внутри слова
        var wordEnd = caretIndex
        while wordEnd < text.endIndex {
            let currentChar = text[wordEnd]
            if currentChar.isWhitespace || currentChar.isNewline {
                break
            }
            wordEnd = text.index(after: wordEnd)
        }

        let afterSlashStart = text.index(after: wordStart)
        let fullAfterSlash = text[afterSlashStart..<wordEnd]
        guard fullAfterSlash.allSatisfy(isValidAutocompleteQueryCharacter) else {
            return nil
        }

        let querySlice = text[afterSlashStart..<caretIndex]
        let slashUTF16Location = wordStart.utf16Offset(in: text)
        return ActiveSlashAutocompleteMatch(
            tokenRange: wordStart..<wordEnd,
            query: String(querySlice),
            slashUTF16Location: slashUTF16Location
        )
    }

    private static func resolveCharacterBoundaryIndex(in text: String, caretUTF16Offset: Int?) -> String.Index {
        guard let rawOffset = caretUTF16Offset else {
            return text.endIndex
        }
        let utf16View = text.utf16
        let clampedOffset = min(max(0, rawOffset), utf16View.count)
        let utf16Index = utf16View.index(utf16View.startIndex, offsetBy: clampedOffset)
        if let exactIndex = utf16Index.samePosition(in: text) {
            return exactIndex
        }
        if utf16Index > utf16View.startIndex {
            let previousUTF16 = utf16View.index(before: utf16Index)
            if let alignedIndex = previousUTF16.samePosition(in: text) {
                return alignedIndex
            }
        }
        return text.endIndex
    }
}

/// Результат поиска активного токена `/запрос` относительно текущей позиции каретки в композере (`AC-3`).
nonisolated public struct ActiveSlashAutocompleteMatch: Sendable, Equatable {
    /// Диапазон всего слова от `/` до правой границы токена (для точечной замены при выборе команды).
    public let tokenRange: Range<String.Index>
    /// Поисковый префикс от `/` до курсора.
    public let query: String
    /// Смещение символа `/` в UTF-16 кодовых единицах `NSTextView`.
    public let slashUTF16Location: Int

    public init(
        tokenRange: Range<String.Index>,
        query: String,
        slashUTF16Location: Int
    ) {
        self.tokenRange = tokenRange
        self.query = query
        self.slashUTF16Location = slashUTF16Location
    }
}

// MARK: - Политика вызова навыка по стандарту AAIF agentskills.io (AC-2)

/// Метаданные вызова пакета `SKILL.md` из его YAML frontmatter (`user-invocable`, `disable-model-invocation`, `argument-hint` — `AC-2`).
/// Выделены в отдельную структуру для расширения `HarnessEntityDescriptor` по принципу `OCP` без ломки паттерн-матчинга `.skill(...)`.
nonisolated public struct AAIFSkillInvocationPolicy: Codable, Sendable, Equatable, Hashable {
    public static let standard = AAIFSkillInvocationPolicy()

    /// Разрешён ли прямой вызов навыка пользователем через меню `/<skill-slug>` (`user-invocable`, по умолчанию `true`).
    public let isUserInvocable: Bool
    /// Запрещено ли автоматическое подмешивание навыка в `<available_skills>` системного промпта (`disable-model-invocation`, по умолчанию `false`).
    public let isModelInvocationDisabled: Bool
    /// Опциональная подсказка аргументов для палитры автодополнения `/` (`argument-hint`, например `"[target-module]"`).
    public let argumentHint: String?

    public init(
        isUserInvocable: Bool = true,
        isModelInvocationDisabled: Bool = false,
        argumentHint: String? = nil
    ) {
        self.isUserInvocable = isUserInvocable
        self.isModelInvocationDisabled = isModelInvocationDisabled
        self.argumentHint = argumentHint?.trimmedNonEmpty
    }
}

// MARK: - Типы и жизненный цикл встроенных и пользовательских Slash-команд (AC-1, AC-4, AC-5)

/// Канонический перечень 5 встроенных инженерных команд ядра `SystemHarness` (`[SYS]` — `AC-1`).
nonisolated public enum BuiltInSlashCommandKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case plan = "plan"
    case grillMe = "grill-me"
    case goal = "goal"
    case compact = "compact"
    case learn = "learn"

    public var id: String { rawValue }

    /// Строка вызова команды с ведущим слэшем (`"/plan"`, `"/grill-me"` и т.д.).
    public var displayCommandText: String {
        "\(SlashCommandTokens.leadingSlash)\(rawValue)"
    }

    /// Канонический идентификатор шага процесса для визуализации в `AgentProcessVisualMap`.
    public var processStepIdentifier: String {
        "\(SlashCommandTokens.processStepPrefix)\(rawValue)"
    }
}

/// Источник происхождения Slash-команды: встроенное ядро `SystemHarness` (`[SYS]`) или обнаруженный пакет `SKILL.md` (`[SKILL]`).
nonisolated public enum SlashCommandSourceKind: Codable, Sendable, Equatable, Hashable {
    case systemHarness(BuiltInSlashCommandKind)
    case skill(skillEntityID: String, scope: HarnessScope, canonicalFilePath: String)

    /// Короткий код бейджа для строки в палитре `/` (`"SYS"` или `"SKILL"` — `AC-1, AC-2`).
    public var badgeCode: String {
        switch self {
        case .systemHarness:
            return SlashCommandTokens.systemBadgeCode
        case .skill:
            return SlashCommandTokens.skillBadgeCode
        }
    }

    /// Значение атрибута `source="..."` в XML-конверте `<slash_command_directive>` (`AC-4`).
    public var wireAttributeValue: String {
        switch self {
        case .systemHarness:
            return SlashCommandTokens.directiveSourceSystem
        case .skill:
            return SlashCommandTokens.directiveSourceSkill
        }
    }

    public var isSystemHarness: Bool {
        if case .systemHarness = self { return true }
        return false
    }

    public var builtInKind: BuiltInSlashCommandKind? {
        if case let .systemHarness(kind) = self { return kind }
        return nil
    }
}

/// Механика исполнения Slash-команды внутри рантайма (`AC-4, AC-10`).
nonisolated public enum SlashCommandExecutionStyle: String, Codable, Sendable, Equatable, Hashable {
    /// Прямое сервисное действие ядра сессии без обычного ReAct-хода (`/compact`).
    case kernelAction = "kernel_action"
    /// Инженерная директива рабочего процесса, инжектируемая в хвост промпта пользователя (`/plan`, `/grill-me`, `/goal`, `/learn`, `/<skill>`).
    case workflowDirective = "workflow_directive"
}

/// Режим удержания политики команды между ходами диалога (`AC-5`).
nonisolated public enum SlashCommandLifecycleMode: String, Codable, Sendable, Equatable, Hashable {
    /// Одноразовая директива на один ход (`/goal`, `/learn`, `/compact`, `/<skill>`).
    case oneShot = "one_shot"
    /// Липкий режим `Read-Only` с блокировкой модифицирующих инструментов до явного выхода (`/plan`, `/grill-me`).
    case stickyReadOnly = "sticky_read_only"
}

/// Унифицированный паспорт Slash-команды для палитры автодополнения `/`, парсера ввода и гейта рантайма (`AC-1 .. AC-8`).
nonisolated public struct SlashCommandDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let slug: String
    public let title: String
    public let source: SlashCommandSourceKind
    public let symbolName: String
    public let summary: String
    public let argumentHint: String?
    public let executionStyle: SlashCommandExecutionStyle
    public let lifecycleMode: SlashCommandLifecycleMode
    public let blocksMutatingTools: Bool
    public let iterationMultiplier: Int

    public init(
        id: String,
        slug: String,
        title: String,
        source: SlashCommandSourceKind,
        symbolName: String,
        summary: String,
        argumentHint: String? = nil,
        executionStyle: SlashCommandExecutionStyle,
        lifecycleMode: SlashCommandLifecycleMode = .oneShot,
        blocksMutatingTools: Bool = false,
        iterationMultiplier: Int = SlashCommandTokens.defaultStandardIterationMultiplier
    ) {
        self.id = id
        self.slug = SlashCommandTokens.sanitizeSlug(slug)
        self.title = title
        self.source = source
        self.symbolName = symbolName
        self.summary = summary
        self.argumentHint = argumentHint?.trimmedNonEmpty
        self.executionStyle = executionStyle
        self.lifecycleMode = lifecycleMode
        self.blocksMutatingTools = blocksMutatingTools
        self.iterationMultiplier = max(SlashCommandTokens.defaultStandardIterationMultiplier, iterationMultiplier)
    }

    /// Отображаемая команда с ведущим слэшем (`"/plan"`, `"/grill-me"`, `"/swiftui"`).
    public var displayCommand: String {
        "\(SlashCommandTokens.leadingSlash)\(slug)"
    }
}

// MARK: - Состояние липкого режима сессии и распарсенного вызова (AC-3, AC-4, AC-5)

/// Персистентное состояние активного липкого режима (`Sticky Read-Only`), удерживаемого для конкретного агента в сессии (`AC-5`).
nonisolated public struct SessionStickySlashMode: Codable, Sendable, Equatable, Hashable {
    public let commandKind: BuiltInSlashCommandKind
    public let slug: String
    public let activatedAtTurnMessageID: UUID?
    public let blocksMutatingTools: Bool

    public init(
        commandKind: BuiltInSlashCommandKind,
        slug: String? = nil,
        activatedAtTurnMessageID: UUID? = nil,
        blocksMutatingTools: Bool = true
    ) {
        self.commandKind = commandKind
        self.slug = slug ?? commandKind.rawValue
        self.activatedAtTurnMessageID = activatedAtTurnMessageID
        self.blocksMutatingTools = blocksMutatingTools
    }
}

/// Результат детерминированного разбора пользовательского ввода на наличие ведущей `/команды` и/или активного липкого режима (`AC-3, AC-4`).
nonisolated public struct ParsedSlashCommandInvocation: Sendable, Equatable {
    /// Распознанный дескриптор явно вызванной в этом ходе `/команды` (`nil`, если пользователь написал обычный ответ при активном `stickyMode`).
    public let explicitDescriptor: SlashCommandDescriptor?
    /// Чистый текст аргументов после `/slug` (или весь промпт, если явной `/команды` не было).
    public let rawArguments: String
    /// Видимый пользователю текст сообщения для сохранения в `ConversationMessage` без служебного XML (`AC-4`).
    public let visibleUserPrompt: String
    /// Текст пользовательского запроса для LLM до приклеивания хвостового `<slash_command_directive>`.
    public let outboundUserMessageBody: String
    /// Готовый хвостовой XML-конверт `<slash_command_directive>...</slash_command_directive>` (`nil` для `/compact` или обычного хода без режима).
    public let renderedDirectiveXML: String?
    /// Итоговый флаг блокировки мутирующих инструментов на текущий ход (`explicit` или унаследованный `stickyMode` — `AC-5`).
    public let blocksMutatingToolsInTurn: Bool
    /// Итоговый множитель лимита шагов `ReAct` / `Graph` на текущий ход (`AC-8`).
    public let effectiveIterationMultiplier: Int

    public init(
        explicitDescriptor: SlashCommandDescriptor?,
        rawArguments: String,
        visibleUserPrompt: String,
        outboundUserMessageBody: String,
        renderedDirectiveXML: String?,
        blocksMutatingToolsInTurn: Bool,
        effectiveIterationMultiplier: Int = SlashCommandTokens.defaultStandardIterationMultiplier
    ) {
        self.explicitDescriptor = explicitDescriptor
        self.rawArguments = rawArguments
        self.visibleUserPrompt = visibleUserPrompt
        self.outboundUserMessageBody = outboundUserMessageBody
        self.renderedDirectiveXML = renderedDirectiveXML
        self.blocksMutatingToolsInTurn = blocksMutatingToolsInTurn
        self.effectiveIterationMultiplier = max(
            SlashCommandTokens.defaultStandardIterationMultiplier,
            effectiveIterationMultiplier
        )
    }
}

// MARK: - Интерактивная карточка вопроса /grill-me (AC-6)

/// Вариант ответа внутри интерактивной карточки вопроса `/grill-me` (`AC-6`).
nonisolated public struct InteractiveGrillOption: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let description: String?
    public let isRecommended: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case isRecommended
    }

    public init(
        id: String,
        title: String,
        description: String? = nil,
        isRecommended: Bool = false
    ) {
        self.id = id
        self.title = title
        self.description = description?.trimmedNonEmpty
        self.isRecommended = isRecommended
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedTitle = try container.decode(String.self, forKey: .title)
        let decodedID = try container.decodeIfPresent(String.self, forKey: .id)?.trimmedNonEmpty
            ?? "\(SlashCommandTokens.fallbackOptionIDPrefix)\(SlashCommandTokens.sanitizeSlug(decodedTitle))"
        self.id = decodedID
        self.title = decodedTitle
        self.description = try container.decodeIfPresent(String.self, forKey: .description)?.trimmedNonEmpty
        self.isRecommended = try container.decodeIfPresent(Bool.self, forKey: .isRecommended) ?? false
    }
}

/// Структурированная модель вопроса `/grill-me`, извлекаемая из `<grill_me_question>` для рендера кликабельных карточек в `AgentOutput` (`AC-6`).
nonisolated public struct InteractiveGrillQuestionPayload: Codable, Sendable, Equatable, Hashable {
    public let question: String
    public let options: [InteractiveGrillOption]
    public var selectedOptionID: String?

    public init(
        question: String,
        options: [InteractiveGrillOption],
        selectedOptionID: String? = nil
    ) {
        self.question = question
        self.options = options
        self.selectedOptionID = selectedOptionID
    }
}

// MARK: - Черновик сохранения навыка или правила /learn (Zero-Trust Host Persistence — AC-9)

/// Тип артефакта харнеса, предлагаемого командой `/learn` к сохранению (`SKILL.md` или `Rule .md` — `AC-9`).
nonisolated public enum HarnessLearnArtifactKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case skill = "skill"
    case rule = "rule"
}

/// Декодированный черновик `<harness_learn_proposal>`, отображаемый в неблокирующем баннере подтверждения хоста (`AC-9`).
nonisolated public struct HarnessLearnProposal: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let kind: HarnessLearnArtifactKind
    public var suggestedSlug: String
    public let title: String
    public let summary: String
    public var recommendedScope: HarnessScope
    public let markdownContent: String

    private enum CodingKeys: String, CodingKey {
        case id
        case kind
        case suggestedSlug
        case title
        case summary
        case recommendedScope
        case markdownContent
    }

    public init(
        id: UUID = UUID(),
        kind: HarnessLearnArtifactKind,
        suggestedSlug: String,
        title: String,
        summary: String,
        recommendedScope: HarnessScope = .local,
        markdownContent: String
    ) {
        self.id = id
        self.kind = kind
        self.suggestedSlug = SlashCommandTokens.sanitizeSlug(suggestedSlug)
        self.title = title
        self.summary = summary
        self.recommendedScope = recommendedScope
        self.markdownContent = markdownContent
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.kind = try container.decodeIfPresent(HarnessLearnArtifactKind.self, forKey: .kind) ?? .skill
        let rawTitle = try container.decode(String.self, forKey: .title)
        let rawSlug = try container.decodeIfPresent(String.self, forKey: .suggestedSlug) ?? rawTitle
        self.suggestedSlug = SlashCommandTokens.sanitizeSlug(rawSlug)
        self.title = rawTitle
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        self.recommendedScope = try container.decodeIfPresent(HarnessScope.self, forKey: .recommendedScope) ?? .local
        self.markdownContent = try container.decode(String.self, forKey: .markdownContent)
    }
}

// MARK: - Метаданные семантического чекпоинта сжатия истории /compact (AC-10)

/// Сериализуемый паспорт события `.contextCompacted` в `events-<agentCode>.jsonl` и разделителя в `AgentOutput` (`AC-10`).
nonisolated public struct ContextCompactionSummaryMetadata: Codable, Sendable, Equatable, Hashable {
    public let summaryMarkdown: String
    public let focusInstruction: String?
    public let estimatedTokensBefore: Int
    public let estimatedTokensAfter: Int
    public let compactedTurnCount: Int

    public init(
        summaryMarkdown: String,
        focusInstruction: String? = nil,
        estimatedTokensBefore: Int,
        estimatedTokensAfter: Int,
        compactedTurnCount: Int
    ) {
        self.summaryMarkdown = summaryMarkdown
        self.focusInstruction = focusInstruction?.trimmedNonEmpty
        self.estimatedTokensBefore = max(0, estimatedTokensBefore)
        self.estimatedTokensAfter = max(0, estimatedTokensAfter)
        self.compactedTurnCount = max(0, compactedTurnCount)
    }
}
