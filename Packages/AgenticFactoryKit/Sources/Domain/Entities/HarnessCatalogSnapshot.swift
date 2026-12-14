// ABOUTME: Domain/Entities/HarnessCatalogSnapshot.swift
// ROLE: Слепок каталога системного харнеса (правила, навыки, суб-агенты, промпты, MCP) с фильтрацией по скоупам.
// BOUNDARIES: Запрещены загрузка файлов датасета с диска, доступ к Bundle и обращение к AppStrings.
// CONTEXT: Снимок доступных системных правил, навыков, промптов и инструментов для построения контекста агента.

// MARK: - Слепок обнаруженного каталога харнеса

/// Полный слепок обнаруженных сущностей харнеса (`Global` + `Local`).
package struct HarnessCatalogSnapshot: Codable, Sendable, Equatable, Hashable {
    package static let empty = HarnessCatalogSnapshot(items: [])

    package let items: [HarnessEntityDescriptor]

    package init(items: [HarnessEntityDescriptor] = []) {
        self.items = items
    }

    /// Все обнаруженные правила (`[RULE]`).
    package var rules: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .rule }
    }

    /// Все обнаруженные скиллы (`[SKILL]`).
    package var skills: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .skill }
    }

    /// Объединённый список правил и скиллов для первой колонки `Rules / Skills`.
    package var rulesAndSkills: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .rule || $0.kind == .skill }
    }

    /// Все обнаруженные активные события хуков для колонки `Hooks`.
    package var hooks: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .hookEvent }
    }

    /// Все обнаруженные MCP-серверы для колонки `MCP` (включая перекрытые локальными).
    package var mcpServers: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .mcpServer }
    }

    private enum MCPSourcePriorityTokens {
        static let rootDotMCPPriority = 0
        static let rootConfigPriority = 1
        static let hiddenContainerPriority = 2
        static let pluginPriority = 3
        static let dotMCPFileName = ".mcp.json"
        static let hiddenAgentPrefixes = [".agents/", ".agent/", ".claude/"]
    }

    private struct MCPScopeKey: Hashable {
        let scope: HarnessScope
        let normalizedKey: String
    }

    /// Нормализует ключ MCP-сервера для регистронезависимого сопоставления `Local overrides Global`.
    package static func normalizedMCPServerKey(_ rawKey: String) -> String {
        rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Вычисляет приоритет источника MCP-сервера внутри одного `scope` (меньше — выше приоритет):
    /// корневой `.mcp.json` (0) < корневой конфиг (1) < скрытые папки агента (2) < плагин (3).
    package static func mcpSourcePriority(for descriptor: HarnessEntityDescriptor) -> Int {
        if descriptor.pluginName != nil {
            return MCPSourcePriorityTokens.pluginPriority
        }
        let path = descriptor.sourceDisplayPath
        if path == MCPSourcePriorityTokens.dotMCPFileName {
            return MCPSourcePriorityTokens.rootDotMCPPriority
        }
        if MCPSourcePriorityTokens.hiddenAgentPrefixes.contains(where: { path.hasPrefix($0) }) {
            return MCPSourcePriorityTokens.hiddenContainerPriority
        }
        return MCPSourcePriorityTokens.rootConfigPriority
    }

    /// Дедуплицирует MCP-серверы внутри каждого `scope` по нормализованному ключу с выбором
    /// канонического источника по `mcpSourcePriority` и детерминированным тай-брейком по `sourceDisplayPath`.
    package static func mergeMCPServers(
        _ descriptors: [HarnessEntityDescriptor]
    ) -> [HarnessEntityDescriptor] {
        var orderedKeys: [MCPScopeKey] = []
        var winnerByKey: [MCPScopeKey: HarnessEntityDescriptor] = [:]
        orderedKeys.reserveCapacity(descriptors.count)
        winnerByKey.reserveCapacity(descriptors.count)

        for descriptor in descriptors where descriptor.kind == .mcpServer {
            let scopeKey = MCPScopeKey(
                scope: descriptor.scope,
                normalizedKey: normalizedMCPServerKey(descriptor.title)
            )
            if let existing = winnerByKey[scopeKey] {
                if isHigherPriorityMCPCandidate(descriptor, than: existing) {
                    winnerByKey[scopeKey] = descriptor
                }
            } else {
                orderedKeys.append(scopeKey)
                winnerByKey[scopeKey] = descriptor
            }
        }
        return orderedKeys.compactMap { winnerByKey[$0] }
    }

    private static func isHigherPriorityMCPCandidate(
        _ candidate: HarnessEntityDescriptor,
        than incumbent: HarnessEntityDescriptor
    ) -> Bool {
        let candidatePriority = mcpSourcePriority(for: candidate)
        let incumbentPriority = mcpSourcePriority(for: incumbent)
        if candidatePriority != incumbentPriority {
            return candidatePriority < incumbentPriority
        }
        return candidate.sourceDisplayPath.localizedStandardCompare(incumbent.sourceDisplayPath) == .orderedAscending
    }

    /// Дедуплицированные MCP-серверы указанного `scope` после слияния по `(scope, normalizedKey)`.
    package func mergedMCPServers(for scope: HarnessScope) -> [HarnessEntityDescriptor] {
        Self.mergeMCPServers(mcpServers.filter { $0.scope == scope })
    }

    /// Набор нормализованных ключей MCP-серверов, объявленных одновременно в `Local` и `Global`.
    package static func overriddenGlobalMCPKeys(
        localTitles: [String],
        globalTitles: [String]
    ) -> Set<String> {
        let localKeys = Set(localTitles.map(normalizedMCPServerKey))
        let globalKeys = Set(globalTitles.map(normalizedMCPServerKey))
        return localKeys.intersection(globalKeys)
    }

    /// Применяет правило `Local overrides Global` к произвольной коллекции MCP-сущностей по нормализованному ключу.
    package static func resolveLocalOverridesGlobal<Element>(
        _ items: [Element],
        scope: (Element) -> HarnessScope,
        title: (Element) -> String
    ) -> [Element] {
        let localKeys = Set(
            items
                .filter { scope($0) == .local }
                .map { normalizedMCPServerKey(title($0)) }
        )
        var seenLocalKeys: Set<String> = []
        var seenGlobalKeys: Set<String> = []
        var resolved: [Element] = []
        resolved.reserveCapacity(items.count)

        for item in items {
            let key = normalizedMCPServerKey(title(item))
            if scope(item) == .local {
                if seenLocalKeys.insert(key).inserted {
                    resolved.append(item)
                }
            } else if !localKeys.contains(key), seenGlobalKeys.insert(key).inserted {
                resolved.append(item)
            }
        }
        return resolved
    }

    /// Набор нормализованных ключей MCP-серверов, объявленных одновременно в `Local` и `Global`.
    package var overriddenGlobalMCPKeys: Set<String> {
        Self.overriddenGlobalMCPKeys(
            localTitles: mcpServers.filter { $0.scope == .local }.map(\.title),
            globalTitles: mcpServers.filter { $0.scope == .global }.map(\.title)
        )
    }

    /// Активные MCP-серверы после слияния дубликатов внутри скоупов и правила `Local overrides Global`.
    package var effectiveMCPServers: [HarnessEntityDescriptor] {
        Self.resolveLocalOverridesGlobal(Self.mergeMCPServers(mcpServers), scope: \.scope, title: \.title)
    }

    /// Результат разрешения активных имён привязанных сущностей харнеса.
    package struct BoundNames: Sendable, Equatable {
        package let skills: [String]
        package let rules: [String]
        package let hooks: [String]
        package let mcpServers: [String]
    }

    /// Вычисляет активные списки имён по 4 категориям харнеса с учётом отключённых ID и `Local overrides Global`.
    package func resolvedBoundNames(
        excluding disabledIDs: Set<String>
    ) -> BoundNames {
        let activeItems = items.filter { !disabledIDs.contains($0.id) }
        let activeEffectiveMCPs = effectiveMCPServers.filter { !disabledIDs.contains($0.id) }
        return BoundNames(
            skills: activeItems.filter { $0.kind == .skill }.map(\.agentBadgeDisplayName),
            rules: activeItems.filter { $0.kind == .rule }.map(\.agentBadgeDisplayName),
            hooks: activeItems.filter { $0.kind == .hookEvent }.map(\.agentBadgeDisplayName),
            mcpServers: activeEffectiveMCPs.map(\.agentBadgeDisplayName)
        )
    }
}

// MARK: - Синхронизация привязок харнеса с каталогом агентов

package extension AgentCatalogConfiguration {
    /// Синхронизирует привязанные сущности харнеса в манифесте агента на основе слепка каталога.
    mutating func applyHarnessBindings(
        from harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        for actorTag: AgentInstanceID = .defaultRoot
    ) {
        let resolved = harnessCatalog.resolvedBoundNames(excluding: disabledHarnessIDs)
        guard var updatedManifest = manifest(for: actorTag) else { return }
        updatedManifest.boundSkills = resolved.skills
        updatedManifest.boundRules = resolved.rules
        updatedManifest.boundHooks = resolved.hooks
        updatedManifest.boundMCPServers = resolved.mcpServers
        updatedManifest.disabledHarnessIDs = disabledHarnessIDs.sorted()
        upsertAgent(updatedManifest)
    }
}
