// ABOUTME: Domain/Entities/HarnessEntityDescriptor.swift
// ROLE: Унифицированный дескриптор сущности харнеса (правило, навык, плагин, агент, промпт, slash-команда, MCP).
// BOUNDARIES: Запрещены файловый I/O, парсинг YAML frontmatter и зависимости от UI.
// CONTEXT: Единый дескриптор сущностей системного харнеса (правило, навык, плагин, агент) с метаданными.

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

    /// Формирует логический детерминированный идентификатор MCP-сервера (`<scope>:mcpServer:<normalizedKey>`).
    package static func makeMCPServerID(
        scope: HarnessScope,
        serverKey: String
    ) -> String {
        let normalizedKey = HarnessCatalogSnapshot.normalizedMCPServerKey(serverKey)
        return makeDeterministicID(scope: scope, kind: .mcpServer, uniqueKey: normalizedKey)
    }

    /// Человекочитаемое имя для списка включённых сущностей в тултипе бейджей агента.
    package var agentBadgeDisplayName: String {
        if let pluginName, !pluginName.isEmpty, !title.contains(pluginName) {
            return "\(title) (\(pluginName))"
        }
        return title
    }

    // Формирует структурированный текст тултипа для кнопки `i` на плитке сущности харнеса.
}
