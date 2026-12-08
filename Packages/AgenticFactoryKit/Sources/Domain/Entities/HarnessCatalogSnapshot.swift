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

    /// Все обнаруженные MCP-серверы для колонки `MCP`.
    package var mcpServers: [HarnessEntityDescriptor] {
        items.filter { $0.kind == .mcpServer }
    }

    /// Результат разрешения активных имён привязанных сущностей харнеса.
    package struct BoundNames: Sendable, Equatable {
        package let skills: [String]
        package let rules: [String]
        package let hooks: [String]
        package let mcpServers: [String]
    }

    /// Вычисляет активные списки имён по 4 категориям харнеса с учётом отключённых ID.
    package func resolvedBoundNames(
        excluding disabledIDs: Set<String>
    ) -> BoundNames {
        let activeItems = items.filter { !disabledIDs.contains($0.id) }
        return BoundNames(
            skills: activeItems.filter { $0.kind == .skill }.map(\.agentBadgeDisplayName),
            rules: activeItems.filter { $0.kind == .rule }.map(\.agentBadgeDisplayName),
            hooks: activeItems.filter { $0.kind == .hookEvent }.map(\.agentBadgeDisplayName),
            mcpServers: activeItems.filter { $0.kind == .mcpServer }.map(\.agentBadgeDisplayName)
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
