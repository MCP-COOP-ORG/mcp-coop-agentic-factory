// ABOUTME: Domain/Entities/SlashCommandDescriptor.swift
// ROLE: Дескрипторы палитры слэш-команд, синтаксические токены и политика вызова AAIF agentskills.io.
// BOUNDARIES: Запрещены интерактивные UI-виджеты и сетевой парсинг промптов.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

// MARK: - Токены Slash-команд

/// Централизованный реестр непереводимых маркеров, XML-конвертов и лимитов подсистемы `/` команд.
package enum SlashCommandTokens: Sendable {
    package static let leadingSlash = "/"
    package static let leadingSlashCharacter: Character = "/"
    package static let spaceSeparator = " "
    package static let spaceCharacter: Character = " "
    package static let dashSeparator = "-"
    package static let dashCharacter: Character = "-"
    package static let underscoreCharacter: Character = "_"
    package static let backtickCharacter: Character = "`"
    package static let argumentsPlaceholder = "$ARGUMENTS"

    package static let systemBadgeCode = "SYS"
    package static let skillBadgeCode = "SKILL"
    package static let systemIDPrefix = "sys:slash:"
    package static let skillIDPrefix = "skill:slash:"

    package static let directiveTagName = "slash_command_directive"
    package static let directiveCloseTag = "</slash_command_directive>"
    package static let directiveSourceSystem = "system"
    package static let directiveSourceSkill = "skill"
    package static let directiveReadOnlyTrue = "true"
    package static let directiveReadOnlyFalse = "false"

    package static let grillQuestionOpenTag = "<grill_me_question>"
    package static let grillQuestionCloseTag = "</grill_me_question>"

    package static let learnProposalOpenTag = "<harness_learn_proposal>"
    package static let learnProposalCloseTag = "</harness_learn_proposal>"

    package static let processStepPrefix = "slash_command:"
    package static let processStepPlan = "slash_command:plan"
    package static let processStepGrillMe = "slash_command:grill-me"
    package static let processStepGoal = "slash_command:goal"
    package static let processStepCompact = "slash_command:compact"
    package static let processStepLearn = "slash_command:learn"
    package static let processStepReadOnlyGate = "slash_command:read-only-gate"

    package static let defaultStandardIterationMultiplier: Int = 1
    package static let defaultGoalIterationMultiplier: Int = 3
    package static let fallbackOptionIDPrefix = "opt_"
    package static let fallbackSlug = "learned-item"
    package static let compactedSummaryUserHeader = "[Compacted Session Context Summary]\n\n"
    package static let compactedSummaryAgentAck = "Understood. Continuing from the compacted session context summary."

    private static let allowedSlugScalars = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-"
    )

    /// Нормализует произвольное имя навыка или команды в валидный kebab-case slug (`[a-z0-9-]`).
    package static func sanitizeSlug(_ rawValue: String) -> String {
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

    /// Собирает канонический открывающий XML-тег хвостовой директивы `<slash_command_directive ...>`.
    package static func makeDirectiveOpenTag(
        slug: String,
        sourceAttribute: String,
        lifecycleAttribute: String,
        isReadOnly: Bool
    ) -> String {
        let readOnlyText = isReadOnly ? directiveReadOnlyTrue : directiveReadOnlyFalse
        return "<\(directiveTagName) name=\"\(slug)\" source=\"\(sourceAttribute)\" lifecycle=\"\(lifecycleAttribute)\" read_only=\"\(readOnlyText)\">"
    }

    /// Проверяет, допустим ли символ внутри поискового запроса автодополнения `/`.
    package static func isValidAutocompleteQueryCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == dashCharacter || character == underscoreCharacter
    }

    /// Находит активный токен `/запрос` перед текущей позицией курсора.
    package static func activeAutocompleteMatch(
        in text: String,
        caretUTF16Offset: Int? = nil
    ) -> ActiveSlashAutocompleteMatch? {
        guard let match = ComposerTriggerScanner.activeMatch(
            in: text,
            caretUTF16Offset: caretUTF16Offset,
            triggerCharacter: leadingSlashCharacter,
            isValidQueryCharacter: isValidAutocompleteQueryCharacter
        ) else {
            return nil
        }
        return ActiveSlashAutocompleteMatch(
            tokenRange: match.tokenRange,
            query: match.query,
            slashUTF16Location: match.triggerUTF16Location
        )
    }

    /// Безопасно сопоставляет UTF-16 смещение каретки с границей символа.
    package static func resolveCharacterBoundaryIndex(in text: String, caretUTF16Offset: Int?) -> String.Index {
        ComposerTriggerScanner.resolveCharacterBoundaryIndex(in: text, caretUTF16Offset: caretUTF16Offset)
    }
}

// MARK: - Активный токен автодополнения

