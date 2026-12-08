// ABOUTME: Domain/Entities/AgentSessionManifest.swift
// ROLE: Манифест сессии разговора (manifest.json): слоты моделей, поагентный харнес и привязка MCP-серверов.
// BOUNDARIES: Запрещены чтение/запись на диск и зависимости от PresentationState/UI.
// CONTEXT: Персистентная модель состояния сессии, слотов моделей, поагентного харнесса и ленты MCP.

package import Foundation

/// Сериализуемый слепок состояния упорядоченного списка карточек и булавок в колонке плиток.
package struct SessionTileListSnapshot: Sendable, Equatable, Hashable, Codable {
    package var orderedTileIDs: [String]
    package var pinnedTileIDs: [String]
    package var selectedTileID: String?

    package init(
        orderedTileIDs: [String] = [],
        pinnedTileIDs: [String] = [],
        selectedTileID: String? = nil
    ) {
        self.orderedTileIDs = orderedTileIDs
        self.pinnedTileIDs = pinnedTileIDs
        self.selectedTileID = selectedTileID
    }
}

/// Сериализуемый слепок состояния экземпляра агента внутри центральной панели Workspace.
package struct SessionAgentWorkspaceSnapshot: Sendable, Equatable, Hashable, Codable {
    package var selectedTabRawValue: String
    package var columnTilesByTabAndKind: [String: [String: SessionTileListSnapshot]]
    package var promptDraftText: String

    package init(
        selectedTabRawValue: String,
        columnTilesByTabAndKind: [String: [String: SessionTileListSnapshot]] = [:],
        promptDraftText: String = ""
    ) {
        self.selectedTabRawValue = selectedTabRawValue
        self.columnTilesByTabAndKind = columnTilesByTabAndKind
        self.promptDraftText = promptDraftText
    }
}

/// Полный слепок состояния центральной панели Workspace для сессии разговора.
package struct SessionWorkspaceSnapshot: Sendable, Equatable, Hashable, Codable {
    package var selectedAgentCode: String
    package var agentListSnapshot: SessionTileListSnapshot?
    package var agentsByCode: [String: SessionAgentWorkspaceSnapshot]
    package var moduleChainsByAgent: [String: [String: [UUID]]]?
    package var disabledHarnessIDsByAgent: [String: [String]]?
    package var harnessRibbonSnapshotsByKind: [String: SessionTileListSnapshot]?
    package var mcpRibbonSnapshot: SessionTileListSnapshot?
    package var activeStickyModeByAgent: [String: SessionStickySlashMode]?
    package var localPermissionMode: AgentLocalPermissionMode?

    package init(
        selectedAgentCode: String = AgentInstanceID.defaultRoot.code,
        agentListSnapshot: SessionTileListSnapshot? = nil,
        agentsByCode: [String: SessionAgentWorkspaceSnapshot] = [:],
        moduleChainsByAgent: [String: [String: [UUID]]]? = nil,
        disabledHarnessIDsByAgent: [String: [String]]? = nil,
        harnessRibbonSnapshotsByKind: [String: SessionTileListSnapshot]? = nil,
        mcpRibbonSnapshot: SessionTileListSnapshot? = nil,
        activeStickyModeByAgent: [String: SessionStickySlashMode]? = nil,
        localPermissionMode: AgentLocalPermissionMode? = nil
    ) {
        self.selectedAgentCode = selectedAgentCode
        self.agentListSnapshot = agentListSnapshot
        self.agentsByCode = agentsByCode
        self.moduleChainsByAgent = moduleChainsByAgent
        self.disabledHarnessIDsByAgent = disabledHarnessIDsByAgent
        self.harnessRibbonSnapshotsByKind = harnessRibbonSnapshotsByKind
        self.mcpRibbonSnapshot = mcpRibbonSnapshot
        self.activeStickyModeByAgent = activeStickyModeByAgent
        self.localPermissionMode = localPermissionMode
    }
}

