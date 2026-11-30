// ABOUTME: EngineRuntime/MCP/MCPConnectorPresetCatalog.swift
// ROLE: Каталог преднастроенных MCP-коннекторов и фабрика детерминированных дескрипторов HarnessEntityDescriptor.
// BOUNDARIES: Чистый nonisolated-справочник без I/O, SwiftUI и AppSymbols; имена SF Symbols заданы типизированными константами.
// CONTEXT: Используется слоем Harness и RuntimeMCPManagementService для быстрой установки типовых серверов (filesystem, git, fetch, memory, github, postgres, sqlite, brave-search).

package import Domain
import EngineSandbox
import Foundation

package enum MCPConnectorPresetTokens: Sendable {
    package static let npxExecutable = "npx"
    package static let npxAutoConfirmFlag = "-y"
    package static let currentDirectoryArg = "."
    package static let homeTildePrefix = "~/"

    package static let filesystemID = "filesystem"
    package static let filesystemTitle = "Scoped Filesystem"
    package static let filesystemSummary = "Direct scoped filesystem MCP provider for external directories and assets."
    package static let filesystemSymbol = "externaldrive.badge.plus"
    package static let filesystemPackage = "@modelcontextprotocol/server-filesystem"
    package static let filesystemReadOnlyTools = ["read_file", "list_directory", "get_file_info"]

    package static let gitID = "git"
    package static let gitTitle = "Git MCP"
    package static let gitSummary = "Read repository history, branches, commits, diffs, and staging status."
    package static let gitSymbol = "point.3.connected.trianglepath.dotted"
    package static let gitPackage = "@modelcontextprotocol/server-git"
    package static let gitReadOnlyTools = ["git_status", "git_log", "git_diff"]

    package static let fetchID = "fetch"
    package static let fetchTitle = "Fetch MCP"
    package static let fetchSummary = "Read and convert web pages and REST endpoints to markdown."
    package static let fetchSymbol = "globe"
    package static let fetchPackage = "@modelcontextprotocol/server-fetch"
    package static let fetchReadOnlyTools = ["fetch"]

    package static let memoryID = "memory"
    package static let memoryTitle = "Memory Graph MCP"
    package static let memorySummary = "Persistent knowledge graph memory across agent turns and conversations."
    package static let memorySymbol = "brain"
    package static let memoryPackage = "@modelcontextprotocol/server-memory"
    package static let memoryReadOnlyTools = ["read_graph", "search_nodes"]

    package static let githubID = "github"
    package static let githubTitle = "GitHub MCP"
    package static let githubSummary = "Browse repositories, inspect pull requests, read issues, and manage GitHub workflows."
    package static let githubSymbol = "chevron.left.forwardslash.chevron.right"
    package static let githubPackage = "@modelcontextprotocol/server-github"
    package static let githubTokenKey = "GITHUB_PERSONAL_ACCESS_TOKEN"
    package static let githubReadOnlyTools = ["search_repositories", "get_file_contents", "list_issues", "get_issue"]

    package static let postgresID = "postgres"
    package static let postgresTitle = "PostgreSQL Inspector"
    package static let postgresSummary = "Inspect database schemas, query tables read-only, and verify relational migrations."
    package static let databaseSymbol = "cylinder.split.1x2"
    package static let postgresPackage = "@modelcontextprotocol/server-postgres"
    package static let postgresConnectionKey = "POSTGRES_CONNECTION_STRING"
    package static let postgresReadOnlyTools = ["query", "describe_table", "list_tables"]

    package static let sqliteID = "sqlite"
    package static let sqliteTitle = "SQLite Inspector"
    package static let sqliteSummary = "Inspect SQLite databases, query tables read-only, and analyze local database files."
    package static let sqlitePackage = "@modelcontextprotocol/server-sqlite"
    package static let sqliteReadOnlyTools = ["read_query", "list_tables", "describe_table"]

    package static let braveSearchID = "brave-search"
    package static let braveSearchTitle = "Brave Search"
    package static let braveSearchSummary = "Web and local news search via Brave Search API for external grounding."
    package static let searchSymbol = "magnifyingglass"
    package static let braveSearchPackage = "@modelcontextprotocol/server-brave-search"
    package static let braveAPIKey = "BRAVE_API_KEY"
    package static let braveReadOnlyTools = ["brave_web_search", "brave_local_search"]

    package static let linearID = "linear"
    package static let linearTitle = "Linear"
    package static let linearSummary = "Sync Linear issue tracking, cycles, project updates, and team triage."
    package static let linearSymbol = "checklist"
    package static let linearEndpointURL = "https://mcp.linear.app/mcp"
    package static let linearAPIKey = "LINEAR_API_KEY"
    package static let linearReadOnlyTools = ["list_issues", "get_issue", "search_issues"]

    package static let slackID = "slack"
    package static let slackTitle = "Slack Workspace"
    package static let slackSummary = "Send notifications, search workspace channels, and read thread discussions."
    package static let slackSymbol = "number.square"
    package static let slackPackage = "@modelcontextprotocol/server-slack"
    package static let slackBotTokenKey = "SLACK_BOT_TOKEN"
    package static let slackReadOnlyTools = ["list_channels", "get_channel_history"]

    package static let sentryID = "sentry"
    package static let sentryTitle = "Sentry Issues"
    package static let sentrySummary = "Query crash diagnostics, breadcrumbs, unresolved error events, and stacktraces."
    package static let sentrySymbol = "exclamationmark.shield"
    package static let sentryEndpointURL = "https://mcp.sentry.dev/mcp"
    package static let sentryAuthTokenKey = "SENTRY_AUTH_TOKEN"
    package static let sentryReadOnlyTools = ["list_issues", "get_issue", "get_event"]
}

