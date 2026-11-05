//
//  AgentHookModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели двойного контура хуков (Built-in Native Swift + Verified External Script): события жизненного цикла, источник исполнения с проверкой SHA-256, JSON-контракт входа/выхода и решение хука (AC-9 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

// MARK: - Токены идентификаторов встроенных хуков (Zero Magic Strings)

/// Непереводимые канонические идентификаторы и коды возврата системы хуков (`AC-9`).
nonisolated public enum AgentHookTokens: Sendable {
    /// Префикс идентификаторов встроенных системных Swift-хуков, скрываемых из пользовательского чата (`AC-4`).
    public static let builtInHookIDPrefix = "builtin.hook."
    /// Идентификатор встроенного системного Swift-хука `SessionStart`.
    public static let builtInSessionStartID = "builtin.hook.session_start"
    /// Идентификатор встроенного системного Swift-хука `UserPromptSubmit`.
    public static let builtInUserPromptSubmitID = "builtin.hook.user_prompt_submit"
    /// Суффикс идентификатора плитки `context_sync`, активирующий синхронизацию графа контекста при `SessionStart`.
    public static let contextSyncTileIDSuffix = "_hook_context_sync"
    /// Суффикс идентификатора плитки `pre_tool`, активирующий проверку границ перед вызовом инструмента.
    public static let preToolTileIDSuffix = "_hook_pre_tool"

    /// Код возврата внешнего скрипта хука: действие разрешено (`0`).
    public static let exitCodeAllow: Int32 = 0
    /// Код возврата внешнего скрипта хука: действие заблокировано политикой (`2`).
    public static let exitCodeBlock: Int32 = 2

    /// Канонические отображаемые названия фаз хуков жизненного цикла (`Zero Magic Strings`).
    public static let sessionStartDisplayName = "SessionStart"
    public static let userPromptSubmitDisplayName = "UserPromptSubmit"
    public static let preToolUseDisplayName = "PreToolUse"
    public static let postToolUseDisplayName = "PostToolUse"
    public static let stopDisplayName = "Stop"
}

// MARK: - События жизненного цикла хуков (Hook Event Kind)

/// События жизненного цикла сессии и шага агента, на которые подписываются хуки в `Pipeline` и `Harness` (`AC-9`).
nonisolated public enum AgentHookEventKind: String, Sendable, Equatable, Hashable, Codable, CaseIterable, Identifiable {
    /// Старт или восстановление сессии агента (`SessionStart`).
    case sessionStart = "session_start"
    /// Отправка промпта пользователем до передачи в рантайм (`UserPromptSubmit`).
    case userPromptSubmit = "user_prompt_submit"
    /// Проверка перед вызовом инструмента или подпроцесса (`PreToolUse`).
    case preToolUse = "pre_tool_use"
    /// Проверка после завершения вызова инструмента (`PostToolUse`).
    case postToolUse = "post_tool_use"
    /// Завершение шага или сессии агента (`Stop`).
    case stop = "stop"

    public var id: String { rawValue }

    /// Каноническое название события хука для отображения в таймлайне и логах (`OCP / DRY`).
    public var displayName: String {
        switch self {
        case .sessionStart:
            return AgentHookTokens.sessionStartDisplayName
        case .userPromptSubmit:
            return AgentHookTokens.userPromptSubmitDisplayName
        case .preToolUse:
            return AgentHookTokens.preToolUseDisplayName
        case .postToolUse:
            return AgentHookTokens.postToolUseDisplayName
        case .stop:
            return AgentHookTokens.stopDisplayName
        }
    }
}

// MARK: - Источник исполнения хука (Двойной контур AC-9)

/// Контур исполнения хука (`AC-9`):
/// 1. Встроенный типобезопасный Swift-хук внутри ядра (`builtInSwift`).
/// 2. Внешний пользовательский скрипт (`externalScript`), требующий совпадения `SHA-256` в `AppProfileStore` и запускаемый внутри `Seatbelt`-песочницы со стерильным `ENV`.
nonisolated public enum AgentHookExecutionSource: Sendable, Equatable, Hashable, Codable {
    /// Встроенный системный хук на Swift (например, `BuiltInSessionStartHook`).
    case builtInSwift(identifier: String)
    /// Внешний исполняемый скрипт внутри рабочей области или профиля с ожидаемым `SHA-256` дайджестом.
    case externalScript(scriptPath: String, expectedSHA256: String?)

    public var scriptURL: URL? {
        switch self {
        case .builtInSwift:
            return nil
        case let .externalScript(scriptPath, _):
            return URL(fileURLWithPath: scriptPath)
        }
    }
}

// MARK: - Дескриптор зарегистрированного хука

/// Неизменяемый дескриптор хука, привязанного к событию жизненного цикла агента.
nonisolated public struct AgentHookDescriptor: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: String
    public let eventKind: AgentHookEventKind
    public let title: String
    public let source: AgentHookExecutionSource
    public let isEnabled: Bool

    public init(
        id: String,
        eventKind: AgentHookEventKind,
        title: String,
        source: AgentHookExecutionSource,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.eventKind = eventKind
        self.title = title
        self.source = source
        self.isEnabled = isEnabled
    }
}

