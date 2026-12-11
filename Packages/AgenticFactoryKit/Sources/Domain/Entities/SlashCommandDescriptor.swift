// ABOUTME: Domain/Entities/SlashCommandDescriptor.swift
// ROLE: Дескрипторы палитры слэш-команд, синтаксические токены и политика вызова AAIF agentskills.io.
// BOUNDARIES: Запрещены интерактивные UI-виджеты и сетевой парсинг промптов.
// CONTEXT: Реестр команд палитры ввода с метаданными вызова, подсказками параметров и политиками прав.

import Foundation

// MARK: - Токены Slash-команд

/// Централизованный реестр непереводимых маркеров, XML-конвертов и лимитов подсистемы `/` команд.
package enum SlashCommandTokens: Sendable {
    package static let leadingSlash = "/"
    package static let leadingSlashCharacter: Character = "/"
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
            } else if !buffer.isEmpty, !previousWasDash {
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

    /// Извлекает явную `/команду` и оставшиеся аргументы из пользовательского промпта.
    package static func extractExplicitCommand(
        from prompt: String,
        catalog: [SlashCommandDescriptor],
        leadingOnly: Bool = false
    ) -> (descriptor: SlashCommandDescriptor, remainingArguments: String)? {
        guard !prompt.isEmpty, !catalog.isEmpty else {
            return nil
        }
        if leadingOnly {
            return extractLeadingExplicitCommand(from: prompt, catalog: catalog)
        }
        return extractInlineExplicitCommand(from: prompt, catalog: catalog)
    }

    private static func extractLeadingExplicitCommand(
        from prompt: String,
        catalog: [SlashCommandDescriptor]
    ) -> (descriptor: SlashCommandDescriptor, remainingArguments: String)? {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(leadingSlash) else {
            return nil
        }
        let afterSlash = trimmed.index(after: trimmed.startIndex)
        let tokenEnd = trimmed[afterSlash...].firstIndex(where: { $0.isWhitespace || $0.isNewline })
            ?? trimmed.endIndex
        let candidateSlug = String(trimmed[afterSlash ..< tokenEnd])
        guard !candidateSlug.isEmpty,
              candidateSlug.allSatisfy(isValidAutocompleteQueryCharacter),
              let matched = catalog.first(where: { descriptor in
                  descriptor.slug.caseInsensitiveCompare(candidateSlug) == .orderedSame
              }) else {
            return nil
        }
        let remainingArguments = trimmed[tokenEnd...].trimmingCharacters(in: .whitespacesAndNewlines)
        return (matched, remainingArguments)
    }

    private static func extractInlineExplicitCommand(
        from prompt: String,
        catalog: [SlashCommandDescriptor]
    ) -> (descriptor: SlashCommandDescriptor, remainingArguments: String)? {
        var isInsideBackticks = false
        var index = prompt.startIndex

        while index < prompt.endIndex {
            let currentChar = prompt[index]
            if currentChar == backtickCharacter {
                isInsideBackticks.toggle()
                index = prompt.index(after: index)
                continue
            }

            if !isInsideBackticks,
               currentChar == leadingSlashCharacter,
               isSlashAtWordBoundary(in: prompt, at: index) {
                let (tokenEnd, matchedResult) = matchSlashToken(in: prompt, slashIndex: index, catalog: catalog)
                if let matchedResult {
                    return matchedResult
                }
                index = tokenEnd
                continue
            }

            index = prompt.index(after: index)
        }

        return nil
    }

    private static func isSlashAtWordBoundary(in prompt: String, at index: String.Index) -> Bool {
        guard index > prompt.startIndex else {
            return true
        }
        let previousChar = prompt[prompt.index(before: index)]
        return previousChar.isWhitespace || previousChar.isNewline
    }

    private static func matchSlashToken(
        in prompt: String,
        slashIndex: String.Index,
        catalog: [SlashCommandDescriptor]
    ) -> (tokenEnd: String.Index, result: (descriptor: SlashCommandDescriptor, remainingArguments: String)?) {
        let afterSlashStart = prompt.index(after: slashIndex)
        var tokenEnd = afterSlashStart
        while tokenEnd < prompt.endIndex {
            let nextChar = prompt[tokenEnd]
            if nextChar.isWhitespace || nextChar.isNewline {
                break
            }
            tokenEnd = prompt.index(after: tokenEnd)
        }

        let candidateSlug = String(prompt[afterSlashStart ..< tokenEnd])
        guard !candidateSlug.isEmpty,
              candidateSlug.allSatisfy(isValidAutocompleteQueryCharacter),
              let matched = catalog.first(where: { descriptor in
                  descriptor.slug.caseInsensitiveCompare(candidateSlug) == .orderedSame
              }) else {
            return (tokenEnd, nil)
        }

        var removalEnd = tokenEnd
        if slashIndex > prompt.startIndex,
           tokenEnd < prompt.endIndex,
           prompt[prompt.index(before: slashIndex)] == spaceCharacter,
           prompt[tokenEnd] == spaceCharacter {
            removalEnd = prompt.index(after: tokenEnd)
        }

        var updatedPrompt = prompt
        updatedPrompt.removeSubrange(slashIndex ..< removalEnd)
        let cleanedArguments = updatedPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return (tokenEnd, (matched, cleanedArguments))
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

/// Канонический перечень 6 встроенных инженерных команд ядра `SystemHarness` (`[SYS]`).
package enum BuiltInSlashCommandKind: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case plan
    case grillMe = "grill-me"
    case goal
    case compact
    case learn
    case race

    package var id: String {
        rawValue
    }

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
            SlashCommandTokens.systemBadgeCode
        case .skill:
            SlashCommandTokens.skillBadgeCode
        }
    }

    /// Значение атрибута `source="..."` в XML-конверте `<slash_command_directive>`.
    package var wireAttributeValue: String {
        switch self {
        case .systemHarness:
            SlashCommandTokens.directiveSourceSystem
        case .skill:
            SlashCommandTokens.directiveSourceSkill
        }
    }

    package var isSystemHarness: Bool {
        if case .systemHarness = self {
            return true
        }
        return false
    }

    package var builtInKind: BuiltInSlashCommandKind? {
        if case let .systemHarness(kind) = self {
            return kind
        }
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
