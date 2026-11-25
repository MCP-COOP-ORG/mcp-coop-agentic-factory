// ABOUTME: EngineRuntime/Harness/HarnessPersistenceCoordinator.swift
// ROLE: Фоновые @concurrent операции чтения-модификации-записи manifest.json, agents.json и цепочек моделей харнесса.
// BOUNDARIES: Запрещены @MainActor, SwiftUI и AppStrings; работает только со сторами Domain/EngineSandbox.
// CONTEXT: Инкапсулирует персистентность настроек харнесса, слотов моделей и снимков лент сессии в EngineRuntime.

package import Domain
package import EngineSandbox
package import Foundation

/// Параметры сохранения цепочки моделей для слота агента (сессия или глобальный каталог).
package struct SlotModelChainSaveRequest: Sendable {
    package let sessionID: UUID?
    package let actorTag: AgentActorTag
    package let slot: AgentModelModuleKind
    package let modelIDs: [UUID]
    package let sessionEventStore: JSONLSessionEventStore
    package let modelCatalogStore: ModelCatalogStore

    package init(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        slot: AgentModelModuleKind,
        modelIDs: [UUID],
        sessionEventStore: JSONLSessionEventStore,
        modelCatalogStore: ModelCatalogStore
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.slot = slot
        self.modelIDs = modelIDs
        self.sessionEventStore = sessionEventStore
        self.modelCatalogStore = modelCatalogStore
    }
}

/// Параметры переключения активности сущности харнесса для агента в сессии или role defaults.
package struct HarnessEntityToggleRequest: Sendable {
    package let sessionID: UUID?
    package let actorTag: AgentActorTag
    package let entityID: String
    package let isEnabled: Bool
    package let harnessCatalog: HarnessCatalogSnapshot?
    package let agentCatalogStore: AgentCatalogStore
    package let sessionEventStore: JSONLSessionEventStore

    package init(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        entityID: String,
        isEnabled: Bool,
        harnessCatalog: HarnessCatalogSnapshot?,
        agentCatalogStore: AgentCatalogStore,
        sessionEventStore: JSONLSessionEventStore
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.entityID = entityID
        self.isEnabled = isEnabled
        self.harnessCatalog = harnessCatalog
        self.agentCatalogStore = agentCatalogStore
        self.sessionEventStore = sessionEventStore
    }
}

