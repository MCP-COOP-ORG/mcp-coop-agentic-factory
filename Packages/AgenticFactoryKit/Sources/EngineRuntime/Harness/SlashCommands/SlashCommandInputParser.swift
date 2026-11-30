// ABOUTME: EngineRuntime/Harness/SlashCommands/SlashCommandInputParser.swift
// ROLE: KV-кеш-безопасный парсер /-команд, шаблонизатор $ARGUMENTS и вычислитель переходов режима Sticky Read-Only.
// BOUNDARIES: Чистая nonisolated-структура; запрещены UI-состояние, мутация системного промпта и изменение wire-схем инструментов.
// CONTEXT: Разбирает пользовательский ввод в RuntimeSlashAndMentionService и RuntimeTurnOrchestrator перед запуском агентного хода.

package import Domain
package import Foundation

/// Синтаксические токены парсера Slash-команд.
enum SlashCommandParserTokens: Sendable {
    static let frontmatterDelimiter = "---"
    static let newlineString = AgentToolTokens.newlineString
}

/// Детерминированный парсер пользовательского ввода для обнаружения `/команд`,
/// рендеринга хвостового конверта `<slash_command_directive>` и удержания `Sticky Read-Only` без сброса серверного
/// KV-кэша.
package struct SlashCommandInputParser: Sendable {
    package init() {}

    package func parse(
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

    /// Разбирает пользовательский ввод, интерполирует `$ARGUMENTS` и вычисляет параметры изоляции инструментов хода.
    package static func parse(
        prompt: String,
        catalog: [SlashCommandDescriptor],
        harnessProvider: any SystemHarnessProviding,
        activeStickyMode: SessionStickySlashMode?
    ) -> ParsedSlashCommandInvocation {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)

        let explicitDescriptor: SlashCommandDescriptor?
        let rawArguments: String

        if let extracted = extractExplicitCommand(from: prompt, catalog: catalog) {
            explicitDescriptor = extracted.descriptor
            rawArguments = extracted.remainingArguments
        } else {
            explicitDescriptor = nil
            rawArguments = trimmedPrompt
        }

        let outboundUserMessageBody: String = if let explicit = explicitDescriptor {
            rawArguments.isEmpty ? explicit.displayCommand : rawArguments
        } else {
            prompt
        }

        if explicitDescriptor?.executionStyle == .kernelAction {
            return ParsedSlashCommandInvocation(
                explicitDescriptor: explicitDescriptor,
                rawArguments: rawArguments,
                visibleUserPrompt: prompt,
                outboundUserMessageBody: outboundUserMessageBody,
                renderedDirectiveXML: nil,
                blocksMutatingToolsInTurn: false,
                effectiveIterationMultiplier: explicitDescriptor?.iterationMultiplier
                    ?? SlashCommandTokens.defaultStandardIterationMultiplier
            )
        }

        let (blocksMutatingToolsInTurn, effectiveMultiplier) = resolveTurnIsolation(
            explicitDescriptor: explicitDescriptor,
            activeStickyMode: activeStickyMode
        )

        let renderedDirectiveXML = renderDirectiveXML(
            explicitDescriptor: explicitDescriptor,
            activeStickyMode: activeStickyMode,
            rawArguments: rawArguments,
            blocksMutatingToolsInTurn: blocksMutatingToolsInTurn,
            harnessProvider: harnessProvider
        )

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

    private static func resolveTurnIsolation(
        explicitDescriptor: SlashCommandDescriptor?,
        activeStickyMode: SessionStickySlashMode?
    ) -> (blocksMutatingToolsInTurn: Bool, effectiveMultiplier: Int) {
        if explicitDescriptor?.source.builtInKind == .goal {
            return (
                false,
                explicitDescriptor?.iterationMultiplier ?? SlashCommandTokens.defaultGoalIterationMultiplier
            )
        }
        if let explicit = explicitDescriptor {
            return (
                explicit.blocksMutatingTools || (activeStickyMode?.blocksMutatingTools ?? false),
                explicit.iterationMultiplier
            )
        }
        return (
            activeStickyMode?.blocksMutatingTools ?? false,
            SlashCommandTokens.defaultStandardIterationMultiplier
        )
    }

    private static func renderDirectiveXML(
        explicitDescriptor: SlashCommandDescriptor?,
        activeStickyMode: SessionStickySlashMode?,
        rawArguments: String,
        blocksMutatingToolsInTurn: Bool,
        harnessProvider: any SystemHarnessProviding
    ) -> String? {
        if let explicit = explicitDescriptor {
            let template = loadDirectiveTemplate(for: explicit, harnessProvider: harnessProvider)
            let interpolated = interpolateArguments(template: template, rawArguments: rawArguments)
            let openTag = SlashCommandTokens.makeDirectiveOpenTag(
                slug: explicit.slug,
                sourceAttribute: explicit.source.wireAttributeValue,
                lifecycleAttribute: explicit.lifecycleMode.rawValue,
                isReadOnly: blocksMutatingToolsInTurn
            )
            return [openTag, interpolated, SlashCommandTokens.directiveCloseTag]
                .joined(separator: SlashCommandParserTokens.newlineString)
        }
        if let stickyMode = activeStickyMode {
            let template = harnessProvider.slashCommandTemplate(for: stickyMode.commandKind)
            let interpolated = interpolateArguments(template: template, rawArguments: rawArguments)
            let openTag = SlashCommandTokens.makeDirectiveOpenTag(
                slug: stickyMode.slug,
                sourceAttribute: SlashCommandTokens.directiveSourceSystem,
                lifecycleAttribute: SlashCommandLifecycleMode.stickyReadOnly.rawValue,
                isReadOnly: stickyMode.blocksMutatingTools
            )
            return [openTag, interpolated, SlashCommandTokens.directiveCloseTag]
                .joined(separator: SlashCommandParserTokens.newlineString)
        }
        return nil
    }

    /// Вычисляет следующее персистентное состояние `Sticky Read-Only` после завершения хода (`/goal` снимает
    /// блокировку).
    package static func nextStickyModeAfterTurn(
        currentStickyMode: SessionStickySlashMode?,
        parsedInvocation: ParsedSlashCommandInvocation,
        turnMessageID: UUID?
    ) -> SessionStickySlashMode? {
        guard let explicit = parsedInvocation.explicitDescriptor else {
            return currentStickyMode
        }
        if explicit.lifecycleMode == .stickyReadOnly {
            let commandKind = explicit.source.builtInKind ?? .plan
            return SessionStickySlashMode(
                commandKind: commandKind,
                slug: explicit.slug,
                activatedAtTurnMessageID: turnMessageID,
                blocksMutatingTools: explicit.blocksMutatingTools
            )
        }
        if explicit.source.builtInKind == .goal {
            return nil
        }
        return currentStickyMode
    }

    /// Удаляет верхний блок YAML frontmatter (`--- ... ---`) из тела навыка `SKILL.md`.
    package static func stripYAMLFrontmatter(from content: String) -> String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(SlashCommandParserTokens.frontmatterDelimiter) else {
            return trimmed
        }
        let afterLeading = trimmed.dropFirst(SlashCommandParserTokens.frontmatterDelimiter.count)
        if let closingRange = afterLeading.range(of: SlashCommandParserTokens.frontmatterDelimiter) {
            let body = afterLeading[closingRange.upperBound...]
            return body.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    /// Ищет первую зарегистрированную `/команду` на границе слова вне обратных кавычек `` `...` ``.
    package static func extractExplicitCommand(
        from prompt: String,
        catalog: [SlashCommandDescriptor]
    ) -> (descriptor: SlashCommandDescriptor, remainingArguments: String)? {
        SlashCommandTokens.extractExplicitCommand(from: prompt, catalog: catalog, leadingOnly: false)
    }

    private static func loadDirectiveTemplate(
        for descriptor: SlashCommandDescriptor,
        harnessProvider: any SystemHarnessProviding
    ) -> String {
        switch descriptor.source {
        case let .systemHarness(builtInKind):
            return harnessProvider.slashCommandTemplate(for: builtInKind)
        case let .skill(_, _, canonicalFilePath):
            guard let data = FileManager.default.contents(atPath: canonicalFilePath),
                  let text = String(data: data, encoding: .utf8) else {
                return descriptor.summary
            }
            let stripped = stripYAMLFrontmatter(from: text)
            return stripped.isEmpty ? descriptor.summary : stripped
        }
    }

    private static func interpolateArguments(template: String, rawArguments: String) -> String {
        guard template.contains(SlashCommandTokens.argumentsPlaceholder) else {
            return template
        }
        return template.replacingOccurrences(
            of: SlashCommandTokens.argumentsPlaceholder,
            with: rawArguments
        )
    }
}
