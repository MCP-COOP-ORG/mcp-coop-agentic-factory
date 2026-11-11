//
//  AgentToolContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистые доменные контракты контекста выполнения, единого исполнителя инструмента (AgentToolExecuting) и диспетчера инструментов (AgentToolDispatching) (SDD AC-1, AC-4..AC-6 / Clean Architecture / OCP / DIP / Sendable)
//

import Foundation

// MARK: - Контекст безопасности и окружения при вызове инструмента (AgentToolExecutionContext)

/// Неизменяемый контекст выполнения одного вызова инструмента внутри активной сессии (`AC-4..AC-6`).
nonisolated public struct AgentToolExecutionContext: Sendable, Equatable {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let workspaceAuthority: WorkspaceAuthority
    /// Канонические пути к папкам включённых (`checkmark`) навыков, разрешённые для безопасного `.read` чтения `SKILL.md` и `references/` (`AC-2`, `AC-4`).
    public let allowedReadOnlySkillDirectoryPaths: [String]
    public let activeHookTileIDs: [String]
    public let customHooks: [AgentHookDescriptor]
    public let contextGraphSnapshot: ContextGraphSnapshot
    /// Режим доступности графа контекста `.context/` и инструмента `query_context` для агента (`SDD AC-11`).
    public let contextGraphMode: AgentContextGraphMode
    /// Активный когнитивный модуль (`[THK]`, `[DEC]`, `[EXC]`) для проверки гейта мутирующих MCP-инструментов (`AC-5`).
    public let activeModuleKind: AgentModelModuleKind?
    /// Признак того, что узел исполнения `[EXC]` активен и обязан принимать мутирующие вызовы (`AC-5`).
    public let isExecutionModuleActive: Bool
    /// Опциональное подмножество разрешённых/рекомендованных узлов `.context/` для ролевого ограничения `query_context` у саб-агента (`AC-10`).
    public let scopedContextNodeIDs: Set<String>?
    /// Опциональный потолок глубины обхода графа `.context/` для саб-агента (`AC-10`).
    public let maxScopedContextDepth: Int?
    /// Локальный режим разрешений терминала для активной сессии (`con-runtime-local-permissions AC-1`, `AC-4`).
    public let localPermissionMode: AgentLocalPermissionMode
    /// Признак активного Sticky Read-Only режима (`/plan`, `/grill-me`), блокирующего любые не-read-only операции без эскалации (`AC-4`).
    public let blocksMutatingTools: Bool
    /// Короткая сводка исходной цели пользователя в текущем ходе для безконтекстного классификатора безопасности `[DEC]` (`AC-3`).
    public let userGoalSummary: String

    public init(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag = .mainAgent,
        workspaceAuthority: WorkspaceAuthority,
        allowedReadOnlySkillDirectoryPaths: [String] = [],
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        contextGraphSnapshot: ContextGraphSnapshot = .empty,
        contextGraphMode: AgentContextGraphMode = .enabled,
        activeModuleKind: AgentModelModuleKind? = nil,
        isExecutionModuleActive: Bool = false,
        scopedContextNodeIDs: Set<String>? = nil,
        maxScopedContextDepth: Int? = nil,
        localPermissionMode: AgentLocalPermissionMode = .defaultValue,
        blocksMutatingTools: Bool = false,
        userGoalSummary: String = ""
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.workspaceAuthority = workspaceAuthority
        self.allowedReadOnlySkillDirectoryPaths = allowedReadOnlySkillDirectoryPaths
        self.activeHookTileIDs = activeHookTileIDs
        self.customHooks = customHooks
        self.contextGraphSnapshot = contextGraphSnapshot
        self.contextGraphMode = contextGraphMode
        self.activeModuleKind = activeModuleKind
        self.isExecutionModuleActive = isExecutionModuleActive
        self.scopedContextNodeIDs = scopedContextNodeIDs
        self.maxScopedContextDepth = maxScopedContextDepth
        self.localPermissionMode = localPermissionMode
        self.blocksMutatingTools = blocksMutatingTools
        self.userGoalSummary = userGoalSummary
    }

    private func copy(
        contextGraphSnapshot: ContextGraphSnapshot? = nil,
        activeModuleKind: AgentModelModuleKind?? = nil,
        isExecutionModuleActive: Bool? = nil,
        scopedContextNodeIDs: Set<String>?? = nil,
        maxScopedContextDepth: Int?? = nil,
        localPermissionMode: AgentLocalPermissionMode? = nil,
        blocksMutatingTools: Bool? = nil,
        userGoalSummary: String? = nil
    ) -> AgentToolExecutionContext {
        AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: actorTag,
            workspaceAuthority: workspaceAuthority,
            allowedReadOnlySkillDirectoryPaths: allowedReadOnlySkillDirectoryPaths,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            contextGraphSnapshot: contextGraphSnapshot ?? self.contextGraphSnapshot,
            contextGraphMode: contextGraphMode,
            activeModuleKind: activeModuleKind ?? self.activeModuleKind,
            isExecutionModuleActive: isExecutionModuleActive ?? self.isExecutionModuleActive,
            scopedContextNodeIDs: scopedContextNodeIDs ?? self.scopedContextNodeIDs,
            maxScopedContextDepth: maxScopedContextDepth ?? self.maxScopedContextDepth,
            localPermissionMode: localPermissionMode ?? self.localPermissionMode,
            blocksMutatingTools: blocksMutatingTools ?? self.blocksMutatingTools,
            userGoalSummary: userGoalSummary ?? self.userGoalSummary
        )
    }

    /// Возвращает копию контекста с параметрами локального гейта разрешений и цели пользователя (`AC-3`, `AC-4`, `100% DRY`).
    public func withLocalPermissions(
        mode: AgentLocalPermissionMode,
        blocksMutatingTools: Bool,
        userGoalSummary: String
    ) -> AgentToolExecutionContext {
        copy(
            localPermissionMode: mode,
            blocksMutatingTools: blocksMutatingTools,
            userGoalSummary: userGoalSummary
        )
    }

    /// Возвращает копию контекста с привязкой к текущему когнитивному узлу графа/цикла (`AC-5`, `100% DRY`).
    public func withCognitiveRouting(
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool
    ) -> AgentToolExecutionContext {
        copy(
            activeModuleKind: .some(moduleKind),
            isExecutionModuleActive: isExecutionModuleActive
        )
    }

    /// Возвращает копию контекста с ограниченной областью видимости узлов `.context/` и глубиной обхода для саб-агента (`AC-10`, `100% DRY`).
    public func withSubagentContextScope(
        nodeIDs: Set<String>?,
        maxDepth: Int?
    ) -> AgentToolExecutionContext {
        copy(
            scopedContextNodeIDs: .some(nodeIDs),
            maxScopedContextDepth: .some(maxDepth)
        )
    }

    /// Возвращает копию контекста с обновлённым слепком графа `.context/` после файловых мутаций (`100% DRY`).
    public func withContextGraph(_ updatedGraph: ContextGraphSnapshot) -> AgentToolExecutionContext {
        copy(contextGraphSnapshot: updatedGraph)
    }

    /// Возвращает отфильтрованный список схем базовых инструментов рабочей области с учётом `blueprint.allowedToolKinds` и `contextGraphMode` (`100% DRY`, `AC-11`).
    public func activeWorkspaceTools(
        from registeredDefinitions: [AgentToolDefinition],
        blueprint: any SystemHarnessBlueprintProtocol
    ) -> [AgentToolDefinition] {
        let allowedNames = Set(
            blueprint.allowedToolKinds
                .filter { contextGraphMode.isEnabled || $0 != .queryContext }
                .map(\.rawValue)
        )
        return registeredDefinitions.filter { allowedNames.contains($0.name) }
    }
}

