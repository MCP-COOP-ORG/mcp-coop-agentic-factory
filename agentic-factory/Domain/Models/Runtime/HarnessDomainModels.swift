//
//  HarnessDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели системы обнаружения, парсинга и привязки харнеса (Rules, Skills, Hooks, MCP): область видимости (Local / Global), события жизненного цикла хуков, транспорты MCP, полиморфный дескриптор сущности и иммутабельный слепок каталога (SDD AC-1..AC-9 / Clean Architecture / SOLID / DRY / Sendable / Zero Magic)
//

import Foundation

// MARK: - Непереводимые доменные токены харнеса (Single Source of Truth / Zero Magic)

/// Централизованный реестр синтаксических констант, бейджей и метрик домена харнеса (`AC-1 .. AC-8`).
nonisolated public enum HarnessTokens: Sendable {
    public static let ruleCodeBadge = "RULE"
    public static let skillCodeBadge = "SKILL"
    public static let localScopeBadgeText = "Local"
    public static let globalScopeBadgeText = "Global"
    public static let scopeTagLabel = "Scope"
    public static let skillsTagLabel = "Skills"
    public static let rulesTagLabel = "Rules"
    public static let hooksTagLabel = "Hooks"
    public static let mcpTagLabel = "MCP"
    public static let scriptsTagLabel = "Scripts"
    public static let eventsTagLabel = "Events"
    public static let commandsTagLabel = "Commands"
    public static let resourcesTagLabel = "Resources"
    public static let filesTagLabel = "Files"
    public static let tokensTagLabel = "Tokens"

    public static let stdioTransportLabel = "Stdio"
    public static let httpTransportLabel = "HTTP"
    public static let idComponentSeparator = ":"
    public static let pluginTitleSeparator = " · "
    public static let spaceSeparator = " "
    public static let commaSeparator = ", "

    public static let charsPerTokenEstimate: Int = 4
    public static let minEstimatedTokens: Int = 1
    public static let tokenThousandDivisor: Int = 1_000
    public static let subThousandTokensText = "<1K"
    public static let tokenThousandSuffix = "K"

    public static let tooltipSourcePrefix = "Source: "
    public static let tooltipPluginPrefix = "Plugin: "
    public static let tooltipCompatibilityPrefix = "Compatibility: "
    public static let tooltipAllowedToolsPrefix = "Allowed Tools: "
    public static let tooltipGroupPrefix = "Group: "
    public static let tooltipMatchersPrefix = "Matchers: "
    public static let tooltipTimeoutsPrefix = "Timeouts (s): "
    public static let tooltipTransportPrefix = "Transport: "
    public static let tooltipEndpointPrefix = "Endpoint: "
    public static let tooltipEnvironmentKeysPrefix = "Env Keys: "
    public static let tooltipSectionsHeader = "Sections:"
    public static let tooltipCommandsHeader = "Commands:"

    // XML-экранирование для безопасной сборки системных и инструментальных XML-блоков (Single Source of Truth)
    public static let xmlAmpersandRaw = "&"
    public static let xmlAmpersandEscaped = "&amp;"
    public static let xmlLessThanRaw = "<"
    public static let xmlLessThanEscaped = "&lt;"
    public static let xmlGreaterThanRaw = ">"
    public static let xmlGreaterThanEscaped = "&gt;"
    public static let xmlDoubleQuoteRaw = "\""
    public static let xmlDoubleQuoteEscaped = "&quot;"
    public static let xmlSingleQuoteRaw = "'"
    public static let xmlSingleQuoteEscaped = "&apos;"

    /// Оценивает вес произвольного UTF-8 текста в токенах (`~4 байта на токен`, `0` для пустой строки — `100% DRY`).
    public static func estimateTokens(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        return max(
            minEstimatedTokens,
            (text.utf8.count + charsPerTokenEstimate - 1) / charsPerTokenEstimate
        )
    }

    /// Экранирует спецсимволы XML (`&`, `<`, `>`, `"`, `'`) для безопасной вставки в атрибуты и тело тегов (`100% DRY`).
    public static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: xmlAmpersandRaw, with: xmlAmpersandEscaped)
            .replacingOccurrences(of: xmlLessThanRaw, with: xmlLessThanEscaped)
            .replacingOccurrences(of: xmlGreaterThanRaw, with: xmlGreaterThanEscaped)
            .replacingOccurrences(of: xmlDoubleQuoteRaw, with: xmlDoubleQuoteEscaped)
            .replacingOccurrences(of: xmlSingleQuoteRaw, with: xmlSingleQuoteEscaped)
    }

    /// Форматирует оценку количества токенов в компактную строку (`"<1K"`, `"2K"`, `"18K"`).
    public static func formatTokenEstimate(_ tokenCount: Int) -> String {
        let clamped = max(minEstimatedTokens, tokenCount)
        if clamped < tokenThousandDivisor {
            return subThousandTokensText
        }
        let thousands = max(1, (clamped + (tokenThousandDivisor / 2)) / tokenThousandDivisor)
        return "\(thousands)\(tokenThousandSuffix)"
    }
}

