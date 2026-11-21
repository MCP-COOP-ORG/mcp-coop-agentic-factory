// ABOUTME: Domain/Entities/HarnessEntityDescriptor.swift
// ROLE: Универсальный дескриптор сущности харнеса (правило, скилл, хук, MCP-сервер) и генератор плиточных тегов.
// BOUNDARIES: Запрещены парсеры файлов на диске и сетевые запросы интроспекции.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

// MARK: - Полезная нагрузка сущности харнеса

/// Типизированные метаданные конкретной сущности харнеса после парсинга исходного файла.
package enum HarnessEntityPayload: Codable, Sendable, Equatable, Hashable {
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

    /// Активное событие жизненного цикла из `hooks.json`, на котором висит хотя бы одна команда.
    case hookEvent(
        event: HarnessHookLifecycleEvent,
        groupName: String,
        commands: [String],
        matchers: [String],
        timeouts: [Int]
    )

    /// Сконфигурированный сервер из `mcp_config.json` или `.mcp.json`.
    case mcpServer(
        transport: HarnessMCPTransportKind,
        envKeys: [String]
    )
}

// MARK: - Универсальный дескриптор сущности харнеса

/// Единая иммутабельная доменная модель любой обнаруженной сущности харнеса (`Rule`, `Skill`, `HookEvent`,
/// `MCPServer`).
package struct HarnessEntityDescriptor: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let kind: HarnessEntityKind
    package let scope: HarnessScope
    package let pluginName: String?
    package let title: String
    package let sourceDisplayPath: String
    package let canonicalFilePath: String
    package let payload: HarnessEntityPayload
    package let skillInvocationPolicy: AAIFSkillInvocationPolicy?

    package init(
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

    /// Эффективная политика вызова навыка по стандарту AAIF `agentskills.io`.
    package var resolvedSkillInvocationPolicy: AAIFSkillInvocationPolicy {
        skillInvocationPolicy ?? .standard
    }

    /// Формирует детерминированный идентификатор сущности харнеса (`<scope>:<kind>:<key>`).
    package static func makeDeterministicID(
        scope: HarnessScope,
        kind: HarnessEntityKind,
        uniqueKey: String
    ) -> String {
        [scope.rawValue, kind.rawValue, uniqueKey]
            .joined(separator: HarnessTokens.idComponentSeparator)
    }

    /// Человекочитаемое имя для списка включённых сущностей в тултипе бейджей агента.
    package var agentBadgeDisplayName: String {
        if let pluginName, !pluginName.isEmpty, !title.contains(pluginName) {
            return "\(title) (\(pluginName))"
        }
        return title
    }

    /// Формирует структурированный текст тултипа для кнопки `i` на плитке сущности харнеса.
    // periphery:ignore
    package func formattedInfoTooltip() -> String {
        var lines: [String] = [title]
        if let pluginName, !pluginName.isEmpty {
            lines.append("\(HarnessTokens.tooltipPluginPrefix)\(pluginName)")
        }
        lines.append("\(HarnessTokens.tooltipSourcePrefix)\(sourceDisplayPath)")
        appendPayloadTooltipLines(to: &lines)
        return lines.joined(separator: InfoTileSyntaxTokens.tooltipLineSeparator)
    }

    private func appendPayloadTooltipLines(to lines: inout [String]) {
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
                let joinedTools = allowedTools.joined(separator: HarnessTokens.commaSeparator)
                lines.append("\(HarnessTokens.tooltipAllowedToolsPrefix)\(joinedTools)")
            }

        case let .hookEvent(event, groupName, commands, matchers, timeouts):
            appendHookTooltipLines(
                to: &lines,
                event: event,
                groupName: groupName,
                commands: commands,
                matchers: matchers,
                timeouts: timeouts
            )

        case let .mcpServer(transport, envKeys):
            lines.append("\(HarnessTokens.tooltipTransportPrefix)\(transport.shortLabel)")
            lines.append("\(HarnessTokens.tooltipEndpointPrefix)\(transport.endpointDescription)")
            if !envKeys.isEmpty {
                let joinedKeys = envKeys.joined(separator: HarnessTokens.commaSeparator)
                lines.append("\(HarnessTokens.tooltipEnvironmentKeysPrefix)\(joinedKeys)")
            }
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func appendHookTooltipLines(
        to lines: inout [String],
        event: HarnessHookLifecycleEvent,
        groupName: String,
        commands: [String],
        matchers: [String],
        timeouts: [Int]
    ) {
        lines.append("\(HarnessTokens.tooltipGroupPrefix)\(groupName) (\(event.rawValue))")
        if !matchers.isEmpty {
            let joinedMatchers = matchers.joined(separator: HarnessTokens.commaSeparator)
            lines.append("\(HarnessTokens.tooltipMatchersPrefix)\(joinedMatchers)")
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
    }
}
