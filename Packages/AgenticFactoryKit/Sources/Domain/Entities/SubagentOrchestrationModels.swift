// ABOUTME: Domain/Entities/SubagentOrchestrationModels.swift
// ROLE: Декларативные спецификации ролей саб-агентов, запросы делегирования и слепки рабочего контекста.
// BOUNDARIES: Запрещены циклы исполнения саб-агентов (ReAct-луп) и создание процессов.
// CONTEXT: Спецификации ролей агентов, запросы порождения исполнителей и фиксация изменённых ими файлов.

import Foundation

// MARK: - Токены оркестрации саб-агентов

/// Непереводимые канонические константы идентификаторов ролей и параметров отряда.
package enum SubagentOrchestrationTokens: Sendable {
    package static let roleIDPrefix = "system.harness.role."
    package static let orchestratorRoleSlug = "orchestrator"
    package static let workerFallbackSlugPrefix = "worker-"

    package static let orchestratorPromptTemplateName = "system-harness-orchestrator-prompt"
    package static let fallbackSubagentPromptTemplateName = "system-harness-subagent-prompt"

    package static let mainAgentIndentationLevel: Int = 0
    package static let subagentIndentationLevel: Int = 1

    package static let defaultOrchestratorContextGraphDepth: Int = 2
    package static let defaultSubagentContextGraphDepth: Int = 1
    package static let defaultFastSubagentMaxIterations: Int = 10
    package static let initialStepIndex: Int = 1
}

// MARK: - Политика доступа к MCP-инструментам

/// Политика фильтрации внешних MCP-коннекторов и инструментов для роли в отряде.
package enum SubagentMCPAccessPolicy: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case none
    case readOnly = "read_only"
    case inherited

    package var id: String {
        rawValue
    }

    package var allowsMCPAccess: Bool {
        self != .none
    }

    package var allowsMutatingMCPTools: Bool {
        self == .inherited
    }
}

// MARK: - Декларативная спецификация роли агента

/// Полная декларативная спецификация роли агента отряда (`[MA]` или `[SA-N]`).
package struct SystemHarnessAgentRoleSpec: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let actorTag: AgentActorTag
    package let roleSlug: String
    package let displayName: String
    package let indentationLevel: Int
    package let description: String
    package let promptTemplateName: String
    package let allowedToolKinds: [AgentToolKind]
    package let enabledCommandKinds: [AgentHarnessCommandKind]
    package let mcpAccessPolicy: SubagentMCPAccessPolicy
    package let filesystemWriteAllowed: Bool
    package let includesContextGraphIndex: Bool
    package let maxContextGraphDepth: Int
    package let maxReActIterations: Int

    package init(
        id: String,
        actorTag: AgentActorTag,
        roleSlug: String,
        displayName: String,
        indentationLevel: Int = SubagentOrchestrationTokens.subagentIndentationLevel,
        description: String,
        promptTemplateName: String,
        allowedToolKinds: [AgentToolKind],
        enabledCommandKinds: [AgentHarnessCommandKind] = [],
        mcpAccessPolicy: SubagentMCPAccessPolicy = .readOnly,
        filesystemWriteAllowed: Bool = false,
        includesContextGraphIndex: Bool = false,
        maxContextGraphDepth: Int = SubagentOrchestrationTokens.defaultSubagentContextGraphDepth,
        maxReActIterations: Int = AgentToolTokens.maxReActIterations
    ) {
        self.id = id
        self.actorTag = actorTag
        self.roleSlug = roleSlug
        self.displayName = displayName
        self.indentationLevel = max(0, indentationLevel)
        self.description = description
        self.promptTemplateName = promptTemplateName
        self.allowedToolKinds = allowedToolKinds
        self.enabledCommandKinds = enabledCommandKinds
        self.mcpAccessPolicy = mcpAccessPolicy
        self.filesystemWriteAllowed = filesystemWriteAllowed
        self.includesContextGraphIndex = includesContextGraphIndex
        self.maxContextGraphDepth = max(0, maxContextGraphDepth)
        self.maxReActIterations = max(SubagentOrchestrationTokens.initialStepIndex, maxReActIterations)
    }

    /// Вычисляет декларативные флаги возможностей паспорта `AgentCapabilityFlags`.
    package var capabilityFlags: AgentCapabilityFlags {
        AgentCapabilityFlags(
            streamingSupported: true,
            subagentSpawningSupported: allowedToolKinds.contains(.delegateSubagent)
                || enabledCommandKinds.contains(.delegateSubagent)
                || enabledCommandKinds.contains(.spawnSubagent),
            harnessMutationSupported: enabledCommandKinds.contains(.proposeHarnessEdit),
            sandboxExecutionSupported: allowedToolKinds.contains(.runCommand)
        )
    }

    /// Маппит разрешённые команды роли в дескрипторы манифеста через `SystemHarnessProviding`.
    package func makeCommandDescriptors(
        using harnessProvider: any SystemHarnessProviding
    ) -> [AgentHarnessCommandDescriptor] {
        enabledCommandKinds.map { kind in
            AgentHarnessCommandDescriptor(
                id: kind.rawValue,
                summary: harnessProvider.commandSummary(for: kind),
                isEnabled: true
            )
        }
    }

    /// Синтезирует безопасную роленезависимую спецификацию по умолчанию.
    package static func defaultFallbackSpec(
        for actorTag: AgentActorTag,
        description: String = "",
        allowedToolKinds: [AgentToolKind]? = nil,
        enabledCommandKinds: [AgentHarnessCommandKind]? = nil,
        maxReActIterations: Int? = nil
    ) -> SystemHarnessAgentRoleSpec {
        switch actorTag {
        case .mainAgent:
            let tools = allowedToolKinds ?? AgentToolKind.allCases.filter { !$0.isBrowserTool }
            let commands = enabledCommandKinds ?? AgentHarnessCommandKind.allCases.filter { !$0.isBrowserCommand }
            return SystemHarnessAgentRoleSpec(
                id: "\(SubagentOrchestrationTokens.roleIDPrefix)\(SubagentOrchestrationTokens.orchestratorRoleSlug)",
                actorTag: .mainAgent,
                roleSlug: SubagentOrchestrationTokens.orchestratorRoleSlug,
                displayName: AgentActorTag.defaultMainAgentRoleTitle,
                indentationLevel: SubagentOrchestrationTokens.mainAgentIndentationLevel,
                description: description,
                promptTemplateName: SubagentOrchestrationTokens.orchestratorPromptTemplateName,
                allowedToolKinds: tools,
                enabledCommandKinds: commands,
                mcpAccessPolicy: .inherited,
                filesystemWriteAllowed: true,
                includesContextGraphIndex: true,
                maxContextGraphDepth: SubagentOrchestrationTokens.defaultOrchestratorContextGraphDepth,
                maxReActIterations: maxReActIterations ?? AgentToolTokens.maxReActIterations
            )

        case let .subAgent(index):
            let clampedIndex = max(1, index)
            let slug = "\(SubagentOrchestrationTokens.workerFallbackSlugPrefix)\(clampedIndex)"
            let tools = allowedToolKinds ?? [.readFile, .searchCodebase, .queryContext]
            let commands = enabledCommandKinds ?? [.readFile, .searchCodebase, .queryContext]
            return SystemHarnessAgentRoleSpec(
                id: "\(SubagentOrchestrationTokens.roleIDPrefix)\(slug)",
                actorTag: actorTag,
                roleSlug: slug,
                displayName: actorTag.defaultRoleTitle,
                indentationLevel: SubagentOrchestrationTokens.subagentIndentationLevel,
                description: description,
                promptTemplateName: SubagentOrchestrationTokens.fallbackSubagentPromptTemplateName,
                allowedToolKinds: tools,
                enabledCommandKinds: commands,
                mcpAccessPolicy: .readOnly,
                filesystemWriteAllowed: false,
                includesContextGraphIndex: false,
                maxContextGraphDepth: SubagentOrchestrationTokens.defaultSubagentContextGraphDepth,
                maxReActIterations: maxReActIterations ?? SubagentOrchestrationTokens.defaultFastSubagentMaxIterations
            )
        }
    }
}