// MARK: - Область источника сущности харнеса (Local vs Global — AC-1, AC-5)

/// Источник обнаружения сущности харнеса: локальная папка открытого проекта (`Local`) или глобальный профиль `~/.mcp-coop/` (`Global`).
nonisolated public enum HarnessScope: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case local = "local"
    case global = "global"

    public var id: String { rawValue }

    /// Короткая подпись чипа источника (`"Local"` или `"Global"` — `AC-5`).
    public var displayBadgeText: String {
        switch self {
        case .local:
            return HarnessTokens.localScopeBadgeText
        case .global:
            return HarnessTokens.globalScopeBadgeText
        }
    }

    /// Категория чипа-тега для первого элемента нижнего ряда плитки (`tags[0]` — `AC-5`).
    public var tagCategory: InfoTileTagCategory {
        switch self {
        case .local:
            return .scopeLocal
        case .global:
            return .scopeGlobal
        }
    }

    /// Приоритет сортировки: локальные сущности проекта идут перед глобальными (`Local -> Global`).
    public var sortPriority: Int {
        switch self {
        case .local:
            return 0
        case .global:
            return 1
        }
    }

    /// Создаёт ведущий чип-тег источника (`tags[0]`) с путём к файлу и именем плагина в нативном тултипе (`AC-5`, `100% DRY`).
    public func makeScopeTagItem(
        sourceDisplayPath: String,
        pluginName: String? = nil
    ) -> InfoTileTagItem {
        var details: [String] = []
        if let pluginName, !pluginName.isEmpty {
            details.append("\(HarnessTokens.tooltipPluginPrefix)\(pluginName)")
        }
        if !sourceDisplayPath.isEmpty {
            details.append(sourceDisplayPath)
        }
        return InfoTileTagItem(
            category: tagCategory,
            label: HarnessTokens.scopeTagLabel,
            valueText: displayBadgeText,
            detailItems: details
        )
    }
}

// MARK: - Семантический тип сущности харнеса (Rule, Skill, HookEvent, MCPServer — AC-1..AC-4)

/// Канонический тип сущности харнеса, определяющий её колонку, цвет плитки (`InfoTileKind`) и верхний бейдж (`[RULE]` / `[SKILL]`).
nonisolated public enum HarnessEntityKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case rule = "rule"
    case skill = "skill"
    case hookEvent = "hook"
    case mcpServer = "mcp"

    public var id: String { rawValue }

    /// Визуальный тип универсальной плитки (`InfoTileKind`).
    public var tileKind: InfoTileKind {
        switch self {
        case .rule, .skill:
            return .skill
        case .hookEvent:
            return .hook
        case .mcpServer:
            return .mcp
        }
    }

    /// Верхний бейдж перед названием плитки (`[RULE]` и `[SKILL]` в колонке `Rules / Skills`, `nil` для `Hooks` и `MCP` — `AC-3`).
    public var codeBadge: String? {
        switch self {
        case .rule:
            return HarnessTokens.ruleCodeBadge
        case .skill:
            return HarnessTokens.skillCodeBadge
        case .hookEvent, .mcpServer:
            return nil
        }
    }

    /// Приоритет сортировки внутри одной области видимости (`[RULE]` перед `[SKILL]` в колонке `Rules / Skills`).
    public var sortPriority: Int {
        switch self {
        case .rule:
            return 0
        case .skill:
            return 1
        case .hookEvent:
            return 2
        case .mcpServer:
            return 3
        }
    }
}

