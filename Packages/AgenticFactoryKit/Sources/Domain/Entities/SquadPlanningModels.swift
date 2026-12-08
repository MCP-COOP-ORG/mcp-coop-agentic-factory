// ABOUTME: Domain/Entities/SquadPlanningModels.swift
// ROLE: Модели делегирования задач, плана состава отряда и результатов поиска чертежей ролей.
// BOUNDARIES: Запрещены сервисы оркестрации, файловый I/O и зависимости от UI.
// CONTEXT: Контракты планирования команды агентов, передачи параметров навыков и поиска ролей в SystemHarness.

package import Foundation

// MARK: - Спецификация делегирования агенту

/// Валидированная спецификация делегирования подзадачи дочернему агенту.
package struct AgentDelegationSpec: Codable, Sendable, Equatable, Hashable {
    package let targetAgentID: AgentInstanceID
    package let roleSlug: String
    package let objective: String
    package let targetContextNodeIDs: [String]
    package let allowedRelativePaths: [String]
    package let inputHandoffIDs: [HandoffID]
    package let verifierAgentID: AgentInstanceID?
    package let workspaceMode: AgentWorkspaceIsolationMode
    package let skillParameters: [String: String]
    package let resetContext: Bool

    package init(
        targetAgentID: AgentInstanceID,
        roleSlug: String,
        objective: String,
        targetContextNodeIDs: [String] = [],
        allowedRelativePaths: [String] = [],
        inputHandoffIDs: [HandoffID] = [],
        verifierAgentID: AgentInstanceID? = nil,
        workspaceMode: AgentWorkspaceIsolationMode = .sharedDisjointPaths,
        skillParameters: [String: String] = [:],
        resetContext: Bool = false
    ) {
        self.targetAgentID = targetAgentID
        self.roleSlug = roleSlug
        self.objective = objective
        self.targetContextNodeIDs = targetContextNodeIDs
        self.allowedRelativePaths = allowedRelativePaths
        self.inputHandoffIDs = inputHandoffIDs
        self.verifierAgentID = verifierAgentID
        self.workspaceMode = workspaceMode
        self.skillParameters = skillParameters
        self.resetContext = resetContext
    }
}

// MARK: - План штата отряда

/// Описание одного планируемого участника отряда в плане выполнения задачи.
package struct SquadPlanMemberSpec: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: AgentInstanceID
    package let roleSlug: String
    package let displayName: String
    package let department: AgentDepartmentKind
    package let parentAgentID: AgentInstanceID
    package let objectiveSummary: String
    package let allowedRelativePaths: [String]
    package let workspaceMode: AgentWorkspaceIsolationMode

    package init(
        id: AgentInstanceID,
        roleSlug: String,
        displayName: String,
        department: AgentDepartmentKind,
        parentAgentID: AgentInstanceID,
        objectiveSummary: String,
        allowedRelativePaths: [String] = [],
        workspaceMode: AgentWorkspaceIsolationMode = .sharedDisjointPaths
    ) {
        self.id = id
        self.roleSlug = roleSlug
        self.displayName = displayName
        self.department = department
        self.parentAgentID = parentAgentID
        self.objectiveSummary = objectiveSummary
        self.allowedRelativePaths = allowedRelativePaths
        self.workspaceMode = workspaceMode
    }
}

/// Утверждаемый план состава и прогресса команды агентов в текущей сессии.
package struct SquadPlanRoster: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: UUID
    package let title: String
    package let members: [SquadPlanMemberSpec]
    package let isApprovedByUser: Bool
    package let updatedAt: Date

    package init(
        id: UUID = UUID(),
        title: String,
        members: [SquadPlanMemberSpec] = [],
        isApprovedByUser: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.members = members
        self.isApprovedByUser = isApprovedByUser
        self.updatedAt = updatedAt
    }
}

// MARK: - Результат in-memory поиска чертежей ролей

/// Компактная 1-строчная карточка роли из `search_role_blueprints` (инкапсуляция внутренних промптов и скиллов).
package struct RoleBlueprintSearchResult: Identifiable, Codable, Sendable, Equatable, Hashable {
    package var id: String {
        roleSlug
    }

    package let roleSlug: String
    package let displayName: String
    package let department: AgentDepartmentKind
    package let accessSummary: String
    package let summary: String

    package init(
        roleSlug: String,
        displayName: String,
        department: AgentDepartmentKind,
        accessSummary: String,
        summary: String
    ) {
        self.roleSlug = roleSlug
        self.displayName = displayName
        self.department = department
        self.accessSummary = accessSummary
        self.summary = summary
    }
}
