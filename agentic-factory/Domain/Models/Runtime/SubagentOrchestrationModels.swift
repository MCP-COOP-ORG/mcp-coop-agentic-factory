//
//  SubagentOrchestrationModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели декларативного отряда резидентных саб-агентов (Explorer, Implementer, Reviewer), стейт-машины жизненного цикла (Sleep / Working / Standby / Stopped), политик доступа MCP, запросов делегирования и снимков активной памяти (SDD AC-1..AC-4, AC-6, AC-8, AC-10, AC-11 / Clean Architecture / SOLID / DRY / Sendable / Zero Magic)
//

import Foundation

// MARK: - Централизованные доменные токены оркестрации саб-агентов (Single Source of Truth / Zero Magic)

/// Непереводимые канонические константы идентификаторов ролей и дефолтных параметров резидентного отряда агентов (`AC-1`, `AC-8`, `AC-10`).
nonisolated public enum SubagentOrchestrationTokens: Sendable {
    public static let roleIDPrefix = "system.harness.role."
    public static let orchestratorRoleSlug = "orchestrator"
    public static let workerFallbackSlugPrefix = "worker-"

    public static let orchestratorPromptTemplateName = "system-harness-orchestrator-prompt"
    public static let fallbackSubagentPromptTemplateName = "system-harness-subagent-prompt"

    public static let mainAgentIndentationLevel: Int = 0
    public static let subagentIndentationLevel: Int = 1

    public static let defaultOrchestratorContextGraphDepth: Int = 2
    public static let defaultSubagentContextGraphDepth: Int = 1
    public static let defaultFastSubagentMaxIterations: Int = 10
}

// MARK: - Стейт-машина жизненного цикла резидентного саб-агента (AC-3, AC-5, AC-6)

/// Состояние жизненного цикла резидентного саб-агента в рамках сессии чата (`sleeping -> working -> standby | stopped -> sleeping` — `AC-3`).
/// Позволяет гранулярно управлять остановкой (`Stop`) и сбросом тёплой памяти (`Sleep`) без удаления агента из ростера.
nonisolated public enum SubagentLifecycleState: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    /// Холодный старт чата или состояние после ручного/декларативного сброса памяти (`0 tok`, `Context (0)`).
    case sleeping = "sleeping"
    /// Саб-агент активно выполняет делегированную задачу в изолированном цикле `Loop`.
    case working = "working"
    /// Саб-агент завершил хотя бы один ход и удерживает тёплую изолированную память и горячий серверный `KV-cache`.
    case standby = "standby"
    /// Выполнение саб-агента было принудительно остановлено пользователем посередине хода.
    case stopped = "stopped"

    public var id: String { rawValue }

    /// Признак активного выполнения задачи в данный момент (`.working`).
    public var isWorking: Bool {
        self == .working
    }

    /// Признак того, что саб-агент уже пробуждался и удерживает непустой контекст сессии (`.working`, `.standby`, `.stopped` — `AC-6`, `AC-10`).
    public var hasWarmMemory: Bool {
        switch self {
        case .sleeping:
            return false
        case .working, .standby, .stopped:
            return true
        }
    }

    /// Разрешена ли точечная остановка `Stop` только для этого саб-агента (`AC-3`, `AC-5`).
    public var canStop: Bool {
        self == .working
    }

    /// Разрешён ли перевод обратно в `.sleeping` со сбросом памяти и ветки кэша (`Sleep (Reset Memory)` — `AC-3`, `AC-5`).
    public var canResetToSleep: Bool {
        switch self {
        case .standby, .stopped:
            return true
        case .sleeping, .working:
            return false
        }
    }
}

// MARK: - Политика наследования MCP-инструментов для роли агента (AC-8, AC-9)

/// Политика фильтрации внешних MCP-коннекторов и инструментов для конкретной роли в отряде (`AC-8`, `AC-9`).
nonisolated public enum SubagentMCPAccessPolicy: String, Codable, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    /// MCP-серверы и их инструменты полностью скрыты от данной роли.
    case none = "none"
    /// Разрешены только безопасные read-only инструменты и ресурсы активных MCP-серверов (`Explorer`, `Reviewer`).
    case readOnly = "read_only"
    /// Наследуются все активные MCP-инструменты сессии, включая мутирующие (`Orchestrator`, `Implementer`).
    case inherited = "inherited"

    public var id: String { rawValue }

    /// Показывает, имеет ли роль доступ хотя бы к read-only MCP-инструментам.
    public var allowsMCPAccess: Bool {
        self != .none
    }

    /// Показывает, разрешены ли мутирующие вызовы внешних MCP-серверов.
    public var allowsMutatingMCPTools: Bool {
        self == .inherited
    }
}