// MARK: - События жизненного цикла хуков в hooks.json (AC-2)

/// Канонические события жизненного цикла агента, поддерживаемые в `hooks.json` (Antigravity / Claude Code / MCP Coop).
nonisolated public enum HarnessHookLifecycleEvent: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case sessionStart = "SessionStart"
    case userPromptSubmit = "UserPromptSubmit"
    case preInvocation = "PreInvocation"
    case preToolUse = "PreToolUse"
    case postToolUse = "PostToolUse"
    case postInvocation = "PostInvocation"
    case stop = "Stop"

    public var id: String { rawValue }

    /// Естественный порядок следования стадий жизненного цикла при сортировке плиток в колонке `Hooks`.
    public var lifecycleSortOrder: Int {
        switch self {
        case .sessionStart:
            return 0
        case .userPromptSubmit:
            return 1
        case .preInvocation:
            return 2
        case .preToolUse:
            return 3
        case .postToolUse:
            return 4
        case .postInvocation:
            return 5
        case .stop:
            return 6
        }
    }
}

// MARK: - Тип транспорта MCP-сервера (Stdio vs Streamable HTTP — AC-4)

/// Конфигурация транспорта обнаруженного MCP-сервера из `mcp_config.json` или `.mcp.json` (`AC-4`).
nonisolated public enum HarnessMCPTransportKind: Codable, Sendable, Equatable, Hashable {
    /// Локальный подпроцесс, запускаемый по стандартным потокам ввода-вывода (`command` + `args`).
    case stdio(command: String, args: [String])
    /// Удалённый или локальный HTTP/SSE-эндпоинт (`url` / `serverUrl`).
    case streamableHTTP(url: String)

    /// Короткое обозначение транспорта для чипа плитки (`"Stdio"` или `"HTTP"`).
    public var shortLabel: String {
        switch self {
        case .stdio:
            return HarnessTokens.stdioTransportLabel
        case .streamableHTTP:
            return HarnessTokens.httpTransportLabel
        }
    }

    /// Полная строка команды или URL для отображения в тултипе чипа и кнопки `i`.
    public var endpointDescription: String {
        switch self {
        case let .stdio(command, args):
            if args.isEmpty {
                return command
            }
            return ([command] + args).joined(separator: HarnessTokens.spaceSeparator)
        case let .streamableHTTP(url):
            return url
        }
    }
}

// MARK: - Специфичная полезная нагрузка сущности харнеса (Payload)

/// Типизированные метаданные конкретной сущности харнеса после парсинга исходного файла (`AC-2, AC-3, AC-4`).
nonisolated public enum HarnessEntityPayload: Codable, Sendable, Equatable, Hashable {
    /// Распарсенный Markdown-файл правил (`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `rules/*.md`).
    case rule(
        sectionCount: Int,
        estimatedTokens: Int,
        sectionHeadings: [String]
    )

    /// Распарсенный пакет скилла (`skills/<name>/SKILL.md` по спецификации `agentskills.io`).
    case skill(
        description: String,
        scriptNames: [String],
        referenceNames: [String],
        compatibility: String?,
        allowedTools: [String]
    )

    /// Активное событие жизненного цикла из `hooks.json`, на котором висит хотя бы одна команда (`AC-2`).
    case hookEvent(
        event: HarnessHookLifecycleEvent,
        groupName: String,
        commands: [String],
        matchers: [String],
        timeouts: [Int]
    )

    /// Сконфигурированный сервер из `mcp_config.json` или `.mcp.json` (`AC-4`).
    case mcpServer(
        transport: HarnessMCPTransportKind,
        envKeys: [String]
    )
}

// MARK: - Универсальный дескриптор сущности харнеса (HarnessEntityDescriptor)