/// Чистый неизолированный координатор чтения-модификации-записи конфигурации харнесса и слотов моделей.
package enum HarnessPersistenceCoordinator {
    /// Сохраняет цепочку моделей для слота в манифест сессии или в глобальный `ModelCatalogStore`.
    @concurrent
    package static func saveSlotModelChain(_ request: SlotModelChainSaveRequest) async throws {
        try await updateSlotModelChain(
            sessionID: request.sessionID,
            actorTag: request.actorTag,
            slot: request.slot,
            modelIDs: request.modelIDs,
            sessionEventStore: request.sessionEventStore,
            modelCatalogStore: request.modelCatalogStore
        )
    }

    /// Сбрасывает переопределение слота к глобальному значению по умолчанию.
    @concurrent
    package static func resetSlotToGlobalDefault(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        slot: AgentModelModuleKind,
        sessionEventStore: JSONLSessionEventStore,
        modelCatalogStore: ModelCatalogStore
    ) async throws {
        try await updateSlotModelChain(
            sessionID: sessionID,
            actorTag: actorTag,
            slot: slot,
            modelIDs: nil,
            sessionEventStore: sessionEventStore,
            modelCatalogStore: modelCatalogStore
        )
    }

    /// Включает или отключает сущность харнесса для агента в манифесте сессии либо в `agents.json`.
    @concurrent
    package static func setHarnessEntityEnabled(_ request: HarnessEntityToggleRequest) async throws {
        let roleDefaults = (try? request.agentCatalogStore.roleDefaultDisabledHarnessIDsByAgent()) ?? [:]
        let updatedSession = try await mutateSessionWorkspaceSnapshot(
            sessionID: request.sessionID,
            sessionEventStore: request.sessionEventStore
        ) { workspace in
            var rawByAgent = workspace.disabledHarnessIDsByAgent ?? [:]
            let parsedByAgent = parseDisabledHarnessIDsByAgent(rawByAgent)
            var disabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
                for: request.actorTag,
                catalog: request.harnessCatalog,
                sessionDisabledByAgent: parsedByAgent,
                roleDefaultDisabledByAgent: roleDefaults
            )
            if request.isEnabled {
                disabled.remove(request.entityID)
            } else {
                disabled.insert(request.entityID)
            }
            rawByAgent[request.actorTag.code] = disabled.sorted()
            workspace.disabledHarnessIDsByAgent = rawByAgent
        }
        guard !updatedSession else { return }

        let current = roleDefaults[request.actorTag] ?? HarnessEffectiveStateResolver.baselineDisabledIDs(
            for: request.actorTag,
            catalog: request.harnessCatalog,
            roleDefaultDisabledByAgent: roleDefaults
        )
        var updated = current
        if request.isEnabled {
            updated.remove(request.entityID)
        } else {
            updated.insert(request.entityID)
        }
        try request.agentCatalogStore.saveRoleDefaultDisabledHarnessIDs(updated, for: request.actorTag)
    }

    /// Сохраняет ролевые настройки отключённых сущностей харнесса в `agents.json`.
    @concurrent
    package static func saveAgentHarnessRoleDefaults(
        actorTag: AgentActorTag,
        disabledIDs: Set<String>,
        agentCatalogStore: AgentCatalogStore
    ) async throws {
        try agentCatalogStore.saveRoleDefaultDisabledHarnessIDs(disabledIDs, for: actorTag)
    }

    /// Удаляет сессионные переопределения харнесса агента, возвращая его к ролевым настройкам по умолчанию.
    @concurrent
    package static func resetAgentHarnessToRoleDefaults(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        _ = try await mutateSessionWorkspaceSnapshot(
            sessionID: sessionID,
            sessionEventStore: sessionEventStore
        ) { workspace in
            var rawByAgent = workspace.disabledHarnessIDsByAgent ?? [:]
            rawByAgent.removeValue(forKey: actorTag.code)
            workspace.disabledHarnessIDsByAgent = rawByAgent.isEmpty ? nil : rawByAgent
        }
    }

    /// Сохраняет снимок ленты MCP-серверов в манифест сессии.
    @concurrent
    package static func saveMCPRibbonSnapshot(
        sessionID: UUID?,
        snapshot: SessionTileListSnapshot,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        _ = try await mutateSessionWorkspaceSnapshot(
            sessionID: sessionID,
            sessionEventStore: sessionEventStore
        ) { workspace in
            workspace.mcpRibbonSnapshot = snapshot
        }
    }

    /// Сохраняет снимок ленты сущностей харнесса выбранного типа в манифест сессии.
    @concurrent
    package static func saveHarnessRibbonSnapshot(
        sessionID: UUID?,
        kind: HarnessEntityKind,
        snapshot: SessionTileListSnapshot,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        _ = try await mutateSessionWorkspaceSnapshot(
            sessionID: sessionID,
            sessionEventStore: sessionEventStore
        ) { workspace in
            var byKind = workspace.harnessRibbonSnapshotsByKind ?? [:]
            byKind[kind.rawValue] = snapshot
            workspace.harnessRibbonSnapshotsByKind = byKind
        }
    }

    /// Сохраняет снимок сетки субагентов в манифест сессии.
    @concurrent
    package static func saveSubagentGridSnapshot(
        sessionID: UUID?,
        snapshot: SessionTileListSnapshot,
        sessionEventStore: JSONLSessionEventStore
    ) async throws {
        _ = try await mutateSessionWorkspaceSnapshot(
            sessionID: sessionID,
            sessionEventStore: sessionEventStore
        ) { workspace in
            workspace.agentListSnapshot = snapshot
        }
    }

    private static func updateSlotModelChain(
        sessionID: UUID?,
        actorTag: AgentActorTag,
        slot: AgentModelModuleKind,
        modelIDs: [UUID]?,
        sessionEventStore: JSONLSessionEventStore,
        modelCatalogStore: ModelCatalogStore
    ) async throws {
        let updatedSession = try await mutateSessionWorkspaceSnapshot(
            sessionID: sessionID,
            sessionEventStore: sessionEventStore
        ) { workspace in
            var chains = workspace.moduleChainsByAgent ?? [:]
            applySlotChainMutation(modelIDs, actorCode: actorTag.code, slotKey: slot.rawValue, into: &chains)
            workspace.moduleChainsByAgent = chains.isEmpty ? nil : chains
        }
        guard !updatedSession else { return }

        var catalog = (try? modelCatalogStore.loadCatalogConfiguration()) ?? LLMModelCatalogConfiguration()
        applySlotChainMutation(
            modelIDs,
            actorCode: actorTag.code,
            slotKey: slot.rawValue,
            into: &catalog.moduleChainsByAgent
        )
        try modelCatalogStore.saveCatalogConfiguration(catalog)
    }

    private static func applySlotChainMutation(
        _ modelIDs: [UUID]?,
        actorCode: String,
        slotKey: String,
        into chains: inout [String: [String: [UUID]]]
    ) {
        var agentChains = chains[actorCode] ?? [:]
        if let modelIDs {
            agentChains[slotKey] = modelIDs
            chains[actorCode] = agentChains
            return
        }
        agentChains.removeValue(forKey: slotKey)
        if agentChains.isEmpty {
            chains.removeValue(forKey: actorCode)
        } else {
            chains[actorCode] = agentChains
        }
    }

    private static func mutateSessionWorkspaceSnapshot(
        sessionID: UUID?,
        sessionEventStore: JSONLSessionEventStore,
        mutate: (inout SessionWorkspaceSnapshot) -> Void
    ) async throws -> Bool {
        guard let sessionID,
              var manifest = try await sessionEventStore.loadManifest(sessionID: sessionID) else {
            return false
        }
        var workspace = manifest.workspaceSnapshot ?? SessionWorkspaceSnapshot()
        mutate(&workspace)
        manifest.workspaceSnapshot = workspace
        try await sessionEventStore.saveManifest(manifest)
        return true
    }

    private static func parseDisabledHarnessIDsByAgent(
        _ rawByAgent: [String: [String]]
    ) -> [AgentActorTag: Set<String>] {
        var parsedByAgent: [AgentActorTag: Set<String>] = [:]
        for (code, ids) in rawByAgent {
            if let tag = AgentActorTag.parse(code: code) {
                parsedByAgent[tag] = Set(ids)
            }
        }
        return parsedByAgent
    }
}
