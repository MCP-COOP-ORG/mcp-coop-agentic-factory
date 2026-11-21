// ABOUTME: PresentationState/OrchestrationStore+Harness.swift
// ROLE: Расширение OrchestrationStore для 5-зонного пульта Harness Control Deck (поагентные профили, Role Defaults, порядок MCP и действия).
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямой дисковый или сетевой ввод-вывод.
// CONTEXT: Изолирует логику поагентного харнесса и 3-групповой ленты MCP от основного OrchestrationStore.

package import Domain
import Foundation

package extension OrchestrationStore {
    // MARK: - Проекции пульта Harness Control Deck

    /// Упорядоченный список агентов в верхней ленте: `[MA]` всегда первый, далее субагенты из единого порядка Pipeline.
    var orderedHarnessAgents: [AgentActorTag] {
        [.mainAgent] + orderedSubagentEntries.map(\.actorTag)
    }

    /// Проверяет, закреплён ли агент в ленте (`[MA]` закреплён системно).
    func isHarnessAgentPinned(_ actorTag: AgentActorTag) -> Bool {
        if actorTag == .mainAgent {
            return true
        }
        return Set(subagentGridSnapshot?.pinnedTileIDs ?? []).contains(actorTag.code)
    }

    /// Эффективный набор отключённых идентификаторов харнесса для указанного агента.
    func effectiveDisabledHarnessIDs(for actorTag: AgentActorTag) -> Set<String> {
        HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: actorTag,
            catalog: harnessCatalog,
            sessionDisabledByAgent: disabledHarnessIDsByAgent,
            roleDefaultDisabledByAgent: roleDefaultDisabledHarnessIDsByAgent
        )
    }

    /// Проверяет, включена ли сущность харнесса для указанного агента.
    func isHarnessEntityEnabled(_ entityID: String, for actorTag: AgentActorTag) -> Bool {
        !effectiveDisabledHarnessIDs(for: actorTag).contains(entityID)
    }

    /// Вычисляет сводку активных счётчиков, токенов правил и режима MCP (`Eager/Lazy`) для агента.
    func harnessSummary(for actorTag: AgentActorTag) -> HarnessAgentConfigurationSummary {
        HarnessEffectiveStateResolver.makeSummary(
            for: actorTag,
            catalog: harnessCatalog,
            mcpSnapshotsByServerID: mcpSnapshotsByServerID,
            sessionDisabledByAgent: disabledHarnessIDsByAgent,
            roleDefaultDisabledByAgent: roleDefaultDisabledHarnessIDsByAgent
        )
    }

    /// Возвращает все MCP-снимки, упорядоченные по правилу `Pinned → Active → Inactive` для выбранного агента.
    func orderedMCPSnapshots(for actorTag: AgentActorTag) -> [MCPServerSessionSnapshot] {
        let disabledIDs = effectiveDisabledHarnessIDs(for: actorTag)
        let snapshots = Array(mcpSnapshotsByServerID.values)
        let enabledIDs = Set(snapshots.map(\.serverID).filter { !disabledIDs.contains($0) })
        return HarnessMCPOrderEngine.orderedSnapshots(
            from: snapshots,
            enabledServerIDs: enabledIDs,
            ribbonSnapshot: mcpRibbonSnapshot
        )
    }

    /// Возвращает признак закрепления (`Pin`) MCP-сервера в нижней ленте.
    func isMCPServerPinned(_ serverID: String) -> Bool {
        Set(mcpRibbonSnapshot?.pinnedTileIDs ?? []).contains(serverID)
    }

    /// Возвращает сущности указанной категории (`Rules`/`Skills`/`Hooks`) в 3-групповом порядке `Pinned → Active →
    /// Inactive`.
    func orderedHarnessEntities(
        kind: HarnessEntityKind,
        for actorTag: AgentActorTag
    ) -> [HarnessEntityDescriptor] {
        let catalogItems: [HarnessEntityDescriptor] = switch kind {
        case .rule: harnessCatalog?.rules ?? []
        case .skill: harnessCatalog?.skills ?? []
        case .hookEvent: harnessCatalog?.hooks ?? []
        case .mcpServer: harnessCatalog?.mcpServers ?? []
        }
        let disabledIDs = effectiveDisabledHarnessIDs(for: actorTag)
        let enabledIDs = Set(catalogItems.map(\.id).filter { !disabledIDs.contains($0) })
        return HarnessEntityOrderEngine.orderedEntities(
            from: catalogItems,
            enabledIDs: enabledIDs,
            ribbonSnapshot: harnessRibbonSnapshotsByKind[kind]
        )
    }

    /// Возвращает признак закрепления (`Pin`) сущности харнесса в своей горизонтальной ленте.
    func isHarnessEntityPinned(_ entityID: String, kind: HarnessEntityKind) -> Bool {
        Set(harnessRibbonSnapshotsByKind[kind]?.pinnedTileIDs ?? []).contains(entityID)
    }

    /// Закрепляет или открепляет сущность харнесса (`Rule`/`Skill`) с сохранением порядка.
    func togglePinHarnessEntity(_ entityID: String, kind: HarnessEntityKind) async {
        guard kind != .hookEvent else { return }
        let items = orderedHarnessEntities(kind: kind, for: selectedHarnessAgentTag)
        let disabledIDs = effectiveDisabledHarnessIDs(for: selectedHarnessAgentTag)
        let enabledIDs = Set(items.map(\.id).filter { !disabledIDs.contains($0) })
        let updated = HarnessEntityOrderEngine.togglePin(
            entityID: entityID,
            in: harnessRibbonSnapshotsByKind[kind],
            entities: items,
            enabledIDs: enabledIDs
        )
        harnessRibbonSnapshotsByKind[kind] = updated
        do {
            try await port.saveHarnessRibbonSnapshot(activeSessionID, kind, updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Перемещает сущность харнесса перед целевой карточкой строго внутри её группы (`Pinned`, `Active` или
    /// `Inactive`).
    func reorderHarnessEntity(_ sourceID: String, before targetID: String, kind: HarnessEntityKind) async {
        guard kind != .hookEvent else { return }
        let items = orderedHarnessEntities(kind: kind, for: selectedHarnessAgentTag)
        let disabledIDs = effectiveDisabledHarnessIDs(for: selectedHarnessAgentTag)
        let enabledIDs = Set(items.map(\.id).filter { !disabledIDs.contains($0) })
        let updated = HarnessEntityOrderEngine.reorder(
            sourceID: sourceID,
            before: targetID,
            in: harnessRibbonSnapshotsByKind[kind],
            entities: items,
            enabledIDs: enabledIDs
        )
        harnessRibbonSnapshotsByKind[kind] = updated
        do {
            try await port.saveHarnessRibbonSnapshot(activeSessionID, kind, updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    // MARK: - Действия управления пульта Harness Control Deck

    /// Выбирает агента в верхней ленте пульта Harness.
    func selectHarnessAgent(_ actorTag: AgentActorTag) {
        selectedHarnessAgentTag = actorTag
    }

    /// Переключает состояние сущности харнесса для конкретного агента с синхронизацией `[MA]` и сохранением через порт.
    func setHarnessEntityEnabled(
        _ entityID: String,
        for actorTag: AgentActorTag,
        isEnabled: Bool
    ) async {
        lastErrorMessage = nil
        var updatedSet = effectiveDisabledHarnessIDs(for: actorTag)
        if isEnabled {
            updatedSet.remove(entityID)
        } else {
            updatedSet.insert(entityID)
        }

        do {
            try await port.setHarnessEntityEnabled(activeSessionID, actorTag, entityID, isEnabled)
            disabledHarnessIDsByAgent[actorTag] = updatedSet
            if actorTag == .mainAgent {
                disabledHarnessIDs = updatedSet
                synchronizeHarnessBindingsIfAvailable()
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Сохраняет текущий эффективный профиль агента как постоянный дефолт роли в `agents.json`.
    func saveCurrentHarnessAsRoleDefaults(for actorTag: AgentActorTag) async {
        lastErrorMessage = nil
        let effectiveDisabled = effectiveDisabledHarnessIDs(for: actorTag)
        do {
            try await port.saveAgentHarnessRoleDefaults(actorTag, effectiveDisabled)
            roleDefaultDisabledHarnessIDsByAgent[actorTag] = effectiveDisabled
            disabledHarnessIDsByAgent.removeValue(forKey: actorTag)
            if actorTag == .mainAgent {
                disabledHarnessIDs = effectiveDisabled
                synchronizeHarnessBindingsIfAvailable()
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Сбрасывает сессионные переопределения агента к его сохранённому профилю роли (`Role Default`).
    func resetHarnessToRoleDefaults(for actorTag: AgentActorTag) async {
        lastErrorMessage = nil
        do {
            try await port.resetAgentHarnessToRoleDefaults(activeSessionID, actorTag)
            disabledHarnessIDsByAgent.removeValue(forKey: actorTag)
            if actorTag == .mainAgent {
                disabledHarnessIDs = effectiveDisabledHarnessIDs(for: .mainAgent)
                synchronizeHarnessBindingsIfAvailable()
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Закрепляет или открепляет MCP-сервер в нижней ленте с сохранением порядка внутри группы.
    func togglePinMCPServer(_ serverID: String) async {
        let disabledIDs = effectiveDisabledHarnessIDs(for: selectedHarnessAgentTag)
        let snapshots = Array(mcpSnapshotsByServerID.values)
        let enabledIDs = Set(snapshots.map(\.serverID).filter { !disabledIDs.contains($0) })
        let updated = HarnessMCPOrderEngine.togglePin(
            serverID: serverID,
            in: mcpRibbonSnapshot,
            snapshots: snapshots,
            enabledServerIDs: enabledIDs
        )
        mcpRibbonSnapshot = updated
        do {
            try await port.saveMCPRibbonSnapshot(activeSessionID, updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Перемещает MCP-сервер перед целевым сервером строго внутри его группы (`Pinned`, `Active` или `Inactive`).
    func reorderMCPServer(_ sourceID: String, before targetID: String) async {
        let disabledIDs = effectiveDisabledHarnessIDs(for: selectedHarnessAgentTag)
        let snapshots = Array(mcpSnapshotsByServerID.values)
        let enabledIDs = Set(snapshots.map(\.serverID).filter { !disabledIDs.contains($0) })
        let updated = HarnessMCPOrderEngine.reorder(
            sourceID: sourceID,
            before: targetID,
            in: mcpRibbonSnapshot,
            snapshots: snapshots,
            enabledServerIDs: enabledIDs
        )
        mcpRibbonSnapshot = updated
        do {
            try await port.saveMCPRibbonSnapshot(activeSessionID, updated)
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Выполняет живую проверку здоровья MCP-сервера и обновляет его снимок.
    func checkMCPServerHealth(_ serverID: String) async {
        lastErrorMessage = nil
        checkingHealthMCPServerIDs.insert(serverID)
        defer { checkingHealthMCPServerIDs.remove(serverID) }

        do {
            let updated = try await port.checkMCPServerHealth(activeSessionID, serverID)
            mcpSnapshotsByServerID[updated.serverID] = updated
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Запускает OAuth 2.1 авторизацию для MCP-сервера и обновляет его снимок.
    func authenticateMCPServerOAuth(_ serverID: String) async {
        lastErrorMessage = nil
        authenticatingMCPServerIDs.insert(serverID)
        defer { authenticatingMCPServerIDs.remove(serverID) }

        do {
            let updated = try await port.authenticateMCPServerOAuth(activeSessionID, serverID)
            mcpSnapshotsByServerID[updated.serverID] = updated
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Удаляет ключ секрета MCP-сервера из Keychain.
    func deleteMCPSecret(serverID: String, envKey: String) async {
        lastErrorMessage = nil
        do {
            try await port.deleteMCPSecret(serverID, envKey)
            var keys = configuredMCPSecretKeysByServerID[serverID] ?? []
            keys.remove(envKey)
            if keys.isEmpty {
                configuredMCPSecretKeysByServerID.removeValue(forKey: serverID)
            } else {
                configuredMCPSecretKeysByServerID[serverID] = keys
            }
        } catch {
            lastErrorMessage = formatError(error)
        }
    }

    /// Открывает файл сущности харнесса во внешнем редакторе / Finder.
    func openHarnessFile(canonicalPath: String) {
        port.openHarnessFile(canonicalPath)
    }

    /// Очищает ссылки на удалённый MCP-сервер в ленте и поагентных переопределениях.
    func cleanupDeletedMCPServerState(_ serverID: String) {
        if var ribbon = mcpRibbonSnapshot {
            ribbon.orderedTileIDs.removeAll { $0 == serverID }
            ribbon.pinnedTileIDs.removeAll { $0 == serverID }
            if ribbon.selectedTileID == serverID {
                ribbon.selectedTileID = nil
            }
            mcpRibbonSnapshot = ribbon
        }
        for (tag, var disabledSet) in disabledHarnessIDsByAgent {
            if disabledSet.remove(serverID) != nil {
                disabledHarnessIDsByAgent[tag] = disabledSet
            }
        }
        disabledHarnessIDs.remove(serverID)
    }
}
