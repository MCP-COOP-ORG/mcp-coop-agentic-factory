// ABOUTME: Domain/Entities/SubagentContextSlice.swift
// ROLE: Пакет инкапсулированного контекста задачи для изолированного запуска саб-агента.
// BOUNDARIES: Запрещены сервисы рантайма и шина событий JSONL.
// CONTEXT: Изолированный срез контекста родительской сессии, передаваемый саб-агенту при делегировании задачи.

package import Foundation

/// Строго ограниченный срез контекста, передаваемый от главного агента к саб-агенту.
package struct SubagentContextSlice: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: UUID
    package let parentSessionID: UUID
    package let parentEventID: UUID
    package let parentActorTag: AgentActorTag
    package let targetSubagentTag: AgentActorTag
    package let taskGoal: String
    package let allowedRelativePaths: [String]
    package let isolatedWorktreePath: String?
    package let targetContextNodeIDs: [String]
    package let resetContext: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case parentSessionID
        case parentEventID
        case parentActorTag
        case targetSubagentTag
        case taskGoal
        case allowedRelativePaths
        case isolatedWorktreePath
        case targetContextNodeIDs
        case resetContext
    }

    package init(
        id: UUID = UUID(),
        parentSessionID: UUID,
        parentEventID: UUID,
        parentActorTag: AgentActorTag = .mainAgent,
        targetSubagentTag: AgentActorTag,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        isolatedWorktreePath: String? = nil,
        targetContextNodeIDs: [String] = [],
        resetContext: Bool = false
    ) {
        self.id = id
        self.parentSessionID = parentSessionID
        self.parentEventID = parentEventID
        self.parentActorTag = parentActorTag
        self.targetSubagentTag = targetSubagentTag
        self.taskGoal = taskGoal
        self.allowedRelativePaths = allowedRelativePaths
        self.isolatedWorktreePath = isolatedWorktreePath
        self.targetContextNodeIDs = targetContextNodeIDs
        self.resetContext = resetContext
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.parentSessionID = try container.decode(UUID.self, forKey: .parentSessionID)
        self.parentEventID = try container.decode(UUID.self, forKey: .parentEventID)
        self.parentActorTag = try container.decodeIfPresent(AgentActorTag.self, forKey: .parentActorTag) ?? .mainAgent
        self.targetSubagentTag = try container.decode(AgentActorTag.self, forKey: .targetSubagentTag)
        self.taskGoal = try container.decode(String.self, forKey: .taskGoal)
        self.allowedRelativePaths = try container.decodeIfPresent([String].self, forKey: .allowedRelativePaths) ?? []
        self.isolatedWorktreePath = try container.decodeIfPresent(String.self, forKey: .isolatedWorktreePath)
        self.targetContextNodeIDs = try container.decodeIfPresent([String].self, forKey: .targetContextNodeIDs) ?? []
        self.resetContext = try container.decodeIfPresent(Bool.self, forKey: .resetContext) ?? false
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(parentSessionID, forKey: .parentSessionID)
        try container.encode(parentEventID, forKey: .parentEventID)
        try container.encode(parentActorTag, forKey: .parentActorTag)
        try container.encode(targetSubagentTag, forKey: .targetSubagentTag)
        try container.encode(taskGoal, forKey: .taskGoal)
        try container.encode(allowedRelativePaths, forKey: .allowedRelativePaths)
        try container.encodeIfPresent(isolatedWorktreePath, forKey: .isolatedWorktreePath)
        if !targetContextNodeIDs.isEmpty {
            try container.encode(targetContextNodeIDs, forKey: .targetContextNodeIDs)
        }
        if resetContext {
            try container.encode(resetContext, forKey: .resetContext)
        }
    }
}