/// Результат поиска активного токена `/запрос` относительно текущей позиции каретки в композере.
package struct ActiveSlashAutocompleteMatch: Sendable, Equatable {
    package let tokenRange: Range<String.Index>
    package let query: String
    package let slashUTF16Location: Int

    package init(
        tokenRange: Range<String.Index>,
        query: String,
        slashUTF16Location: Int
    ) {
        self.tokenRange = tokenRange
        self.query = query
        self.slashUTF16Location = slashUTF16Location
    }
}

// MARK: - Политика вызова навыка по стандарту AAIF agentskills.io

/// Метаданные вызова пакета `SKILL.md` из его YAML frontmatter.
package struct AAIFSkillInvocationPolicy: Codable, Sendable, Equatable, Hashable {
    package static let standard = AAIFSkillInvocationPolicy()

    package let isUserInvocable: Bool
    package let isModelInvocationDisabled: Bool
    package let argumentHint: String?

    package init(
        isUserInvocable: Bool = true,
        isModelInvocationDisabled: Bool = false,
        argumentHint: String? = nil
    ) {
        self.isUserInvocable = isUserInvocable
        self.isModelInvocationDisabled = isModelInvocationDisabled
        self.argumentHint = argumentHint?.trimmedNonEmpty
    }
}

// MARK: - Типы и жизненный цикл встроенных и пользовательских Slash-команд

/// Канонический перечень 5 встроенных инженерных команд ядра `SystemHarness` (`[SYS]`).
package enum BuiltInSlashCommandKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case plan = "plan"
    case grillMe = "grill-me"
    case goal = "goal"
    case compact = "compact"
    case learn = "learn"

    package var id: String { rawValue }

    /// Строка вызова команды с ведущим слэшем.
    package var displayCommandText: String {
        "\(SlashCommandTokens.leadingSlash)\(rawValue)"
    }

    /// Канонический идентификатор шага процесса для визуализации в карте шагов.
    package var processStepIdentifier: String {
        "\(SlashCommandTokens.processStepPrefix)\(rawValue)"
    }
}

/// Источник происхождения Slash-команды: ядро `SystemHarness` (`[SYS]`) или пакет `SKILL.md` (`[SKILL]`).
package enum SlashCommandSourceKind: Codable, Sendable, Equatable, Hashable {
    case systemHarness(BuiltInSlashCommandKind)
    case skill(skillEntityID: String, scope: HarnessScope, canonicalFilePath: String)

    /// Короткий код бейджа для палитры `/`.
    package var badgeCode: String {
        switch self {
        case .systemHarness:
            return SlashCommandTokens.systemBadgeCode
        case .skill:
            return SlashCommandTokens.skillBadgeCode
        }
    }

    /// Значение атрибута `source="..."` в XML-конверте `<slash_command_directive>`.
    package var wireAttributeValue: String {
        switch self {
        case .systemHarness:
            return SlashCommandTokens.directiveSourceSystem
        case .skill:
            return SlashCommandTokens.directiveSourceSkill
        }
    }

    package var isSystemHarness: Bool {
        if case .systemHarness = self { return true }
        return false
    }

    package var builtInKind: BuiltInSlashCommandKind? {
        if case let .systemHarness(kind) = self { return kind }
        return nil
    }
}

/// Механика исполнения Slash-команды внутри рантайма.
package enum SlashCommandExecutionStyle: String, Codable, Sendable, Equatable, Hashable {
    /// Прямое сервисное действие ядра сессии без обычного ReAct-хода (`/compact`).
    case kernelAction = "kernel_action"
    /// Инженерная директива рабочего процесса в хвост промпта пользователя.
    case workflowDirective = "workflow_directive"
}

/// Режим удержания политики команды между ходами диалога.
package enum SlashCommandLifecycleMode: String, Codable, Sendable, Equatable, Hashable {
    /// Одноразовая директива на один ход.
    case oneShot = "one_shot"
    /// Липкий режим Read-Only с блокировкой модифицирующих инструментов.
    case stickyReadOnly = "sticky_read_only"
}

/// Унифицированный паспорт Slash-команды для палитры автодополнения и гейта рантайма.
package struct SlashCommandDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let slug: String
    package let title: String
    package let source: SlashCommandSourceKind
    package let symbolName: String
    package let summary: String
    package let argumentHint: String?
    package let executionStyle: SlashCommandExecutionStyle
    package let lifecycleMode: SlashCommandLifecycleMode
    package let blocksMutatingTools: Bool
    package let iterationMultiplier: Int

    package init(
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

    /// Отображаемая команда с ведущим слэшем.
    package var displayCommand: String {
        "\(SlashCommandTokens.leadingSlash)\(slug)"
    }
}

/// Результат детерминированного разбора пользовательского ввода на наличие ведущей `/команды`.
package struct ParsedSlashCommandInvocation: Sendable, Equatable {
    package let explicitDescriptor: SlashCommandDescriptor?
    package let rawArguments: String
    package let visibleUserPrompt: String
    package let outboundUserMessageBody: String
    package let renderedDirectiveXML: String?
    package let blocksMutatingToolsInTurn: Bool
    package let effectiveIterationMultiplier: Int

    package init(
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