/// Полный слепок состояния правой панели Inspector для сессии разговора.
package struct SessionInspectorSnapshot: Sendable, Equatable, Hashable, Codable {
    package var selectedTabRawValue: String
    package var selectedLogCriterionRawValue: String?
    package var selectedChangeCriterionRawValue: String?
    package var selectedArtifactCriterionRawValue: String?
    package var collapsedChangeDirectories: [String]
    package var collapsedArtifactCategories: [String]

    package init(
        selectedTabRawValue: String,
        selectedLogCriterionRawValue: String? = nil,
        selectedChangeCriterionRawValue: String? = nil,
        selectedArtifactCriterionRawValue: String? = nil,
        collapsedChangeDirectories: [String] = [],
        collapsedArtifactCategories: [String] = []
    ) {
        self.selectedTabRawValue = selectedTabRawValue
        self.selectedLogCriterionRawValue = selectedLogCriterionRawValue
        self.selectedChangeCriterionRawValue = selectedChangeCriterionRawValue
        self.selectedArtifactCriterionRawValue = selectedArtifactCriterionRawValue
        self.collapsedChangeDirectories = collapsedChangeDirectories
        self.collapsedArtifactCategories = collapsedArtifactCategories
    }
}

/// Метаданные сессии разговора на диске для индексации в боковом меню и восстановления состояния интерфейса.
package struct AgentSessionManifest: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let sessionID: UUID
    package var title: String
    package let createdAt: Date
    package var updatedAt: Date
    package var authority: WorkspaceAuthority
    package var activeAgentCodes: [String]
    package var projectID: UUID?
    package var isPinned: Bool
    package var isArchived: Bool
    package var isUnread: Bool
    package var isCustomTitle: Bool
    package var workspaceSnapshot: SessionWorkspaceSnapshot?
    package var inspectorSnapshot: SessionInspectorSnapshot?
    package var logsClearedAt: Date?
    package var securityAuditClearedAt: Date?

    package var id: UUID {
        sessionID
    }

    package var hasCustomWorkspaceOrInspectorState: Bool {
        workspaceSnapshot != nil || inspectorSnapshot != nil
    }

    /// Проверяет принадлежность сессии проекту по `projectID` или по нормализованному пути корня (для не-`Scratch`
    /// сессий без `projectID`).
    package func belongsToProject(id targetProjectID: UUID, rootDirectoryPath: String?) -> Bool {
        if projectID == targetProjectID {
            return true
        }
        guard projectID == nil,
              !authority.mode.isScratch,
              let rootDirectoryPath else {
            return false
        }
        return URL(fileURLWithPath: authority.projectRootDirectoryPath).standardizedFileURL.path
            == URL(fileURLWithPath: rootDirectoryPath).standardizedFileURL.path
    }

    package init(
        sessionID: UUID,
        title: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        authority: WorkspaceAuthority,
        activeAgentCodes: [String] = [AgentInstanceID.defaultRoot.code],
        projectID: UUID? = nil,
        isPinned: Bool = false,
        isArchived: Bool = false,
        isUnread: Bool = false,
        isCustomTitle: Bool = false,
        workspaceSnapshot: SessionWorkspaceSnapshot? = nil,
        inspectorSnapshot: SessionInspectorSnapshot? = nil,
        logsClearedAt: Date? = nil,
        securityAuditClearedAt: Date? = nil
    ) {
        self.sessionID = sessionID
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.authority = authority
        self.activeAgentCodes = activeAgentCodes
        self.projectID = projectID
        self.isPinned = isPinned
        self.isArchived = isArchived
        self.isUnread = isUnread
        self.isCustomTitle = isCustomTitle
        self.workspaceSnapshot = workspaceSnapshot
        self.inspectorSnapshot = inspectorSnapshot
        self.logsClearedAt = logsClearedAt
        self.securityAuditClearedAt = securityAuditClearedAt
    }
}
