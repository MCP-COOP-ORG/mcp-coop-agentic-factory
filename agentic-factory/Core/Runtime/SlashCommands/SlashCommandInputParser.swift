//
//  SlashCommandInputParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/SlashCommands
//  Детерминированный парсер пользовательского ввода Slash-команд, шаблонизатор директив $ARGUMENTS и координатор переходов липкого режима Sticky Read-Only (SDD AC-2, AC-3, AC-4, AC-5 / Clean Architecture / DRY / Sendable / Zero Magic)
//

import Foundation

/// Детерминированный парсер ввода пользовательского промпта для обнаружения явных `/команд`,
/// инъекции XML-директив `<slash_command_directive>` и удержания липкого режима `Sticky Read-Only`.
///
/// **Why & How:**
/// В соответствии с Контуром #1 агентского кэширования (`con-runtime-agent-caching`), изменение `pinnedSystemPrompt`
/// или схем `tools` в середине сессии приводит к 100% сбросу серверного KV-кэша.
/// Данный парсер реализует безопасный механизм директив:
/// 1. Распознает команду из объединённого каталога (`[SYS]` + активные `[SKILL]`).
/// 2. Подставляет аргументы `$ARGUMENTS` в Markdown-тело директивы.
/// 3. Формирует хвостовой XML-конверт `<slash_command_directive>` для отправки в хвосте последнего сообщения пользователя,
///    оставляя видимый пользователю текст `ConversationMessage` стерильным.
/// 4. Передает флаг `blocksMutatingToolsInTurn` в `SlashCommandExecutionGate` без мутации wire-схемы инструментов.
nonisolated public struct SlashCommandInputParser: Sendable {

    // MARK: - Приватные синтаксические токены парсера (Zero Magic Strings)

    private enum Tokens {
        static let frontmatterDelimiter = "---"
        static let newlineString = "\n"
        static let carriageReturn = "\r"
    }

    public init() {}

    // MARK: - Публичный интерфейс парсинга ввода

    /// Разбирает сырой текст пользовательского промпта с учётом каталога команд, провайдера шаблонов и активного липкого режима.
    public func parse(
        prompt: String,
        catalog: [SlashCommandDescriptor],
        harnessProvider: any SystemHarnessProviding,
        activeStickyMode: SessionStickySlashMode?
    ) -> ParsedSlashCommandInvocation {
        Self.parse(
            prompt: prompt,
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: activeStickyMode
        )
    }

    /// Статическая реализация разбора пользовательского ввода (`100% DRY` для тестов и раннеров).
    public static func parse(
        prompt: String,
        catalog: [SlashCommandDescriptor],
        harnessProvider: any SystemHarnessProviding,
        activeStickyMode: SessionStickySlashMode?
    ) -> ParsedSlashCommandInvocation {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. Поиск зарегистрированного токена /slug в начале или в любом месте текста вне обратных кавычек (`...`)
        let explicitDescriptor: SlashCommandDescriptor?
        let rawArguments: String

        if let extracted = extractExplicitCommand(from: prompt, catalog: catalog) {
            explicitDescriptor = extracted.descriptor
            rawArguments = extracted.remainingArguments
        } else {
            explicitDescriptor = nil
            rawArguments = trimmedPrompt
        }

        // 2. Формирование исходящего тела сообщения пользователя до приклеивания XML
        let outboundUserMessageBody: String
        if let explicit = explicitDescriptor {
            if !rawArguments.isEmpty {
                outboundUserMessageBody = rawArguments
            } else {
                outboundUserMessageBody = explicit.displayCommand
            }
        } else {
            outboundUserMessageBody = prompt
        }

        // 3. Обработка команд прямого действия ядра (/compact — AC-10)
        if explicitDescriptor?.executionStyle == .kernelAction {
            return ParsedSlashCommandInvocation(
                explicitDescriptor: explicitDescriptor,
                rawArguments: rawArguments,
                visibleUserPrompt: prompt,
                outboundUserMessageBody: outboundUserMessageBody,
                renderedDirectiveXML: nil,
                blocksMutatingToolsInTurn: false,
                effectiveIterationMultiplier: explicitDescriptor?.iterationMultiplier ?? SlashCommandTokens.defaultStandardIterationMultiplier
            )
        }

        // 4. Определение флага блокировки инструментов и множителя итераций (AC-5, AC-8)
        let blocksMutatingToolsInTurn: Bool
        let effectiveMultiplier: Int

        if explicitDescriptor?.source.builtInKind == .goal {
            blocksMutatingToolsInTurn = false
            effectiveMultiplier = explicitDescriptor?.iterationMultiplier ?? SlashCommandTokens.defaultGoalIterationMultiplier
        } else if let explicit = explicitDescriptor {
            blocksMutatingToolsInTurn = explicit.blocksMutatingTools || (activeStickyMode?.blocksMutatingTools ?? false)
            effectiveMultiplier = explicit.iterationMultiplier
        } else {
            blocksMutatingToolsInTurn = activeStickyMode?.blocksMutatingTools ?? false
            effectiveMultiplier = SlashCommandTokens.defaultStandardIterationMultiplier
        }

        // 5. Рендеринг хвостовой XML-директивы <slash_command_directive> (AC-4, AC-5)
        let renderedDirectiveXML: String?
        if let explicit = explicitDescriptor {
            let template = loadDirectiveTemplate(for: explicit, harnessProvider: harnessProvider)
            let interpolated = interpolateArguments(template: template, rawArguments: rawArguments)
            let isReadOnly = blocksMutatingToolsInTurn
            let openTag = SlashCommandTokens.makeDirectiveOpenTag(
                slug: explicit.slug,
                sourceAttribute: explicit.source.wireAttributeValue,
                lifecycleAttribute: explicit.lifecycleMode.rawValue,
                isReadOnly: isReadOnly
            )
            renderedDirectiveXML = "\(openTag)\(Tokens.newlineString)\(interpolated)\(Tokens.newlineString)\(SlashCommandTokens.directiveCloseTag)"
        } else if let stickyMode = activeStickyMode {
            let template = harnessProvider.slashCommandTemplate(for: stickyMode.commandKind)
            let interpolated = interpolateArguments(template: template, rawArguments: rawArguments)
            let openTag = SlashCommandTokens.makeDirectiveOpenTag(
                slug: stickyMode.slug,
                sourceAttribute: SlashCommandTokens.directiveSourceSystem,
                lifecycleAttribute: SlashCommandLifecycleMode.stickyReadOnly.rawValue,
                isReadOnly: stickyMode.blocksMutatingTools
            )
            renderedDirectiveXML = "\(openTag)\(Tokens.newlineString)\(interpolated)\(Tokens.newlineString)\(SlashCommandTokens.directiveCloseTag)"
        } else {
            renderedDirectiveXML = nil
        }

        return ParsedSlashCommandInvocation(
            explicitDescriptor: explicitDescriptor,
            rawArguments: rawArguments,
            visibleUserPrompt: prompt,
            outboundUserMessageBody: outboundUserMessageBody,
            renderedDirectiveXML: renderedDirectiveXML,
            blocksMutatingToolsInTurn: blocksMutatingToolsInTurn,
            effectiveIterationMultiplier: effectiveMultiplier
        )
    }

    // MARK: - Переходы липкого режима Sticky Read-Only (AC-5)

    /// Вычисляет следующее персистентное состояние липкого режима сессии после завершения хода (`100% DRY`).
    public static func nextStickyModeAfterTurn(
        currentStickyMode: SessionStickySlashMode?,
        parsedInvocation: ParsedSlashCommandInvocation,
        turnMessageID: UUID?
    ) -> SessionStickySlashMode? {
        if let explicit = parsedInvocation.explicitDescriptor {
            if explicit.lifecycleMode == .stickyReadOnly {
                let commandKind = explicit.source.builtInKind ?? .plan
                return SessionStickySlashMode(
                    commandKind: commandKind,
                    slug: explicit.slug,
                    activatedAtTurnMessageID: turnMessageID,
                    blocksMutatingTools: explicit.blocksMutatingTools
                )
            } else if explicit.source.builtInKind == .goal {
                return nil
            } else {
                return currentStickyMode
            }
        }
        return currentStickyMode
    }

    // MARK: - Вспомогательные функции шаблонизации и парсинга SKILL.md (AC-2)

    /// Отрезает верхний YAML frontmatter `--- ... ---` от Markdown-тела `SKILL.md` (`AC-2`).
    public static func stripYAMLFrontmatter(from content: String) -> String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(Tokens.frontmatterDelimiter) else {
            return trimmed
        }
        let afterLeading = trimmed.dropFirst(Tokens.frontmatterDelimiter.count)
        if let closingRange = afterLeading.range(of: Tokens.frontmatterDelimiter) {
            let body = afterLeading[closingRange.upperBound...]
            return body.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    /// Загружает текст директивы для указанного дескриптора из `SystemHarness` или файла `SKILL.md`.
    private static func loadDirectiveTemplate(
        for descriptor: SlashCommandDescriptor,
        harnessProvider: any SystemHarnessProviding
    ) -> String {
        switch descriptor.source {
        case .systemHarness(let builtInKind):
            return harnessProvider.slashCommandTemplate(for: builtInKind)
        case .skill(_, _, let canonicalFilePath):
            guard let data = FileManager.default.contents(atPath: canonicalFilePath),
                  let text = String(data: data, encoding: .utf8) else {
                return descriptor.summary
            }
            let stripped = stripYAMLFrontmatter(from: text)
            return stripped.isEmpty ? descriptor.summary : stripped
        }
    }

    /// Заменяет плейсхолдер `$ARGUMENTS` на фактические аргументы команды (`AC-2, AC-4`).
    private static func interpolateArguments(template: String, rawArguments: String) -> String {
        guard template.contains(SlashCommandTokens.argumentsPlaceholder) else {
            return template
        }
        return template.replacingOccurrences(
            of: SlashCommandTokens.argumentsPlaceholder,
            with: rawArguments
        )
    }

    /// Ищет первую зарегистрированную `/команду` в начале или внутри текста (после пробела/новой строки и вне обратных кавычек `` `...` ``),
    /// возвращая найденный дескриптор и очищенный текст остальных аргументов пользователя (`100% DRY`).
    public static func extractExplicitCommand(
        from prompt: String,
        catalog: [SlashCommandDescriptor]
    ) -> (descriptor: SlashCommandDescriptor, remainingArguments: String)? {
        guard !prompt.isEmpty, !catalog.isEmpty else {
            return nil
        }

        var isInsideBackticks = false
        var index = prompt.startIndex

        while index < prompt.endIndex {
            let currentChar = prompt[index]
            if currentChar == SlashCommandTokens.backtickCharacter {
                isInsideBackticks.toggle()
                index = prompt.index(after: index)
                continue
            }

            if !isInsideBackticks, currentChar == SlashCommandTokens.leadingSlashCharacter {
                let isAtWordBoundary: Bool
                if index == prompt.startIndex {
                    isAtWordBoundary = true
                } else {
                    let previousChar = prompt[prompt.index(before: index)]
                    isAtWordBoundary = previousChar.isWhitespace || previousChar.isNewline
                }

                if isAtWordBoundary {
                    var tokenEnd = prompt.index(after: index)
                    while tokenEnd < prompt.endIndex {
                        let nextChar = prompt[tokenEnd]
                        if nextChar.isWhitespace || nextChar.isNewline {
                            break
                        }
                        tokenEnd = prompt.index(after: tokenEnd)
                    }

                    let afterSlashStart = prompt.index(after: index)
                    let candidateSlug = String(prompt[afterSlashStart..<tokenEnd])
                    if !candidateSlug.isEmpty,
                       candidateSlug.allSatisfy(SlashCommandTokens.isValidAutocompleteQueryCharacter),
                       let matched = catalog.first(where: { descriptor in
                           descriptor.slug.caseInsensitiveCompare(candidateSlug) == .orderedSame
                       }) {
                        var removalEnd = tokenEnd
                        if index > prompt.startIndex,
                           tokenEnd < prompt.endIndex,
                           prompt[prompt.index(before: index)] == SlashCommandTokens.spaceCharacter,
                           prompt[tokenEnd] == SlashCommandTokens.spaceCharacter {
                            removalEnd = prompt.index(after: tokenEnd)
                        }

                        var updatedPrompt = prompt
                        updatedPrompt.removeSubrange(index..<removalEnd)
                        let cleanedArguments = updatedPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
                        return (matched, cleanedArguments)
                    }

                    index = tokenEnd
                    continue
                }
            }

            index = prompt.index(after: index)
        }

        return nil
    }
}
