//
//  SystemHarnessContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистые доменные контракты графа инструкций и карты взаимодействий системного харнеса (SystemHarnessBlueprintProtocol) и провайдера системного харнеса (SystemHarnessProviding) (SDD AC-1, AC-4, AC-5 / Clean Architecture / OCP / DIP / Sendable)
//

import Foundation

// MARK: - Узлы графа сборки системного промпта (Instruction Graph Nodes — AC-4)

/// Канонический тип узла в декларативном графе сборки системного промпта агента (`AC-4`).
nonisolated public enum SystemHarnessPromptNode: Sendable, Equatable, Hashable {
    /// Базовая системная идентичность и архитектурная роль агента (`[MA]` или `[SA]`).
    case agentIdentityPrompt
    /// Активные глобальные (`~/.mcp-coop/`) и локальные (проектные) правила `<project_and_global_rules>`.
    case projectAndGlobalRules
    /// XML-каталог активных навыков `<available_skills>` для Progressive Disclosure.
    case progressiveSkillsCatalog
    /// Компактная XML-карта графа контекста в оперативной памяти `<context_graph_index>` (`AC-6`).
    case projectContextGraphIndex
    /// Инструкции по использованию базовых кодинг-инструментов `<tool_use_guidelines>`.
    case toolUseGuidelines(onlyWhenToolsActive: Bool)

    /// Канонический конвейер узлов сборки системного промпта по умолчанию (`100% DRY` между графами `[MA]` и `[SA]`).
    public static let defaultStandardNodes: [SystemHarnessPromptNode] = [
        .agentIdentityPrompt,
        .projectAndGlobalRules,
        .progressiveSkillsCatalog,
        .projectContextGraphIndex,
        .toolUseGuidelines(onlyWhenToolsActive: true)
    ]
}

// MARK: - Политика маршрутизации когнитивных модулей в ReAct-цикле (Interaction Map — AC-4)

/// Декларативная политика переходов между когнитивными модулями (`[THK]` -> `[EXC]`) и лимитов цикла `ReAct` (`AC-4`).
nonisolated public struct SystemHarnessCognitiveRoutePolicy: Sendable, Equatable, Hashable {
    /// Индекс первого шага цикла `ReAct` (`Zero Magic Numbers`).
    public static let initialStepIndex: Int = 1
    /// Стандартная политика маршрутизации по умолчанию (`[THK]` -> `[EXC]` с фолбэком на `[THK]`).
    public static let defaultPolicy = SystemHarnessCognitiveRoutePolicy()

    public let initialStepModule: AgentModelModuleKind
    public let toolContinuationModule: AgentModelModuleKind
    public let fallbackToInitialModule: Bool
    public let maxReActIterations: Int

    public init(
        initialStepModule: AgentModelModuleKind = .thinking,
        toolContinuationModule: AgentModelModuleKind = .execution,
        fallbackToInitialModule: Bool = true,
        maxReActIterations: Int = AgentToolTokens.maxReActIterations
    ) {
        self.initialStepModule = initialStepModule
        self.toolContinuationModule = toolContinuationModule
        self.fallbackToInitialModule = fallbackToInitialModule
        self.maxReActIterations = max(Self.initialStepIndex, maxReActIterations)
    }
}

// MARK: - Контракт графа топологии системного харнеса (SystemHarnessBlueprintProtocol — OCP / DIP)

/// Протокол декларативного графа системного харнеса для конкретной роли или профиля агента (`AC-4`, `AC-5`).
/// Позволяет конфигурировать и подменять топологию промпта, доступные инструменты и правила маршрутизации без изменения кода ядра.
nonisolated public protocol SystemHarnessBlueprintProtocol: Sendable {
    /// Уникальный идентификатор конфигурации графа.
    var id: String { get }
    /// Упорядоченная цепочка узлов формирования системного промпта.
    var promptNodes: [SystemHarnessPromptNode] { get }
    /// Список разрешённых базовых кодинг-инструментов для данного графа.
    var allowedToolKinds: [AgentToolKind] { get }
    /// Список разрешённых декларативных команд харнеса для паспорта агента.
    var enabledCommandKinds: [AgentHarnessCommandKind] { get }
    /// Политика маршрутизации когнитивных модулей (`[THK]` -> `[EXC]`) и лимит шагов `ReAct`.
    var routePolicy: SystemHarnessCognitiveRoutePolicy { get }
}

// MARK: - Контракт провайдера системного харнеса ядра (SystemHarnessProviding — DIP)