/// Единая иммутабельная доменная модель любой обнаруженной сущности харнеса (`Rule`, `Skill`, `HookEvent`, `MCPServer`).
/// Обеспечивает 100% DRY при проекции в `InfoTileEntity` для вкладок `Harness` и `Pipeline` и при подсчёте бейджей `[MA]`.
nonisolated public struct HarnessEntityDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let kind: HarnessEntityKind
    public let scope: HarnessScope
    public let pluginName: String?
    public let title: String
    public let sourceDisplayPath: String
    public let canonicalFilePath: String
    public let payload: HarnessEntityPayload
    public let skillInvocationPolicy: AAIFSkillInvocationPolicy?

    public init(
        id: String,
        kind: HarnessEntityKind,
        scope: HarnessScope,
        pluginName: String? = nil,
        title: String,
        sourceDisplayPath: String,
        canonicalFilePath: String,
        payload: HarnessEntityPayload,
        skillInvocationPolicy: AAIFSkillInvocationPolicy? = nil
    ) {
        self.id = id
        self.kind = kind
        self.scope = scope
        self.pluginName = pluginName
        self.title = title
        self.sourceDisplayPath = sourceDisplayPath
        self.canonicalFilePath = canonicalFilePath
        self.payload = payload
        self.skillInvocationPolicy = skillInvocationPolicy
    }

    /// Эффективная политика вызова навыка по стандарту AAIF `agentskills.io` (`user-invocable`, `disable-model-invocation`, `argument-hint` — `AC-2`).
    public var resolvedSkillInvocationPolicy: AAIFSkillInvocationPolicy {
        skillInvocationPolicy ?? .standard
    }

    /// Формирует детерминированный идентификатор сущности харнеса (`<scope>:<kind>:<key>`).
    public static func makeDeterministicID(
        scope: HarnessScope,
        kind: HarnessEntityKind,
        uniqueKey: String
    ) -> String {
        [scope.rawValue, kind.rawValue, uniqueKey]
            .joined(separator: HarnessTokens.idComponentSeparator)
    }

    /// Человекочитаемое имя для списка включённых сущностей в тултипе бейджей агента `[MA]` (`AC-7`).
    public var agentBadgeDisplayName: String {
        if let pluginName, !pluginName.isEmpty, !title.contains(pluginName) {
            return "\(title) (\(pluginName))"
        }
        return title
    }

    /// Формирует список чипов-тегов второго ряда плитки, где первым всегда идёт чип источника `Local` / `Global` (`AC-2..AC-5`).
    public func makeTileTags() -> [InfoTileTagItem] {
        var tags: [InfoTileTagItem] = [
            scope.makeScopeTagItem(
                sourceDisplayPath: sourceDisplayPath,
                pluginName: pluginName
            )
        ]

        switch payload {
        case let .rule(sectionCount, estimatedTokens, sectionHeadings):
            tags.append(
                InfoTileTagItem(
                    category: .rules,
                    label: HarnessTokens.rulesTagLabel,
                    count: sectionCount,
                    detailItems: sectionHeadings
                )
            )
            tags.append(
                InfoTileTagItem(
                    category: .tokens,
                    label: HarnessTokens.tokensTagLabel,
                    valueText: HarnessTokens.formatTokenEstimate(estimatedTokens),
                    detailItems: [sourceDisplayPath]
                )
            )

        case let .skill(_, scriptNames, referenceNames, _, allowedTools):
            if !scriptNames.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .scripts,
                        label: HarnessTokens.scriptsTagLabel,
                        count: scriptNames.count,
                        detailItems: scriptNames
                    )
                )
            }
            if !referenceNames.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .files,
                        label: HarnessTokens.filesTagLabel,
                        count: referenceNames.count,
                        detailItems: referenceNames
                    )
                )
            }
            if !allowedTools.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .commands,
                        label: HarnessTokens.commandsTagLabel,
                        count: allowedTools.count,
                        detailItems: allowedTools
                    )
                )
            }

        case let .hookEvent(_, _, commands, matchers, _):
            tags.append(
                InfoTileTagItem(
                    category: .scripts,
                    label: HarnessTokens.scriptsTagLabel,
                    count: commands.count,
                    detailItems: commands
                )
            )
            if !matchers.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .events,
                        label: HarnessTokens.eventsTagLabel,
                        count: matchers.count,
                        detailItems: matchers
                    )
                )
            }

        case let .mcpServer(transport, envKeys):
            tags.append(
                InfoTileTagItem(
                    category: .commands,
                    label: HarnessTokens.commandsTagLabel,
                    valueText: transport.shortLabel,
                    detailItems: [transport.endpointDescription]
                )
            )
            if !envKeys.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .resources,
                        label: HarnessTokens.resourcesTagLabel,
                        count: envKeys.count,
                        detailItems: envKeys
                    )
                )
            }
        }

        return tags
    }

    /// Формирует список чипов-тегов второго ряда для плитки MCP с учётом живого снимка рантайм-сессии (`Connected`, `Tools (N)`, `Resources (N)` — `AC-11`).
    public func makeMCPTileTags(runtimeSnapshot: MCPServerSessionSnapshot?) -> [InfoTileTagItem] {
        guard case let .mcpServer(transport, envKeys) = payload else {
            return makeTileTags()
        }
        var tags: [InfoTileTagItem] = [
            scope.makeScopeTagItem(
                sourceDisplayPath: sourceDisplayPath,
                pluginName: pluginName
            ),
            InfoTileTagItem(
                category: .commands,
                label: HarnessTokens.commandsTagLabel,
                valueText: transport.shortLabel,
                detailItems: [transport.endpointDescription]
            )
        ]

        if let runtimeSnapshot {
            tags.append(
                InfoTileTagItem(
                    category: .events,
                    label: MCPDomainTokens.statusTagLabel,
                    valueText: runtimeSnapshot.status.shortBadgeText,
                    detailItems: runtimeSnapshot.recentStderrLines
                )
            )
            if !runtimeSnapshot.discoveredTools.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .skills,
                        label: MCPDomainTokens.toolsTagLabel,
                        count: runtimeSnapshot.discoveredTools.count,
                        detailItems: runtimeSnapshot.discoveredTools.map(\.toolName)
                    )
                )
            }
            if !runtimeSnapshot.discoveredResources.isEmpty {
                tags.append(
                    InfoTileTagItem(
                        category: .resources,
                        label: MCPDomainTokens.resourcesTagLabel,
                        count: runtimeSnapshot.discoveredResources.count,
                        detailItems: runtimeSnapshot.discoveredResources.map(\.name)
                    )
                )
            }
        } else if !envKeys.isEmpty {
            tags.append(
                InfoTileTagItem(
                    category: .resources,
                    label: HarnessTokens.resourcesTagLabel,
                    count: envKeys.count,
                    detailItems: envKeys
                )
            )
        }
        return tags
    }

    /// Формирует структурированный текст нативного тултипа для кнопки `i` в правом нижнем углу плитки (`AC-2..AC-4`).
    public func formattedInfoTooltip() -> String {
        var lines: [String] = [title]
        if let pluginName, !pluginName.isEmpty {
            lines.append("\(HarnessTokens.tooltipPluginPrefix)\(pluginName)")
        }
        lines.append("\(HarnessTokens.tooltipSourcePrefix)\(sourceDisplayPath)")

        switch payload {
        case let .rule(_, _, sectionHeadings):
            if !sectionHeadings.isEmpty {
                lines.append("")
                lines.append(HarnessTokens.tooltipSectionsHeader)
                for heading in sectionHeadings {
                    lines.append("\(InfoTileSyntaxTokens.tooltipBulletPrefix)\(heading)")
                }
            }

        case let .skill(description, _, _, compatibility, allowedTools):
            if !description.isEmpty {
                lines.append("")
                lines.append(description)
            }
            if let compatibility, !compatibility.isEmpty {
                lines.append("\(HarnessTokens.tooltipCompatibilityPrefix)\(compatibility)")
            }
            if !allowedTools.isEmpty {
                lines.append("\(HarnessTokens.tooltipAllowedToolsPrefix)\(allowedTools.joined(separator: HarnessTokens.commaSeparator))")
            }

        case let .hookEvent(event, groupName, commands, matchers, timeouts):
            lines.append("\(HarnessTokens.tooltipGroupPrefix)\(groupName) (\(event.rawValue))")
            if !matchers.isEmpty {
                lines.append("\(HarnessTokens.tooltipMatchersPrefix)\(matchers.joined(separator: HarnessTokens.commaSeparator))")
            }
            if !timeouts.isEmpty {
                let formattedTimeouts = timeouts.map(String.init).joined(separator: HarnessTokens.commaSeparator)
                lines.append("\(HarnessTokens.tooltipTimeoutsPrefix)\(formattedTimeouts)")
            }
            if !commands.isEmpty {
                lines.append("")
                lines.append(HarnessTokens.tooltipCommandsHeader)
                for command in commands {
                    lines.append("\(InfoTileSyntaxTokens.tooltipBulletPrefix)\(command)")
                }
            }

        case let .mcpServer(transport, envKeys):
            lines.append("\(HarnessTokens.tooltipTransportPrefix)\(transport.shortLabel)")
            lines.append("\(HarnessTokens.tooltipEndpointPrefix)\(transport.endpointDescription)")
            if !envKeys.isEmpty {
                lines.append("\(HarnessTokens.tooltipEnvironmentKeysPrefix)\(envKeys.joined(separator: HarnessTokens.commaSeparator))")
            }
        }

        return lines.joined(separator: InfoTileSyntaxTokens.tooltipLineSeparator)
    }
}

