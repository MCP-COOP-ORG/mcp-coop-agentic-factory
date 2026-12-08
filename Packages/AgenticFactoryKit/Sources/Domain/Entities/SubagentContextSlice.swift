// ABOUTME: Domain/Entities/SubagentContextSlice.swift
// ROLE: Пакет инкапсулированного контекста задачи для запуска экземпляра агента в дереве отчётности.
// BOUNDARIES: Запрещены сервисы рантайма, legacy-фолбэки декодирования и шина событий JSONL.
// CONTEXT: Изолированный срез контекста родительской сессии, передаваемый агенту при делегировании задачи.

package import Foundation

/// Строго ограниченный срез контекста, передаваемый дочернему экземпляру агента при делегировании.
package struct SubagentContextSlice: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let parentSessionID: UUID
    package let parentEventID: UUID
    package let agentID: AgentInstanceID
    package let parentAgentID: AgentInstanceID?
    package let depth: Int
    package let roleSlug: String
    package let taskGoal: String
    package let allowedRelativePaths: [String]
    package let isolatedWorktreePath: String?
    package let targetContextNodeIDs: [String]
    package let inboundHandoffIDs: [HandoffID]
    package let outboundHandoffIDs: [HandoffID]
    package let skillParameters: [String: String]
    package let lifecycleState: AgentLifecycleState
    package let resetContext: Bool

    package init(
        id: UUID = UUID(),
        parentSessionID: UUID,
        parentEventID: UUID,
        agentID: AgentInstanceID,
        parentAgentID: AgentInstanceID? = .defaultRoot,
        depth: Int = 1,
        roleSlug: String? = nil,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        isolatedWorktreePath: String? = nil,
        targetContextNodeIDs: [String] = [],
        inboundHandoffIDs: [HandoffID] = [],
        outboundHandoffIDs: [HandoffID] = [],
        skillParameters: [String: String] = [:],
        lifecycleState: AgentLifecycleState = .working,
        resetContext: Bool = false
    ) {
        self.id = id
        self.parentSessionID = parentSessionID
        self.parentEventID = parentEventID
        self.agentID = agentID
        self.parentAgentID = parentAgentID
        self.depth = max(0, depth)
        self.roleSlug = roleSlug ?? agentID.roleSlug
        self.taskGoal = taskGoal
        self.allowedRelativePaths = allowedRelativePaths
        self.isolatedWorktreePath = isolatedWorktreePath
        self.targetContextNodeIDs = targetContextNodeIDs
        self.inboundHandoffIDs = inboundHandoffIDs
        self.outboundHandoffIDs = outboundHandoffIDs
        self.skillParameters = skillParameters
        self.lifecycleState = lifecycleState
        self.resetContext = resetContext
    }
}