// MARK: - Запрос делегирования задачи саб-агенту

/// Валидированный запрос `[MA] -> [SA-N]` от инструмента `delegate_subagent`.
package struct SubagentDelegationRequest: Codable, Sendable, Equatable, Hashable {
    package let targetAgent: AgentActorTag
    package let roleSlug: String
    package let objective: String
    package let targetContextNodeIDs: [String]
    package let allowedRelativePaths: [String]
    package let resetContext: Bool

    package init(
        targetAgent: AgentActorTag,
        roleSlug: String,
        objective: String,
        targetContextNodeIDs: [String] = [],
        allowedRelativePaths: [String] = [],
        resetContext: Bool = false
    ) {
        self.targetAgent = targetAgent
        self.roleSlug = roleSlug
        self.objective = objective
        self.targetContextNodeIDs = targetContextNodeIDs
        self.allowedRelativePaths = allowedRelativePaths
        self.resetContext = resetContext
    }
}

// MARK: - Слепок рабочего контекста саб-агента

/// Запись о прочитанном или изменённом файле в активном окне памяти саб-агента.
package struct SubagentTouchedFileEntry: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let relativePath: String
    package let wasModified: Bool
    package let estimatedTokens: Int

    package var id: String {
        relativePath
    }

    package init(
        relativePath: String,
        wasModified: Bool = false,
        estimatedTokens: Int = 0
    ) {
        self.relativePath = relativePath
        self.wasModified = wasModified
        self.estimatedTokens = max(0, estimatedTokens)
    }
}

/// Неизменяемый слепок активного рабочего контекста саб-агента.
package struct SubagentWorkingContextSnapshot: Codable, Sendable, Equatable, Hashable {
    package static let empty = SubagentWorkingContextSnapshot()

    package let activeBrief: String?
    package let recommendedNodeIDs: [String]
    package let queriedNodeIDs: [String]
    package let touchedFiles: [SubagentTouchedFileEntry]
    package let estimatedWindowTokens: Int

    package init(
        activeBrief: String? = nil,
        recommendedNodeIDs: [String] = [],
        queriedNodeIDs: [String] = [],
        touchedFiles: [SubagentTouchedFileEntry] = [],
        estimatedWindowTokens: Int = 0
    ) {
        self.activeBrief = activeBrief
        self.recommendedNodeIDs = recommendedNodeIDs
        self.queriedNodeIDs = queriedNodeIDs
        self.touchedFiles = touchedFiles
        self.estimatedWindowTokens = max(0, estimatedWindowTokens)
    }

    /// Показывает, пуст ли рабочий контекст саб-агента.
    package var isEmpty: Bool {
        (activeBrief?.trimmedNonEmpty == nil)
            && recommendedNodeIDs.isEmpty
            && queriedNodeIDs.isEmpty
            && touchedFiles.isEmpty
            && estimatedWindowTokens == 0
    }
}