// MARK: - Декларативная спецификация роли агента из SystemHarness (AC-1, AC-8, AC-10)

/// Полная декларативная спецификация роли агента отряда (`[MA]` или `[SA-N]`), загружаемая из `SystemHarness/Dataset/system-harness-catalog.json` (`AC-1`).
/// Исключает хардкод ролей, прав записи, глубины `.context/` и списков инструментов в `Core` и `Features`.
nonisolated public struct SystemHarnessAgentRoleSpec: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let actorTag: AgentActorTag
    public let roleSlug: String
    public let displayName: String
    public let indentationLevel: Int
    public let description: String
    public let promptTemplateName: String
    public let allowedToolKinds: [AgentToolKind]
    public let enabledCommandKinds: [AgentHarnessCommandKind]
    public let mcpAccessPolicy: SubagentMCPAccessPolicy
    public let filesystemWriteAllowed: Bool
    public let includesContextGraphIndex: Bool
    public let maxContextGraphDepth: Int
    public let maxReActIterations: Int

    public init(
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
        self.maxReActIterations = max(SystemHarnessCognitiveRoutePolicy.initialStepIndex, maxReActIterations)
    }

    /// Вычисляет декларативные флаги возможностей паспорта `AgentCapabilityFlags` напрямую из разрешённых инструментов и команд роли (`100% DRY`).
    public var capabilityFlags: AgentCapabilityFlags {
        AgentCapabilityFlags(
            streamingSupported: true,
            subagentSpawningSupported: allowedToolKinds.contains(.delegateSubagent)
                || enabledCommandKinds.contains(.delegateSubagent)
                || enabledCommandKinds.contains(.spawnSubagent),
            harnessMutationSupported: enabledCommandKinds.contains(.proposeHarnessEdit),
            sandboxExecutionSupported: allowedToolKinds.contains(.runCommand)
        )
    }

    /// Маппит разрешённые команды роли в дескрипторы манифеста через `SystemHarnessProviding` (`100% DRY`).
    public func makeCommandDescriptors(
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

    /// Синтезирует безопасную роленезависимую спецификацию по умолчанию для тестовых моков и необъявленных индексов `SA-N` (`AC-1`, `OCP`, `Zero Hardcoded Roles`).
    public static func defaultFallbackSpec(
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

// MARK: - Типизированный запрос делегирования задачи саб-агенту (AC-4, AC-6, AC-10)

/// Валидированный запрос `[MA] -> [SA-N]` от инструмента `delegate_subagent` (`AC-4`).
nonisolated public struct SubagentDelegationRequest: Codable, Sendable, Equatable, Hashable {
    public let targetAgent: AgentActorTag
    public let roleSlug: String
    public let objective: String
    public let targetContextNodeIDs: [String]
    public let allowedRelativePaths: [String]
    public let resetContext: Bool

    public init(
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

// MARK: - Слепок рабочего контекста и затронутых файлов саб-агента (AC-10, AC-11)

/// Запись о прочитанном или изменённом файле в активном окне памяти саб-агента для вкладки `Context` и `<subagent_memory_footprint>` (`AC-10`, `AC-11`).
nonisolated public struct SubagentTouchedFileEntry: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let relativePath: String
    public let wasModified: Bool
    public let estimatedTokens: Int

    public var id: String { relativePath }

    public init(
        relativePath: String,
        wasModified: Bool = false,
        estimatedTokens: Int = 0
    ) {
        self.relativePath = relativePath
        self.wasModified = wasModified
        self.estimatedTokens = max(0, estimatedTokens)
    }
}

/// Неизменяемый слепок активного рабочего контекста саб-агента для честной отрисовки вкладки `Workspace -> Context` и генерации `<subagent_memory_footprint>` (`AC-10`, `AC-11`).
nonisolated public struct SubagentWorkingContextSnapshot: Codable, Sendable, Equatable, Hashable {
    /// Пустой холодный слепок контекста для спящего саб-агента (`Context (0)`).
    public static let empty = SubagentWorkingContextSnapshot()

    public let activeBrief: String?
    public let recommendedNodeIDs: [String]
    public let queriedNodeIDs: [String]
    public let touchedFiles: [SubagentTouchedFileEntry]
    public let estimatedWindowTokens: Int

    public init(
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

    /// Показывает, пуст ли рабочий контекст саб-агента (используется для рендера `Context (0)` в состоянии `.sleeping`).
    public var isEmpty: Bool {
        (activeBrief?.trimmedNonEmpty == nil)
            && recommendedNodeIDs.isEmpty
            && queriedNodeIDs.isEmpty
            && touchedFiles.isEmpty
            && estimatedWindowTokens == 0
    }
}