// MARK: - Входной и выходной JSON-контракт хука (stdin -> stdout)

/// Стерильный сериализуемый пакет данных (`stdin` JSON), передаваемый в хук при срабатывании события (`AC-9`).
nonisolated public struct AgentHookPayload: Sendable, Equatable, Hashable, Codable {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let eventKind: AgentHookEventKind
    public let workspaceRootPath: String
    public let isScratchWorkspace: Bool
    public let activeHookTileIDs: [String]
    public let userPrompt: String?
    public let targetRelativePath: String?

    public init(
        sessionID: UUID,
        actorTag: AgentActorTag,
        eventKind: AgentHookEventKind,
        workspaceAuthority: WorkspaceAuthority,
        activeHookTileIDs: [String] = [],
        userPrompt: String? = nil,
        targetRelativePath: String? = nil
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.eventKind = eventKind
        self.workspaceRootPath = workspaceAuthority.rootDirectoryPath
        self.isScratchWorkspace = workspaceAuthority.mode.isScratch
        self.activeHookTileIDs = activeHookTileIDs
        self.userPrompt = userPrompt
        self.targetRelativePath = targetRelativePath
    }
}

/// Решение, принятое хуком после проверки контекста или выполнения скрипта (`AC-9`).
nonisolated public enum AgentHookVerdict: String, Sendable, Equatable, Hashable, Codable {
    /// Разрешить продолжение жизненного цикла или вызова инструмента.
    case allow
    /// Заблокировать действие с указанием причины.
    case block
}

/// Структурированный результат выполнения одного хука или цепочки хуков (`AC-9`, `AC-10`).
nonisolated public struct AgentHookDecision: Sendable, Equatable, Hashable, Codable {
    public let hookID: String
    public let eventKind: AgentHookEventKind
    public let verdict: AgentHookVerdict
    public let reason: String?
    public let contextSummary: String?
    public let emittedLogs: [AgentRuntimeLogRecord]
    /// Флаг исполнения внешнего скриптового хука (`Global` / `Local` — AC-4), отличающий его от внутренних `builtInSwift`-хуков.
    public let isExternalScript: Bool

    public var isAllowed: Bool {
        verdict == .allow
    }

    /// Определяет, должен ли данный хук отображаться в интерактивном потоке вывода диалога (`AC-4`: только внешние скриптовые хуки).
    public var shouldDisplayInChatTimeline: Bool {
        isExternalScript || !hookID.hasPrefix(AgentHookTokens.builtInHookIDPrefix)
    }

    private enum CodingKeys: String, CodingKey {
        case hookID
        case eventKind
        case verdict
        case reason
        case contextSummary
        case emittedLogs
        case isExternalScript
    }

    public init(
        hookID: String,
        eventKind: AgentHookEventKind,
        verdict: AgentHookVerdict,
        reason: String? = nil,
        contextSummary: String? = nil,
        emittedLogs: [AgentRuntimeLogRecord] = [],
        isExternalScript: Bool = false
    ) {
        self.hookID = hookID
        self.eventKind = eventKind
        self.verdict = verdict
        self.reason = reason
        self.contextSummary = contextSummary
        self.emittedLogs = emittedLogs
        self.isExternalScript = isExternalScript
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.hookID = try container.decode(String.self, forKey: .hookID)
        self.eventKind = try container.decode(AgentHookEventKind.self, forKey: .eventKind)
        self.verdict = try container.decode(AgentHookVerdict.self, forKey: .verdict)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
        self.contextSummary = try container.decodeIfPresent(String.self, forKey: .contextSummary)
        self.emittedLogs = try container.decodeIfPresent([AgentRuntimeLogRecord].self, forKey: .emittedLogs) ?? []
        self.isExternalScript = try container.decodeIfPresent(Bool.self, forKey: .isExternalScript) ?? false
    }

    public static func allow(
        hookID: String,
        eventKind: AgentHookEventKind,
        contextSummary: String? = nil,
        emittedLogs: [AgentRuntimeLogRecord] = [],
        isExternalScript: Bool = false
    ) -> AgentHookDecision {
        AgentHookDecision(
            hookID: hookID,
            eventKind: eventKind,
            verdict: .allow,
            reason: nil,
            contextSummary: contextSummary,
            emittedLogs: emittedLogs,
            isExternalScript: isExternalScript
        )
    }

    public static func block(
        hookID: String,
        eventKind: AgentHookEventKind,
        reason: String,
        emittedLogs: [AgentRuntimeLogRecord] = [],
        isExternalScript: Bool = false
    ) -> AgentHookDecision {
        AgentHookDecision(
            hookID: hookID,
            eventKind: eventKind,
            verdict: .block,
            reason: reason,
            contextSummary: nil,
            emittedLogs: emittedLogs,
            isExternalScript: isExternalScript
        )
    }
}