/// Абстракция единого провайдера встроенного системного харнеса приложения (`AC-1 .. AC-7`).
nonisolated public protocol SystemHarnessProviding: Sendable {
    /// Возвращает активный граф топологии харнеса для указанной роли агента (`[MA]` или `[SA]`).
    func blueprint(for actorTag: AgentActorTag) -> any SystemHarnessBlueprintProtocol

    /// Возвращает дефолтное описание роли агента из `SystemHarness/Dataset/`.
    func defaultRoleDescription(for actorTag: AgentActorTag) -> String

    /// Возвращает дефолтный системный промпт для указанной роли агента из `SystemHarness/Dataset/`.
    func defaultSystemPrompt(for actorTag: AgentActorTag) -> String

    /// Возвращает декларативную схему инструмента `AgentToolDefinition` из `SystemHarness/Dataset/`.
    func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition

    /// Возвращает техническую сводку команды харнеса из `SystemHarness/Dataset/` (`100% DRY` с описаниями инструментов).
    func commandSummary(for kind: AgentHarnessCommandKind) -> String

    /// Возвращает упорядоченный список схем инструментов, разрешённых графом указанного агента (`AC-4`, `AC-5`).
    func allowedToolDefinitions(for actorTag: AgentActorTag) -> [AgentToolDefinition]

    /// Вступительная инструкция для секции `<available_skills>` из `SystemHarness/Dataset/`.
    var skillsCatalogIntroInstruction: String { get }

    /// Инструкции по использованию инструментов для секции `<tool_use_guidelines>` из `SystemHarness/Dataset/`.
    var toolUseGuidelinesText: String { get }

    /// Системное уведомление о достижении максимального числа итераций цикла `ReAct`.
    var maxReActIterationsReachedNotice: String { get }

    /// Возвращает специализированный системный промпт когнитивного узла графа (`[THK]`, `[DEC]`, `[EXC]`) из `SystemHarness/Dataset/` (`SDD AC-10`).
    func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentActorTag) -> String

    /// Возвращает секцию протокола выполнения для выбранного инженерного режима (`.loop` или `.graph`) и узла (`[THK]`, `[DEC]`, `[EXC]`).
    func workflowInstructions(for mode: AgentEngineeringMode, module: AgentModelModuleKind, actorTag: AgentActorTag) -> String

    /// Возвращает инструкции `<tool_use_guidelines>` с учётом инженерного режима (`.loop` vs `.graph`) и активного когнитивного узла.
    func toolUseGuidelines(for mode: AgentEngineeringMode, module: AgentModelModuleKind) -> String

    /// Возвращает декларативную схему когнитивного инструмента перехода графа (`consult_decision`, `delegate_execution`) из `SystemHarness/Dataset/` (`SDD AC-2, AC-10`).
    func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition

    /// Возвращает упорядоченный список встроенных Slash-команд `[SYS]` из `SystemHarness/Dataset/` (`SDD AC-1`).
    var builtInSlashCommands: [SlashCommandDescriptor] { get }

    /// Возвращает Markdown-шаблон директивы для указанной встроенной Slash-команды из `SystemHarness/Dataset/` (`SDD AC-1`).
    func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String

    /// Декларативные спецификации всех участников резидентного отряда агентов (`[MA]` и `[SA-1..N]` — `AC-1`, `AC-2`).
    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] { get }

    /// Упорядоченный ростер тегов всех объявленных агентов отряда (`AC-1`, `AC-2`).
    var declaredSquadAgents: [AgentActorTag] { get }

    /// Возвращает декларативную спецификацию роли для указанного тега агента (`AC-1`, `AC-8`, `AC-10`).
    func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec

    /// Разрешает целевого саб-агента по `roleSlug`, коду (`SA-1`) или бейджу (`[SA-1]`) без учёта регистра, исключая `.mainAgent` (`AC-1`, `AC-4`).
    func resolveSubagent(by identifier: String) -> SystemHarnessAgentRoleSpec?
}

nonisolated public extension SystemHarnessProviding {
    func cognitiveNodeSystemPrompt(for module: AgentModelModuleKind, actorTag: AgentActorTag) -> String {
        defaultSystemPrompt(for: actorTag)
    }

    func workflowInstructions(for mode: AgentEngineeringMode, module: AgentModelModuleKind, actorTag: AgentActorTag) -> String {
        ""
    }

    func toolUseGuidelines(for mode: AgentEngineeringMode, module: AgentModelModuleKind) -> String {
        toolUseGuidelinesText
    }

    func cognitiveToolDefinition(for kind: AgentCognitiveToolKind) -> AgentToolDefinition {
        AgentToolDefinition(name: kind.rawValue, description: "", properties: [])
    }

    var builtInSlashCommands: [SlashCommandDescriptor] {
        []
    }

    func slashCommandTemplate(for kind: BuiltInSlashCommandKind) -> String {
        ""
    }

    var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
        AgentActorTag.sampleMultiAgentSquad.map { tag in
            let graph = blueprint(for: tag)
            return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
                for: tag,
                description: defaultRoleDescription(for: tag),
                allowedToolKinds: graph.allowedToolKinds,
                enabledCommandKinds: graph.enabledCommandKinds,
                maxReActIterations: graph.routePolicy.maxReActIterations
            )
        }
    }

    var declaredSquadAgents: [AgentActorTag] {
        declaredSquadSpecs.map(\.actorTag)
    }

    func roleSpec(for actorTag: AgentActorTag) -> SystemHarnessAgentRoleSpec {
        if let declared = declaredSquadSpecs.first(where: { $0.actorTag == actorTag }) {
            return declared
        }
        let graph = blueprint(for: actorTag)
        return SystemHarnessAgentRoleSpec.defaultFallbackSpec(
            for: actorTag,
            description: defaultRoleDescription(for: actorTag),
            allowedToolKinds: graph.allowedToolKinds,
            enabledCommandKinds: graph.enabledCommandKinds,
            maxReActIterations: graph.routePolicy.maxReActIterations
        )
    }

    func resolveSubagent(by identifier: String) -> SystemHarnessAgentRoleSpec? {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        let parsedSubagentTag: AgentActorTag? = {
            guard let tag = AgentActorTag.parse(code: trimmed), tag.isSubAgent else {
                return nil
            }
            return tag
        }()

        return declaredSquadSpecs.first { spec in
            guard spec.actorTag.isSubAgent else {
                return false
            }
            if let parsedSubagentTag, spec.actorTag == parsedSubagentTag {
                return true
            }
            return spec.roleSlug.caseInsensitiveCompare(trimmed) == .orderedSame
                || spec.actorTag.code.caseInsensitiveCompare(trimmed) == .orderedSame
                || spec.actorTag.bracketedBadge.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }
}