/// Реестр преднастроенных популярных MCP-коннекторов для быстрого подключения в один клик.
package enum MCPConnectorPresetCatalog: Sendable {
    package static let allPresets: [MCPConnectorPresetDescriptor] = [
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.filesystemID,
            title: MCPConnectorPresetTokens.filesystemTitle,
            summary: MCPConnectorPresetTokens.filesystemSummary,
            symbolName: MCPConnectorPresetTokens.filesystemSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [
                    MCPConnectorPresetTokens.npxAutoConfirmFlag,
                    MCPConnectorPresetTokens.filesystemPackage,
                    MCPConnectorPresetTokens.currentDirectoryArg
                ]
            ),
            requiredEnvKeys: [],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.filesystemReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.gitID,
            title: MCPConnectorPresetTokens.gitTitle,
            summary: MCPConnectorPresetTokens.gitSummary,
            symbolName: MCPConnectorPresetTokens.gitSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.gitPackage]
            ),
            requiredEnvKeys: [],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.gitReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.fetchID,
            title: MCPConnectorPresetTokens.fetchTitle,
            summary: MCPConnectorPresetTokens.fetchSummary,
            symbolName: MCPConnectorPresetTokens.fetchSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.fetchPackage]
            ),
            requiredEnvKeys: [],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.fetchReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.memoryID,
            title: MCPConnectorPresetTokens.memoryTitle,
            summary: MCPConnectorPresetTokens.memorySummary,
            symbolName: MCPConnectorPresetTokens.memorySymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.memoryPackage]
            ),
            requiredEnvKeys: [],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.memoryReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.githubID,
            title: MCPConnectorPresetTokens.githubTitle,
            summary: MCPConnectorPresetTokens.githubSummary,
            symbolName: MCPConnectorPresetTokens.githubSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.githubPackage]
            ),
            requiredEnvKeys: [MCPConnectorPresetTokens.githubTokenKey],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.githubReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.postgresID,
            title: MCPConnectorPresetTokens.postgresTitle,
            summary: MCPConnectorPresetTokens.postgresSummary,
            symbolName: MCPConnectorPresetTokens.databaseSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.postgresPackage]
            ),
            requiredEnvKeys: [MCPConnectorPresetTokens.postgresConnectionKey],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.postgresReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.sqliteID,
            title: MCPConnectorPresetTokens.sqliteTitle,
            summary: MCPConnectorPresetTokens.sqliteSummary,
            symbolName: MCPConnectorPresetTokens.databaseSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.sqlitePackage]
            ),
            requiredEnvKeys: [],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.sqliteReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.braveSearchID,
            title: MCPConnectorPresetTokens.braveSearchTitle,
            summary: MCPConnectorPresetTokens.braveSearchSummary,
            symbolName: MCPConnectorPresetTokens.searchSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.braveSearchPackage]
            ),
            requiredEnvKeys: [MCPConnectorPresetTokens.braveAPIKey],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.braveReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.linearID,
            title: MCPConnectorPresetTokens.linearTitle,
            summary: MCPConnectorPresetTokens.linearSummary,
            symbolName: MCPConnectorPresetTokens.linearSymbol,
            defaultTransport: .streamableHTTP(url: MCPConnectorPresetTokens.linearEndpointURL),
            requiredEnvKeys: [MCPConnectorPresetTokens.linearAPIKey],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.linearReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.slackID,
            title: MCPConnectorPresetTokens.slackTitle,
            summary: MCPConnectorPresetTokens.slackSummary,
            symbolName: MCPConnectorPresetTokens.slackSymbol,
            defaultTransport: .stdio(
                command: MCPConnectorPresetTokens.npxExecutable,
                args: [MCPConnectorPresetTokens.npxAutoConfirmFlag, MCPConnectorPresetTokens.slackPackage]
            ),
            requiredEnvKeys: [MCPConnectorPresetTokens.slackBotTokenKey],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.slackReadOnlyTools
        ),
        MCPConnectorPresetDescriptor(
            id: MCPConnectorPresetTokens.sentryID,
            title: MCPConnectorPresetTokens.sentryTitle,
            summary: MCPConnectorPresetTokens.sentrySummary,
            symbolName: MCPConnectorPresetTokens.sentrySymbol,
            defaultTransport: .streamableHTTP(url: MCPConnectorPresetTokens.sentryEndpointURL),
            requiredEnvKeys: [MCPConnectorPresetTokens.sentryAuthTokenKey],
            oauthConfig: nil,
            defaultReadOnlyTools: MCPConnectorPresetTokens.sentryReadOnlyTools
        )
    ]

    /// Находит дескриптор пресета по идентификатору без учёта регистра.
    package static func preset(id: String) -> MCPConnectorPresetDescriptor? {
        allPresets.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
    }

    /// Формирует детерминированный `HarnessEntityDescriptor` из выбранного пресета.
    package static func makeDescriptor(
        from preset: MCPConnectorPresetDescriptor,
        scope: HarnessScope = .local,
        workingDirectoryPath: String? = nil
    ) -> HarnessEntityDescriptor {
        var resolvedTransport = preset.defaultTransport
        if let workingDirectoryPath, case let .stdio(cmd, args) = preset.defaultTransport {
            let adjustedArgs = args.map {
                $0 == MCPConnectorPresetTokens.currentDirectoryArg ? workingDirectoryPath : $0
            }
            resolvedTransport = .stdio(command: cmd, args: adjustedArgs)
        }

        let sourcePath = scope == .global
            ? "\(MCPConnectorPresetTokens.homeTildePrefix)\(SandboxTokens.userProfileRootFolderName)\(SandboxTokens.pathSeparator)\(SandboxTokens.configFolderName)\(SandboxTokens.pathSeparator)\(SandboxTokens.mcpConfigFileName)"
            : SandboxTokens.dotMCPConfigFileName

        let uniqueKey = "\(sourcePath)\(HarnessTokens.idComponentSeparator)\(preset.id)"
        let id = HarnessEntityDescriptor.makeDeterministicID(
            scope: scope,
            kind: .mcpServer,
            uniqueKey: uniqueKey
        )

        return HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: scope,
            pluginName: nil,
            title: preset.id,
            sourceDisplayPath: sourcePath,
            canonicalFilePath: sourcePath,
            payload: .mcpServer(
                transport: resolvedTransport,
                envKeys: preset.requiredEnvKeys
            )
        )
    }
}