// MARK: - Иммутабельный слепок обнаруженного каталога харнеса (HarnessCatalogSnapshot)

/// Полный слепок обнаруженных сущностей харнеса (`Global` + `Local`), возвращаемый `WorkspaceHarnessScanning`.
nonisolated public struct HarnessCatalogSnapshot: Codable, Sendable, Equatable, Hashable {
    public static let empty = HarnessCatalogSnapshot(items: [])

    public let items: [HarnessEntityDescriptor]

    public init(items: [HarnessEntityDescriptor] = []) {
        self.items = items
    }

    /// Все обнаруженные правила (`[RULE]`).
    public var rules: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .rule }
    }

    /// Все обнаруженные скиллы (`[SKILL]`).
    public var skills: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .skill }
    }

    /// Объединённый список правил и скиллов для первой колонки `Harness -> Rules / Skills` (`AC-3`).
    public var rulesAndSkills: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .rule || $0.kind == .skill }
    }

    /// Все обнаруженные активные события хуков для колонки `Hooks` (`AC-2`).
    public var hooks: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .hookEvent }
    }

    /// Все обнаруженные MCP-серверы для колонки `MCP` (`AC-4`).
    public var mcpServers: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .mcpServer }
    }

    /// Вычисляет активные (включённые) списки имён по 4 категориям харнеса (`Skills`, `Rules`, `Hooks`, `MCP`)
    /// с учётом множества явно отключённых пользователем идентификаторов `disabledIDs` (`AC-6`, `AC-7`).
    public func resolvedBoundNames(
        excluding disabledIDs: Set<String>
    ) -> (skills: [String], rules: [String], hooks: [String], mcpServers: [String]) {
        let activeItems = items.filter { !disabledIDs.contains($0.id) }
        return (
            skills: activeItems.filter { $0.kind == .skill }.map(\.agentBadgeDisplayName),
            rules: activeItems.filter { $0.kind == .rule }.map(\.agentBadgeDisplayName),
            hooks: activeItems.filter { $0.kind == .hookEvent }.map(\.agentBadgeDisplayName),
            mcpServers: activeItems.filter { $0.kind == .mcpServer }.map(\.agentBadgeDisplayName)
        )
    }
}

