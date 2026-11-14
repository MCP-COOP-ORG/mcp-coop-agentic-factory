// ABOUTME: Domain/Entities/AgentHookModels.swift
// ROLE: Доменные модели двойного контура хуков (Built-in Native Swift + Verified External Script).
// BOUNDARIES: Запрещены запуск процессов (Process), чтение диска и песочницы Seatbelt.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

// MARK: - Расширение токенов хуков

package extension AgentHookTokens {
    static let builtInHookIDPrefix = "builtin.hook."
    static let builtInSessionStartID = "builtin.hook.session_start"
    static let builtInUserPromptSubmitID = "builtin.hook.user_prompt_submit"
    static let contextSyncTileIDSuffix = "_hook_context_sync"
    static let preToolTileIDSuffix = "_hook_pre_tool"
    static let exitCodeAllow: Int32 = 0
    static let exitCodeBlock: Int32 = 2
}

// MARK: - Источник исполнения хука

/// Контур исполнения хука (встроенный Swift vs внешний скрипт с проверкой SHA-256).
package enum AgentHookExecutionSource: Sendable, Equatable, Hashable, Codable {
    case builtInSwift(identifier: String)
    case externalScript(scriptPath: String, expectedSHA256: String?)

    package var scriptURL: URL? {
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
package struct AgentHookDescriptor: Identifiable, Sendable, Equatable, Hashable, Codable {
    package let id: String
    package let eventKind: AgentHookEventKind
    package let title: String
    package let source: AgentHookExecutionSource
    package let isEnabled: Bool

    package init(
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

// MARK: - Входной пакет хука

/// Стерильный пакет данных (stdin JSON), передаваемый в хук при срабатывании события.
package struct AgentHookPayload: Sendable, Equatable, Hashable, Codable {
    package let sessionID: UUID
    package let actorTag: AgentActorTag
    package let eventKind: AgentHookEventKind
    package let workspaceRootPath: String
    package let isScratchWorkspace: Bool
    package let activeHookTileIDs: [String]
    package let userPrompt: String?
    package let targetRelativePath: String?

    package init(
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

// MARK: - Решение хука

/// Решение, принятое хуком после проверки контекста или выполнения скрипта.
package enum AgentHookVerdict: String, Sendable, Equatable, Hashable, Codable {
    case allow
    case block
}

/// Структурированный результат выполнения одного хука или цепочки хуков.
package struct AgentHookDecision: Sendable, Equatable, Hashable, Codable {
    package let hookID: String
    package let eventKind: AgentHookEventKind
    package let verdict: AgentHookVerdict
    package let reason: String?
    package let contextSummary: String?
    package let emittedLogs: [AgentRuntimeLogRecord]
    package let isExternalScript: Bool

    package var isAllowed: Bool {
        verdict == .allow
    }

    /// Определяет, должен ли хук отображаться в интерактивном выводе чата.
    package var shouldDisplayInChatTimeline: Bool {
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

    package init(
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

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.hookID = try container.decode(String.self, forKey: .hookID)
        self.eventKind = try container.decode(AgentHookEventKind.self, forKey: .eventKind)
        self.verdict = try container.decode(AgentHookVerdict.self, forKey: .verdict)
        self.reason = try container.decodeIfPresent(String.self, forKey: .reason)
        self.contextSummary = try container.decodeIfPresent(String.self, forKey: .contextSummary)
        self.emittedLogs = try container.decodeIfPresent([AgentRuntimeLogRecord].self, forKey: .emittedLogs) ?? []
        self.isExternalScript = try container.decodeIfPresent(Bool.self, forKey: .isExternalScript) ?? false
    }

    package static func allow(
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

    package static func block(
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
