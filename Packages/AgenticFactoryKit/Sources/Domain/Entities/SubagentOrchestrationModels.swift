// ABOUTME: Domain/Entities/SubagentOrchestrationModels.swift
// ROLE: Декларативные спецификации ролей агентов, запросы делегирования и слепки рабочего контекста.
// BOUNDARIES: Запрещены циклы исполнения агентов (ReAct-луп), legacy-аббревиатуры и создание процессов.
// CONTEXT: Спецификации чертежей ролей SystemHarness и фиксация активного контекста экземпляров агентов.

import Foundation

// MARK: - Токены оркестрации ролей

/// Непереводимые канонические константы идентификаторов ролей и параметров отряда.
package enum SubagentOrchestrationTokens: Sendable {
    package static let roleIDPrefix = "system.harness.role."
    package static let coordinatorRoleSlug = AgentInstanceID.defaultRootRoleSlug

    package static let coordinatorPromptTemplateName = "system-harness-coordinator-prompt"
    package static let fallbackSubagentPromptTemplateName = "system-harness-subagent-prompt"

    package static let defaultCoordinatorContextGraphDepth: Int = 2
    package static let defaultSubagentContextGraphDepth: Int = 1
    package static let defaultFastSubagentMaxIterations: Int = AgentToolTokens.maxExecutionNodeIterations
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

/// Полная декларативная спецификация чертежа роли агента из каталога `SystemHarness`.
package struct SystemHarnessAgentRoleSpec: Identifiable, Codable, Sendable, Equatable, Hashable {
    package let id: String
    package let roleSlug: String
    package let displayName: String
    package let department: AgentDepartmentKind
    package let summary: String
    package let promptTemplateName: String
    package let allowedToolKinds: [AgentToolKind]
    package let enabledCommandKinds: [AgentHarnessCommandKind]
    package let mcpAccessPolicy: SubagentMCPAccessPolicy
    package let filesystemWriteAllowed: Bool
    package let includesContextGraphIndex: Bool
    package let maxContextGraphDepth: Int
    package let maxReActIterations: Int
    package let parentRoleSlug: String?
    package let workflowID: AgentWorkflowID?

    package init(
        id: String,
        roleSlug: String,
        displayName: String,
        department: AgentDepartmentKind = .engineering,
        summary: String,
        promptTemplateName: String,
        allowedToolKinds: [AgentToolKind],
        enabledCommandKinds: [AgentHarnessCommandKind] = [],
        mcpAccessPolicy: SubagentMCPAccessPolicy = .readOnly,
        filesystemWriteAllowed: Bool = false,
        includesContextGraphIndex: Bool = false,
        maxContextGraphDepth: Int = SubagentOrchestrationTokens.defaultSubagentContextGraphDepth,
        maxReActIterations: Int = AgentToolTokens.maxReActIterations,
        parentRoleSlug: String? = nil,
        workflowID: AgentWorkflowID? = nil
    ) {
        self.id = id
        self.roleSlug = roleSlug
        self.displayName = displayName
        self.department = department
        self.summary = summary
        self.promptTemplateName = promptTemplateName
        self.allowedToolKinds = allowedToolKinds
        self.enabledCommandKinds = enabledCommandKinds
        self.mcpAccessPolicy = mcpAccessPolicy
        self.filesystemWriteAllowed = filesystemWriteAllowed
        self.includesContextGraphIndex = includesContextGraphIndex
        self.maxContextGraphDepth = max(0, maxContextGraphDepth)
        self.maxReActIterations = max(SubagentOrchestrationTokens.initialStepIndex, maxReActIterations)
        self.parentRoleSlug = parentRoleSlug
        self.workflowID = workflowID
    }

    /// Возвращает копию спецификации с разрешённым `workflowID`.
    package func withWorkflowID(_ resolvedWorkflowID: AgentWorkflowID?) -> SystemHarnessAgentRoleSpec {
        guard resolvedWorkflowID != workflowID else {
            return self
        }
        return SystemHarnessAgentRoleSpec(
            id: id,
            roleSlug: roleSlug,
            displayName: displayName,
            department: department,
            summary: summary,
            promptTemplateName: promptTemplateName,
            allowedToolKinds: allowedToolKinds,
            enabledCommandKinds: enabledCommandKinds,
            mcpAccessPolicy: mcpAccessPolicy,
            filesystemWriteAllowed: filesystemWriteAllowed,
            includesContextGraphIndex: includesContextGraphIndex,
            maxContextGraphDepth: maxContextGraphDepth,
            maxReActIterations: maxReActIterations,
            parentRoleSlug: parentRoleSlug,
            workflowID: resolvedWorkflowID
        )
    }

    /// Компактное описание уровня доступа роли для `search_role_blueprints`.
    package var accessSummary: String {
        var parts: [String] = [filesystemWriteAllowed ? "read-write" : "read-only"]
        if allowedToolKinds.contains(.runCommand) {
            parts.append("shell")
        }
        if allowedToolKinds.contains(where: \.isBrowserTool) {
            parts.append("browser")
        }
        parts.append("mcp:\(mcpAccessPolicy.rawValue)")
        return parts.joined(separator: ", ")
    }

    /// Проецирует спецификацию роли в 1-строчную карточку результата поиска `RoleBlueprintSearchResult`.
    package func makeSearchResult() -> RoleBlueprintSearchResult {
        RoleBlueprintSearchResult(
            roleSlug: roleSlug,
            displayName: displayName,
            department: department,
            accessSummary: accessSummary,
            summary: summary
        )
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

    /// Синтезирует безопасную спецификацию по умолчанию для указанного `roleSlug`.
    package static func defaultFallbackSpec(
        forRoleSlug roleSlug: String,
        summary: String = "",
        allowedToolKinds: [AgentToolKind]? = nil,
        enabledCommandKinds: [AgentHarnessCommandKind]? = nil,
        maxReActIterations: Int? = nil
    ) -> SystemHarnessAgentRoleSpec {
        let isCoordinator = roleSlug == SubagentOrchestrationTokens.coordinatorRoleSlug
        if isCoordinator {
            let tools = allowedToolKinds ?? AgentToolKind.allCases.filter { !$0.isBrowserTool }
            let commands = enabledCommandKinds ?? AgentHarnessCommandKind.allCases.filter { !$0.isBrowserCommand }
            return SystemHarnessAgentRoleSpec(
                id: "\(SubagentOrchestrationTokens.roleIDPrefix)\(roleSlug)",
                roleSlug: roleSlug,
                displayName: AgentInstanceID.formatRoleTitle(from: roleSlug),
                department: .coordination,
                summary: summary,
                promptTemplateName: SubagentOrchestrationTokens.coordinatorPromptTemplateName,
                allowedToolKinds: tools,
                enabledCommandKinds: commands,
                mcpAccessPolicy: .inherited,
                filesystemWriteAllowed: true,
                includesContextGraphIndex: true,
                maxContextGraphDepth: SubagentOrchestrationTokens.defaultCoordinatorContextGraphDepth,
                maxReActIterations: maxReActIterations ?? AgentToolTokens.maxReActIterations
            )
        }

        let tools = allowedToolKinds ?? [.readFile, .searchCodebase, .queryContext, .completeHandoff]
        let commands = enabledCommandKinds ?? [.readFile, .searchCodebase, .queryContext, .completeHandoff]
        return SystemHarnessAgentRoleSpec(
            id: "\(SubagentOrchestrationTokens.roleIDPrefix)\(roleSlug)",
            roleSlug: roleSlug,
            displayName: AgentInstanceID.formatRoleTitle(from: roleSlug),
            department: .researchAndDiscovery,
            summary: summary,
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

// MARK: - Слепок рабочего контекста экземпляра агента

/// Запись о прочитанном или изменённом файле в активном окне памяти агента.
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

/// Неизменяемый слепок активного рабочего контекста экземпляра агента.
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

    /// Показывает, пуст ли рабочий контекст агента.
    package var isEmpty: Bool {
        (activeBrief?.trimmedNonEmpty == nil)
            && recommendedNodeIDs.isEmpty
            && queriedNodeIDs.isEmpty
            && touchedFiles.isEmpty
            && estimatedWindowTokens == 0
    }
}