nonisolated public extension AgentCatalogConfiguration {
    /// Синхронизирует привязанные сущности харнеса (`boundSkills`, `boundRules`, `boundHooks`, `boundMCPServers`, `disabledHarnessIDs`)
    /// в манифесте указанного агента на основе обнаруженного `HarnessCatalogSnapshot` (`100% DRY`, `AC-6..AC-8`).
    mutating func applyHarnessBindings(
        from harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        for actorTag: AgentActorTag = .mainAgent
    ) {
        let resolved = harnessCatalog.resolvedBoundNames(excluding: disabledHarnessIDs)
        var updatedManifest = manifest(for: actorTag)
        updatedManifest.boundSkills = resolved.skills
        updatedManifest.boundRules = resolved.rules
        updatedManifest.boundHooks = resolved.hooks
        updatedManifest.boundMCPServers = resolved.mcpServers
        updatedManifest.disabledHarnessIDs = disabledHarnessIDs.sorted()
        upsertAgent(updatedManifest)
    }

    /// Возвращает копию каталога агентов с синхронизированными привязками харнеса для указанного агента (`100% DRY`).
    func updatingHarnessBindings(
        from harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        for actorTag: AgentActorTag = .mainAgent
    ) -> AgentCatalogConfiguration {
        var copy = self
        copy.applyHarnessBindings(
            from: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            for: actorTag
        )
        return copy
    }
}
