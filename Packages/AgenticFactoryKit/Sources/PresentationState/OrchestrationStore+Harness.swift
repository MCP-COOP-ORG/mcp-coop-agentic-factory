// ABOUTME: PresentationState/OrchestrationStore+Harness.swift
// ROLE: Расширение OrchestrationStore для 5-зонного пульта Harness Control Deck (поагентные профили, Role Defaults, порядок MCP и действия).
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine* и прямой дисковый или сетевой ввод-вывод.
// CONTEXT: Изолирует логику поагентного харнесса и 3-групповой ленты MCP от основного OrchestrationStore.

package import Domain
package import Foundation

package extension OrchestrationStore {
    // MARK: - Проекции пульта Harness Control Deck

    /// Упорядоченный список агентов в верхней ленте: `[MA]` всегда первый, далее субагенты из единого порядка Pipeline.
    var orderedHarnessAgents: [AgentActorTag] {
        [.defaultRoot] + orderedSubagentEntries.map(\.actorTag)
    }

    /// Подбирает соответствующего агента в ленте `Harness` по точному ID или роли (`roleSlug`).
    func resolveHarnessAgentTag(for actorTag: AgentActorTag) -> AgentActorTag {
        let agents = orderedHarnessAgents
        if agents.contains(actorTag) {
            return actorTag
        }
        if let sameRole = agents.first(where: { $0.roleSlug == actorTag.roleSlug }) {
            return sameRole
        }
        return .defaultRoot
    }

    /// Проверяет, закреплён ли агент в ленте (`[MA]` закреплён системно).
    func isHarnessAgentPinned(_ actorTag: AgentActorTag) -> Bool {
        if actorTag == .defaultRoot {
            return true
        }
        return Set(subagentGridSnapshot?.pinnedTileIDs ?? []).contains(actorTag.code)
    }

    /// Эффективный набор отключённых идентификаторов харнесса для указанного агента.
    func effectiveDisabledHarnessIDs(for actorTag: AgentActorTag) -> Set<String> {
        HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: actorTag,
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
        kind: HarnessEntityKind
    ) -> [HarnessEntityDescriptor] {
        let catalogItems: [HarnessEntityDescriptor] = switch kind {
        case .rule: harnessCatalog?.rules ?? []
        case .skill: harnessCatalog?.skills ?? []
        case .hookEvent: harnessCatalog?.hooks ?? []
        case .mcpServer: harnessCatalog?.effectiveMCPServers ?? []
        }
        return HarnessEntityOrderEngine.orderedEntities(
            from: catalogItems,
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
        let capturedSessionID = activeSessionID
        let items = orderedHarnessEntities(kind: kind)
        let updated = HarnessEntityOrderEngine.togglePin(
            entityID: entityID,
            in: harnessRibbonSnapshotsByKind[kind],
            entities: items
        )
        harnessRibbonSnapshotsByKind[kind] = updated
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveHarnessRibbonSnapshot(capturedSessionID, kind, updated) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Перемещает сущность харнесса перед целевой карточкой строго внутри её группы (`Pinned`, `Active` или
    /// `Inactive`).
    func reorderHarnessEntity(_ sourceID: String, before targetID: String, kind: HarnessEntityKind) async {
        guard kind != .hookEvent else { return }
        let capturedSessionID = activeSessionID
        let items = orderedHarnessEntities(kind: kind)
        let updated = HarnessEntityOrderEngine.reorder(
            sourceID: sourceID,
            before: targetID,
            in: harnessRibbonSnapshotsByKind[kind],
            entities: items
        )
        harnessRibbonSnapshotsByKind[kind] = updated
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveHarnessRibbonSnapshot(capturedSessionID, kind, updated) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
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
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        var updatedSet = effectiveDisabledHarnessIDs(for: actorTag)
        if isEnabled {
            updatedSet.remove(entityID)
        } else {
            updatedSet.insert(entityID)
        }

        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.setHarnessEntityEnabled(capturedSessionID, actorTag, entityID, isEnabled)
            },
            onSuccess: { _ in
                self.disabledHarnessIDsByAgent[actorTag] = updatedSet
                if actorTag == .defaultRoot {
                    self.disabledHarnessIDs = updatedSet
                    self.synchronizeHarnessBindingsIfAvailable()
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Сохраняет текущий эффективный профиль агента как постоянный дефолт роли в `agents.json`.
    func saveCurrentHarnessAsRoleDefaults(for actorTag: AgentActorTag) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        let effectiveDisabled = effectiveDisabledHarnessIDs(for: actorTag)
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveAgentHarnessRoleDefaults(actorTag, effectiveDisabled) },
            onSuccess: { _ in
                self.roleDefaultDisabledHarnessIDsByAgent[actorTag] = effectiveDisabled
                self.disabledHarnessIDsByAgent.removeValue(forKey: actorTag)
                if actorTag == .defaultRoot {
                    self.disabledHarnessIDs = effectiveDisabled
                    self.synchronizeHarnessBindingsIfAvailable()
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Сбрасывает сессионные переопределения агента к его сохранённому профилю роли (`Role Default`).
    func resetHarnessToRoleDefaults(for actorTag: AgentActorTag) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.resetAgentHarnessToRoleDefaults(capturedSessionID, actorTag) },
            onSuccess: { _ in
                self.disabledHarnessIDsByAgent.removeValue(forKey: actorTag)
                if actorTag == .defaultRoot {
                    self.disabledHarnessIDs = self.effectiveDisabledHarnessIDs(for: .defaultRoot)
                    self.synchronizeHarnessBindingsIfAvailable()
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Закрепляет или открепляет MCP-сервер в нижней ленте с сохранением порядка внутри группы.
    func togglePinMCPServer(_ serverID: String) async {
        let capturedSessionID = activeSessionID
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
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveMCPRibbonSnapshot(capturedSessionID, updated) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Перемещает MCP-сервер перед целевым сервером строго внутри его группы (`Pinned`, `Active` или `Inactive`).
    func reorderMCPServer(_ sourceID: String, before targetID: String) async {
        let capturedSessionID = activeSessionID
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
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.saveMCPRibbonSnapshot(capturedSessionID, updated) },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Выполняет живую проверку здоровья MCP-сервера и обновляет его снимок.
    func checkMCPServerHealth(_ serverID: String) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        checkingHealthMCPServerIDs.insert(serverID)
        defer { checkingHealthMCPServerIDs.remove(serverID) }

        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.checkMCPServerHealth(capturedSessionID, serverID) },
            onSuccess: {
                self.harnessState.upsertMCPSnapshot($0)
                self.cacheCurrentOrchestrationState()
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Запускает OAuth 2.1 авторизацию для MCP-сервера и обновляет его снимок.
    func authenticateMCPServerOAuth(_ serverID: String) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        authenticatingMCPServerIDs.insert(serverID)
        defer { authenticatingMCPServerIDs.remove(serverID) }

        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.authenticateMCPServerOAuth(capturedSessionID, serverID) },
            onSuccess: {
                self.harnessState.upsertMCPSnapshot($0)
                self.cacheCurrentOrchestrationState()
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    /// Удаляет ключ секрета MCP-сервера из Keychain.
    func deleteMCPSecret(serverID: String, envKey: String) async {
        let capturedSessionID = activeSessionID
        lastErrorMessage = nil
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await self.port.deleteMCPSecret(serverID, envKey) },
            onSuccess: { _ in
                var keys = self.configuredMCPSecretKeysByServerID[serverID] ?? []
                keys.remove(envKey)
                if keys.isEmpty {
                    self.configuredMCPSecretKeysByServerID.removeValue(forKey: serverID)
                } else {
                    self.configuredMCPSecretKeysByServerID[serverID] = keys
                }
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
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
        harnessState.configuredMCPSecretKeysByServerID.removeValue(forKey: serverID)
    }

    // MARK: - Эпизодическая память проекта (Learned Guardrails)

    /// Загружает список уроков текущего проекта с защитой от устаревших async-ответов.
    func refreshProjectLessons() async {
        await runProjectLessonOperation(resetError: false) { sessionID in
            try await self.port.loadProjectLessons(sessionID)
        }
    }

    /// Передаёт кандидата в урок на Write Admission и обновляет список уроков активной сессии.
    func proposeProjectLesson(_ candidate: ProjectLessonRecord) async {
        await runProjectLessonOperation(resetError: true) { sessionID in
            try await self.port.proposeProjectLesson(sessionID, candidate)
        }
    }

    /// Подтверждает кандидата, переводя урок в статус `.active` для инжекции в контекст.
    func approveProjectLesson(id: UUID) async {
        await runProjectLessonOperation(resetError: true) { sessionID in
            try await self.port.updateProjectLessonStatus(sessionID, id, .active)
        }
    }

    /// Отклоняет урок, переводя его в статус `.dismissed` (исключается из инъекции).
    func dismissProjectLesson(id: UUID) async {
        await runProjectLessonOperation(resetError: true) { sessionID in
            try await self.port.updateProjectLessonStatus(sessionID, id, .dismissed)
        }
    }

    /// Удаляет урок из проектного хранилища `lessons.jsonl`.
    func deleteProjectLesson(id: UUID) async {
        await runProjectLessonOperation(resetError: true) { sessionID in
            try await self.port.deleteProjectLesson(sessionID, id)
        }
    }

    /// Включает или приостанавливает автоматическую инжекцию подтверждённых уроков проекта в промпт.
    func setLearnedGuardrailsInjectionEnabled(_ isEnabled: Bool) {
        harnessState.isLearnedGuardrailsInjectionEnabled = isEnabled
    }

    /// Применяет обновлённый снимок уроков, принятый фоновым рантаймом, с синхронизацией монотонного счётчика.
    func applyProjectLessonsFromRuntime(_ lessons: [ProjectLessonRecord], for sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        harnessState.lessonsGeneration &+= 1
        harnessState.projectLessons = lessons
    }

    private func runProjectLessonOperation(
        resetError: Bool,
        operation: @MainActor (UUID?) async throws -> [ProjectLessonRecord]
    ) async {
        let capturedSessionID = activeSessionID
        if resetError {
            lastErrorMessage = nil
        }
        harnessState.lessonsGeneration &+= 1
        let expectedGeneration = harnessState.lessonsGeneration
        await performIfSessionActive(
            capturedSessionID,
            operation: { try await operation(capturedSessionID) },
            onSuccess: { updated in
                guard self.harnessState.lessonsGeneration == expectedGeneration else { return }
                self.harnessState.projectLessons = updated
            },
            onError: { self.lastErrorMessage = self.formatError($0) }
        )
    }

    // MARK: - Разделённые настройки Global и Project MCP

    var globalMCPSnapshots: [MCPServerSessionSnapshot] {
        harnessState.globalMCPSnapshots
    }

    func projectMCPSettings(for projectID: UUID) -> ProjectMCPSettingsSnapshot? {
        harnessState.projectMCPSettingsByProjectID[projectID]
    }

    func loadGlobalMCPSettings() async {
        await runMCPSettingsOperation {
            self.harnessState.globalMCPSnapshots = try await self.port.harness.loadGlobalMCPSettings()
        }
    }

    func saveGlobalMCPServer(_ draft: HarnessMCPServerDescriptor) async {
        await runMCPSettingsOperation {
            self.harnessState.globalMCPSnapshots = try await self.port.harness.saveGlobalMCPServer(
                draft.withScope(.global)
            )
            self.harnessState.projectMCPSettingsByProjectID.removeAll()
        }
    }

    func deleteGlobalMCPServer(serverID: String) async {
        await runMCPSettingsOperation {
            self.harnessState.globalMCPSnapshots = try await self.port.harness.deleteGlobalMCPServer(serverID)
            self.harnessState.projectMCPSettingsByProjectID.removeAll()
            self.cleanupDeletedMCPServerState(serverID)
        }
    }

    func loadProjectMCPSettings(projectID: UUID) async {
        await runMCPSettingsOperation {
            let snapshot = try await self.port.harness.loadProjectMCPSettings(projectID)
            self.harnessState.projectMCPSettingsByProjectID[projectID] = snapshot
        }
    }

    func saveProjectMCPServer(_ draft: HarnessMCPServerDescriptor, projectID: UUID) async {
        await runMCPSettingsOperation {
            let snapshot = try await self.port.harness.saveProjectMCPServer(
                projectID,
                draft.withScope(.local)
            )
            self.harnessState.projectMCPSettingsByProjectID[projectID] = snapshot
        }
    }

    func deleteProjectMCPServer(serverKey: String, serverID: String, projectID: UUID) async {
        await runMCPSettingsOperation {
            let snapshot = try await self.port.harness.deleteProjectMCPServer(projectID, serverKey, serverID)
            self.harnessState.projectMCPSettingsByProjectID[projectID] = snapshot
            self.cleanupDeletedMCPServerState(serverID)
        }
    }

    func checkProjectMCPServerHealth(projectID: UUID, serverID: String) async {
        checkingHealthMCPServerIDs.insert(serverID)
        defer { checkingHealthMCPServerIDs.remove(serverID) }
        await runMCPSettingsOperation {
            guard let snapshot = try await self.port.harness.checkProjectMCPServerHealth(projectID, serverID),
                  let existing = self.harnessState.projectMCPSettingsByProjectID[projectID] else {
                return
            }
            self.harnessState.projectMCPSettingsByProjectID[projectID] = existing.withUpdatedSnapshot(snapshot)
        }
    }

    func applyActiveSessionMCPUpdate(
        catalog: HarnessCatalogSnapshot?,
        snapshotsByServerID: [String: MCPServerSessionSnapshot]
    ) {
        if let catalog {
            harnessState.harnessCatalog = catalog
        }
        harnessState.mcpSnapshotsByServerID = snapshotsByServerID
        synchronizeHarnessBindingsIfAvailable()
        cacheCurrentOrchestrationState()
    }

    private func runMCPSettingsOperation(_ operation: @MainActor () async throws -> Void) async {
        lastErrorMessage = nil
        do {
            try await operation()
        } catch {
            lastErrorMessage = formatError(error)
        }
    }
}
