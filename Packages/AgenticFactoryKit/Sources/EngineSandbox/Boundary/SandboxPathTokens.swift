// ABOUTME: EngineSandbox/Boundary/SandboxPathTokens.swift
// ROLE: Корневое пространство имён SandboxTokens с канонической иерархией путей ~/.mcp-coop/, POSIX-правами 0o700/0o600 и JSON-хелперами.
// BOUNDARIES: Запрещены дублирование SHA-256 (используется CommonFoundation.SHA256Digest), UI-зависимости и магические константы.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation
import CommonFoundation

/// Централизованный реестр непереводимых системных констант, числовых порогов и инфраструктурных утилит песочницы.
package enum SandboxTokens: Sendable {
    // MARK: - Иерархия скрытого профиля ~/.mcp-coop/

    package static let pathSeparator = "/"
    package static let userProfileRootFolderName = ".mcp-coop"
    package static let configFolderName = "config"
    package static let projectsFolderName = "projects"
    package static let pluginsFolderName = "plugins"
    package static let logsFolderName = "logs"
    package static let sandboxFolderName = "sandbox"
    package static let shadowFolderName = "shadow"
    package static let profilesFolderName = "profiles"
    package static let scratchFolderName = "scratch"
    package static let worktreesFolderName = "worktrees"
    package static let sessionsFolderName = "sessions"
    package static let blobsFolderName = "blobs"
    package static let artifactsFolderName = "artifacts"
    package static let checkpointsFolderName = "checkpoints"
    package static let checkpointsManifestFileName = "checkpoints.json"
    package static let sandboxHomeSubfolderName = ".sandbox-home"
    package static let contextDirectoryName = ".context"
    package static let contextIndexFileName = "index.md"
    package static let configFileName = "config.json"
    package static let mcpConfigFileName = "mcp_config.json"
    package static let dotMCPConfigFileName = ".mcp.json"
    package static let hooksConfigFileName = "hooks.json"
    package static let pluginManifestFileName = "plugin.json"
    package static let modelsConfigFileName = "models.json"
    package static let agentsConfigFileName = "agents.json"
    package static let defaultSceneStateConfigFileName = "workspace-scene-state.json"
    package static let keychainLLMServiceName = "com.mcp-coop.agentic-factory.llm-keys"
    package static let keychainMCPServiceName = "com.mcp-coop.agentic-factory.mcp-secrets"
    package static let keychainMCPAccountSeparator = "::"
    package static let oauthAccessTokenSecretKey = "__oauth_access_token__"
    package static let oauthRefreshTokenSecretKey = "__oauth_refresh_token__"

    // MARK: - Каталоги и файлы обнаружения харнеса

    package static let agentsHiddenFolderName = ".agents"
    package static let agentSingularHiddenFolderName = ".agent"
    package static let claudeHiddenFolderName = ".claude"
    package static let claudePluginFolderName = ".claude-plugin"
    package static let rulesFolderName = "rules"
    package static let skillsFolderName = "skills"
    package static let scriptsFolderName = "scripts"
    package static let referencesFolderName = "references"
    package static let hooksFolderName = "hooks"
    package static let agentsMarkdownFileName = "AGENTS.md"
    package static let claudeMarkdownFileName = "CLAUDE.md"
    package static let geminiMarkdownFileName = "GEMINI.md"
    package static let skillMarkdownFileName = "SKILL.md"
    package static let markdownFileExtension = "md"
    package static let appBundlePathExtension = "app"

    // MARK: - Форматы имён файлов сессий, блобов и телеметрии

    package static let sessionManifestFileName = "manifest.json"
    package static let agentEventsFilePrefix = "events-"
    package static let jsonFileExtension = "json"
    package static let jsonlFileExtension = "jsonl"
    package static let blobFileExtension = "blob"
    package static let newlineByte: UInt8 = 0x0A
    package static let nulByte: UInt8 = 0x00
    package static let tempDirectoryPrefix = "mcp-coop-session-"
    package static let telemetryDirectoryName = "telemetry"
    package static let telemetryGlobalLedgerFileName = "token-ledger.jsonl"
    package static let sessionTelemetryFilePrefix = "telemetry-"
    package static let sessionTelemetryFileExtension = ".jsonl"

    // MARK: - POSIX-права доступа и числовые лимиты хранилищ

    /// Строгие POSIX-права `0o700` (`rwx------`) для `Scratch` и сессионных папок.
    package static let ownerOnlyDirectoryPermissions: Int = 0o700
    /// Строгие POSIX-права `0o600` (`rw-------` без бита исполнения `+x`) для файлов в карантине `artifacts/`.
    package static let ownerOnlyFilePermissions: Int = 0o600
    /// Максимальный допустимый размер одного прикрепляемого или инжестируемого файла артефакта (`10 MB`).
    package static let maxArtifactAttachmentBytes: Int = 10_485_760
    /// Максимальный размер текстового вложения (`64 KB`), включаемого inline в контекст промпта к LLM.
    package static let maxInlineAttachmentPromptBytes: Int = 65536
    /// Порог размера текста (`64 KB`), свыше которого данные выносятся в `blobs/<sha256>.blob`.
    package static let inlineBlobThresholdBytes: Int = 65536
    /// Максимальная длина текстового превью при выносе крупного блоба.
    package static let previewMaxCharacters: Int = 256
    /// Интервал в символах (`512`) для инкрементального сохранения потокового ответа в `events-<agentCode>.jsonl`.
    package static let streamingPersistenceCheckpointCharacterInterval: Int = 512
    /// Максимальная длина автоматически формируемого заголовка сессии по первому промпту.
    package static let sessionAutoTitleMaxCharacters: Int = 48
    /// Ёмкость кольцевого буфера подписчиков `AgentEventBus` (`256` событий).
    package static let eventBusBufferCapacity: Int = 256
    /// Максимальный размер файла (`1 MB`) для подсчёта строк диффа в памяти.
    package static let maxDiffableFileBytes: Int = 1_048_576
    /// Размер префикса файла (`8 KB`) для быстрой проверки на бинарность по `NUL`-байту.
    package static let binaryCheckSampleBytes: Int = 8192

    /// Формирует имя файла журнала событий для указанного агента (`events-MA.jsonl`, `events-SA-1.jsonl`).
    package static func eventsFileName(for actorTag: AgentActorTag) -> String {
        "\(agentEventsFilePrefix)\(actorTag.code).\(jsonlFileExtension)"
    }

    /// Формирует имя файла журнала телеметрии токенов для указанного агента (`telemetry-MA.jsonl`,
    /// `telemetry-SA-1.jsonl`).
    package static func sessionTelemetryFileName(for actorTag: AgentActorTag) -> String {
        "\(sessionTelemetryFilePrefix)\(actorTag.code)\(sessionTelemetryFileExtension)"
    }

    // MARK: - Канонические URL-билдеры ~/.mcp-coop/

    /// Возвращает корневую скрытую директорию профиля `~/.mcp-coop` (или переопределённый путь в изолированных тестах).
    package static func userProfileRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        if homeDirectoryURL == FileManager.default.homeDirectoryForCurrentUser {
            if let overridePath = ProcessInfo.processInfo.environment[envKeyProfileRootOverride],
               !overridePath.isEmpty {
                return URL(fileURLWithPath: overridePath, isDirectory: true)
            }
            if isRunningInUnitTestProcess {
                return unitTestProcessProfileRootURL
            }
        }
        return homeDirectoryURL.appendingPathComponent(userProfileRootFolderName, isDirectory: true)
    }

    package static func configRootURL(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            configFolderName,
            isDirectory: true
        )
    }

    package static func projectsConfigRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(projectsFolderName, isDirectory: true)
    }

    package static func modelsConfigFileURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            modelsConfigFileName,
            isDirectory: false
        )
    }

    package static func agentsConfigFileURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            agentsConfigFileName,
            isDirectory: false
        )
    }

    package static func defaultSceneStateConfigFileURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            defaultSceneStateConfigFileName,
            isDirectory: false
        )
    }

    package static func pluginsConfigRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(pluginsFolderName, isDirectory: true)
    }

    package static func rulesConfigRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(rulesFolderName, isDirectory: true)
    }

    package static func skillsConfigRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(skillsFolderName, isDirectory: true)
    }

    package static func hooksConfigFileURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            hooksConfigFileName,
            isDirectory: false
        )
    }

    package static func mcpConfigFileURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(mcpConfigFileName, isDirectory: false)
    }

    package static func logsRootURL(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(logsFolderName, isDirectory: true)
    }

    package static func sandboxRootURL(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            sandboxFolderName,
            isDirectory: true
        )
    }

    package static func sandboxProfilesRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(profilesFolderName, isDirectory: true)
    }

    package static func scratchRootURL(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(scratchFolderName, isDirectory: true)
    }

    package static func worktreesRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            worktreesFolderName,
            isDirectory: true
        )
    }

    package static func shadowWorkspacesRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(shadowFolderName, isDirectory: true)
    }

    package static func sessionsRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            sessionsFolderName,
            isDirectory: true
        )
    }

    package static func telemetryRootURL(homeDirectoryURL: URL = FileManager.default
        .homeDirectoryForCurrentUser) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL).appendingPathComponent(
            telemetryDirectoryName,
            isDirectory: true
        )
    }

    package static func sessionArtifactsDirectoryURL(
        sessionID: UUID,
        sessionsRootURL customSessionsRootURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let rootURL = customSessionsRootURL ?? sessionsRootURL(homeDirectoryURL: homeDirectoryURL)
        return rootURL
            .appendingPathComponent(sessionID.uuidString, isDirectory: true)
            .appendingPathComponent(artifactsFolderName, isDirectory: true)
    }

    // MARK: - Права доступа, дайджесты и JSON-конфигурации

    /// Инициализирует базовую иерархию директорий `~/.mcp-coop/` с правами `0o700`.
    package static func bootstrapUserProfileHierarchy(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        using fileManager: FileManager = .default
    ) throws {
        let directories: [URL] = [
            userProfileRootURL(homeDirectoryURL: homeDirectoryURL),
            configRootURL(homeDirectoryURL: homeDirectoryURL),
            projectsConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            pluginsConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            rulesConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            skillsConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            logsRootURL(homeDirectoryURL: homeDirectoryURL),
            sandboxRootURL(homeDirectoryURL: homeDirectoryURL),
            sandboxProfilesRootURL(homeDirectoryURL: homeDirectoryURL),
            scratchRootURL(homeDirectoryURL: homeDirectoryURL),
            worktreesRootURL(homeDirectoryURL: homeDirectoryURL),
            sessionsRootURL(homeDirectoryURL: homeDirectoryURL),
            telemetryRootURL(homeDirectoryURL: homeDirectoryURL)
        ]
        for directoryURL in directories {
            try ensureOwnerOnlyDirectory(at: directoryURL, using: fileManager)
        }
    }

    /// Создаёт директорию (включая промежуточные) и принудительно устанавливает POSIX-права `0o700`.
    package static func ensureOwnerOnlyDirectory(
        at directoryURL: URL,
        using fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: ownerOnlyDirectoryPermissions]
        )
        try fileManager.setAttributes(
            [.posixPermissions: ownerOnlyDirectoryPermissions],
            ofItemAtPath: directoryURL.path
        )
    }

    /// Принудительно устанавливает POSIX-права `0o600` (без бита исполнения `+x`) на файл.
    package static func ensureOwnerOnlyFilePermissions(
        at fileURL: URL,
        using fileManager: FileManager = .default
    ) throws {
        try fileManager.setAttributes(
            [.posixPermissions: ownerOnlyFilePermissions],
            ofItemAtPath: fileURL.path
        )
    }

    /// Проверяет, лежит ли канонический путь `candidatePath` внутри канонического корня `rootPath`.
    package static func isSubpath(_ candidatePath: String, withinRoot rootPath: String) -> Bool {
        if candidatePath == rootPath {
            return true
        }
        if rootPath == pathSeparator {
            return candidatePath.hasPrefix(pathSeparator)
        }
        let normalizedPrefix = rootPath.hasSuffix(pathSeparator) ? rootPath : "\(rootPath)\(pathSeparator)"
        return candidatePath.hasPrefix(normalizedPrefix)
    }

    /// Вычисляет `SHA-256` дайджест в нижнем регистре через общий примитив `CommonFoundation.SHA256Digest`.
    package static func sha256Hex(for data: Data) -> String {
        SHA256Digest.hex(for: data)
    }
}
