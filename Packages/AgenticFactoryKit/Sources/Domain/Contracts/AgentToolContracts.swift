// ABOUTME: Domain/Contracts/AgentToolContracts.swift
// ROLE: Чистые контракты контекста исполнения, атомарного инструмента и диспетчера вызовов инструментов.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, реализация конкретных тулов и парсинг терминала.
// CONTEXT: Определяет протоколы выполнения и диспетчеризации инструментов агента для связывания ядра рантайма с тулами.

package import Foundation

// MARK: - Контекст безопасности и окружения при вызове инструмента

/// Неизменяемый контекст выполнения одного вызова инструмента внутри активной сессии.
package struct AgentToolExecutionContext: Sendable, Equatable {
    package let sessionID: UUID
    package let actorTag: AgentActorTag
    package let workspaceAuthority: WorkspaceAuthority
    /// Канонические пути к директориям включённых навыков, разрешённые для безопасного чтения.
    package let allowedReadOnlySkillDirectoryPaths: [String]
    package let activeHookTileIDs: [String]
    package let customHooks: [AgentHookDescriptor]
    package let contextGraphSnapshot: ContextGraphSnapshot
    /// Режим доступности графа контекста `.context/` и инструмента `query_context`.
    package let contextGraphMode: AgentContextGraphMode
    /// Активный когнитивный модуль (`Think`, `Decide`, `Execute`) для проверки гейта мутирующих инструментов.
    package let activeModuleKind: AgentModelModuleKind?
    /// Признак того, что узел исполнения `Execute` активен и обязан принимать мутирующие вызовы.
    package let isExecutionModuleActive: Bool
    /// Опциональное подмножество разрешённых узлов `.context/` для ролевого ограничения саб-агента.
    package let scopedContextNodeIDs: Set<String>?
    /// Опциональный потолок глубины обхода графа `.context/` для саб-агента.
    package let maxScopedContextDepth: Int?
    /// Локальный режим разрешений терминала для активной сессии.
    package let localPermissionMode: AgentLocalPermissionMode
    /// Признак активного Sticky Read-Only режима, блокирующего любые мутирующие операции.
    package let blocksMutatingTools: Bool
    /// Короткая сводка исходной цели пользователя в текущем ходе.
    package let userGoalSummary: String
    /// Статус прохождения фазы верификации активного детерминированного воркфлоу.
    package let workflowVerificationState: WorkflowVerificationState
    /// Контекстный скоуп миссии (`writable` / `readOnly` / `frozen`) для ограничения доступа инструментов.
    package let steeringScope: ContextSteeringScope?

    package init(
        sessionID: UUID = UUID(),
        actorTag: AgentInstanceID = .defaultRoot,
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
        userGoalSummary: String = "",
        workflowVerificationState: WorkflowVerificationState = .notApplicable,
        steeringScope: ContextSteeringScope? = nil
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
        self.workflowVerificationState = workflowVerificationState
        self.steeringScope = steeringScope
    }

    private func copy(
        contextGraphSnapshot: ContextGraphSnapshot? = nil,
        activeModuleKind: AgentModelModuleKind?? = nil,
        // swiftlint:disable:next discouraged_optional_boolean
        isExecutionModuleActive: Bool? = nil,
        scopedContextNodeIDs: Set<String>?? = nil,
        maxScopedContextDepth: Int?? = nil,
        localPermissionMode: AgentLocalPermissionMode? = nil,
        // swiftlint:disable:next discouraged_optional_boolean
        blocksMutatingTools: Bool? = nil,
        userGoalSummary: String? = nil,
        workflowVerificationState: WorkflowVerificationState? = nil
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
            userGoalSummary: userGoalSummary ?? self.userGoalSummary,
            workflowVerificationState: workflowVerificationState ?? self.workflowVerificationState,
            steeringScope: steeringScope
        )
    }

    /// Создаёт копию контекста с параметрами локального гейта разрешений и цели пользователя.
    package func withLocalPermissions(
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

    /// Создаёт копию контекста с привязкой к текущему когнитивному узлу графа или цикла.
    package func withCognitiveRouting(
        moduleKind: AgentModelModuleKind?,
        isExecutionModuleActive: Bool
    ) -> AgentToolExecutionContext {
        copy(
            activeModuleKind: .some(moduleKind),
            isExecutionModuleActive: isExecutionModuleActive
        )
    }

    /// Создаёт копию контекста с актуальным статусом верификации детерминированного воркфлоу.
    package func withWorkflowVerificationState(
        _ state: WorkflowVerificationState
    ) -> AgentToolExecutionContext {
        copy(workflowVerificationState: state)
    }

    /// Создаёт копию контекста с ограниченной областью видимости узлов `.context/` и глубиной обхода.
    package func withSubagentContextScope(
        nodeIDs: Set<String>?,
        maxDepth: Int?
    ) -> AgentToolExecutionContext {
        copy(
            scopedContextNodeIDs: .some(nodeIDs),
            maxScopedContextDepth: .some(maxDepth)
        )
    }

    /// Создаёт копию контекста с обновлённым слепком графа `.context/` после файловых изменений.
    package func withContextGraph(_ updatedGraph: ContextGraphSnapshot) -> AgentToolExecutionContext {
        copy(contextGraphSnapshot: updatedGraph)
    }

    /// Возвращает отфильтрованный список схем базовых инструментов рабочей области с учётом `allowedToolKinds` и
    /// `contextGraphMode`.
    package func activeWorkspaceTools(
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

// MARK: - Единый контракт исполнителя атомарного инструмента

/// Контракт любого атомарного инструмента кодинг-агента.
package protocol AgentToolExecuting: Sendable {
    var kind: AgentToolKind { get }
    var definition: AgentToolDefinition { get }

    func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult
}

package extension AgentToolExecuting {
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

    /// Декодирует JSON-аргументы и перехватывает ошибки валидации в едином месте.
    func withDecodedArguments(
        callID: String,
        argumentsJSON: String,
        _ body: ([String: Any]) async throws(AgentToolValidationError) -> AgentToolResult
    ) async -> AgentToolResult {
        let trimmed = argumentsJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        let dict: [String: Any]
        if trimmed.isEmpty {
            dict = [:]
        } else if let data = trimmed.data(using: .utf8),
                  let parsed = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            dict = parsed
        } else {
            return errorResult(callID: callID, content: "Invalid JSON arguments: \(argumentsJSON)")
        }
        do {
            return try await body(dict)
        } catch let validationError {
            return errorResult(callID: callID, content: validationError.message)
        }
    }
}

// MARK: - Контракт диспетчера инструментов и хуков PreToolUse / PostToolUse

/// Результат диспетчеризации вызова инструмента вместе с диагностическими логами.
package struct AgentToolDispatchOutcome: Sendable, Equatable {
    package let result: AgentToolResult
    package let argumentSummary: String
    package let emittedLogs: [AgentRuntimeLogRecord]

    package init(
        result: AgentToolResult,
        argumentSummary: String,
        emittedLogs: [AgentRuntimeLogRecord] = []
    ) {
        self.result = result
        self.argumentSummary = argumentSummary
        self.emittedLogs = emittedLogs
    }
}

/// Контракт диспетчера инструментов, координирующего проверку хуков `PreToolUse` / `PostToolUse` и вызов
/// `AgentToolExecuting`.
package protocol AgentToolDispatching: Sendable {
    var registeredDefinitions: [AgentToolDefinition] { get }

    func summarizeArguments(for call: AgentToolCall) -> String

    func dispatch(
        call: AgentToolCall,
        context: AgentToolExecutionContext
    ) async -> AgentToolDispatchOutcome
}