// MARK: - Единый контракт исполнителя атомарного инструмента (AgentToolExecuting — OCP)

/// Контракт любого атомарного инструмента кодинг-агента (`read_file`, `write_file`, `edit_file`, `search_codebase`, `run_command` — `AC-1`, `OCP`).
/// Добавление нового инструмента не требует модификации диспетчера или ReAct-раннера.
nonisolated public protocol AgentToolExecuting: Sendable {
    /// Канонический тип инструмента.
    var kind: AgentToolKind { get }
    /// Схема инструмента для сериализации в массив `tools` запроса к LLM.
    var definition: AgentToolDefinition { get }
    /// Выполняет инструмент с сырой JSON-строкой аргументов внутри изолированного контекста сессии.
    func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult
}

nonisolated public extension AgentToolExecuting {
    var definition: AgentToolDefinition {
        kind.defaultDefinition
    }

    /// Создаёт успешный результат выполнения инструмента (`100% DRY`, `Zero Boilerplate`).
    func successResult(
        callID: String,
        content: String,
        modifiedRelativePaths: [String] = []
    ) -> AgentToolResult {
        AgentToolResult(
            toolCallID: callID,
            toolName: kind.rawValue,
            content: content,
            isError: false,
            modifiedRelativePaths: modifiedRelativePaths
        )
    }

    /// Создаёт результат с ошибкой выполнения инструмента (`100% DRY`, `Zero Boilerplate`).
    func errorResult(
        callID: String,
        content: String
    ) -> AgentToolResult {
        AgentToolResult(
            toolCallID: callID,
            toolName: kind.rawValue,
            content: content,
            isError: true
        )
    }

    /// Декодирует JSON-аргументы и перехватывает ошибки валидации в едином месте без дублирования `do/catch` в каждом исполнителе (`100% DRY`).
    func withDecodedArguments(
        callID: String,
        argumentsJSON: String,
        _ body: ([String: Any]) async throws(AgentToolValidationError) -> AgentToolResult
    ) async -> AgentToolResult {
        do {
            let args = try AgentToolArgumentDecoder.decodeObject(from: argumentsJSON)
            return try await body(args)
        } catch let validationError {
            return errorResult(callID: callID, content: validationError.message)
        }
    }
}

// MARK: - Контракт диспетчера реестра инструментов и хуков PreToolUse / PostToolUse (AgentToolDispatching — DIP)

/// Результат диспетчеризации вызова инструмента вместе с диагностическими логами (`AC-6`).
nonisolated public struct AgentToolDispatchOutcome: Sendable, Equatable {
    public let result: AgentToolResult
    public let argumentSummary: String
    public let emittedLogs: [AgentRuntimeLogRecord]

    public init(
        result: AgentToolResult,
        argumentSummary: String,
        emittedLogs: [AgentRuntimeLogRecord] = []
    ) {
        self.result = result
        self.argumentSummary = argumentSummary
        self.emittedLogs = emittedLogs
    }
}

/// Контракт диспетчера инструментов, координирующего проверку `PreToolUse` / `PostToolUse` хуков и вызов `AgentToolExecuting` (`AC-6`).
nonisolated public protocol AgentToolDispatching: Sendable {
    /// Список схем всех зарегистрированных инструментов для передачи в `LLMChatRequest.tools`.
    var registeredDefinitions: [AgentToolDefinition] { get }

    /// Извлекает краткую сводку главного аргумента (например, `path`, `query` или `command`) для отображения в `▸ [TOOL] ...`.
    func summarizeArguments(for call: AgentToolCall) -> String

    /// Прогоняет `PreToolUse` хуки, исполняет инструмент и вызывает `PostToolUse` хуки.
    func dispatch(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolDispatchOutcome
}
