//
//  MCPConnectorPresetCatalog.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP/Catalog
//  Каталог популярных пресетов MCP-коннекторов для витрины настроек Settings -> Connectors (SDD AC-10 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Реестр преднастроенных популярных MCP-коннекторов для быстрого подключения в один клик (`AC-10`).
nonisolated public enum MCPConnectorPresetCatalog: Sendable {
    private enum Tokens {
        static let filesystemID = "filesystem"
        static let filesystemTitle = "Scoped Filesystem"
        static let filesystemSummary = "Direct scoped filesystem MCP provider for external directories and assets."
        static let npx = "npx"
        static let npxFlagY = "-y"
        static let currentDir = "."
        static let fsPkg = "@modelcontextprotocol/server-filesystem"
        static let gitPkg = "@modelcontextprotocol/server-git"
        static let fetchPkg = "@modelcontextprotocol/server-fetch"
        static let memPkg = "@modelcontextprotocol/server-memory"
        static let ghPkg = "@modelcontextprotocol/server-github"
        static let pgPkg = "@modelcontextprotocol/server-postgres"
        static let sqlitePkg = "@modelcontextprotocol/server-sqlite"
        static let bravePkg = "@modelcontextprotocol/server-brave-search"
        static let slackPkg = "@modelcontextprotocol/server-slack"

        static let ghTokenKey = "GITHUB_PERSONAL_ACCESS_TOKEN"
        static let pgConnKey = "POSTGRES_CONNECTION_STRING"
        static let braveKey = "BRAVE_API_KEY"
        static let linearKey = "LINEAR_API_KEY"
        static let slackKey = "SLACK_BOT_TOKEN"
        static let sentryKey = "SENTRY_AUTH_TOKEN"
        static let linearURL = "https://mcp.linear.app/mcp"
        static let sentryURL = "https://mcp.sentry.dev/mcp"
    }

    /// Список всех доступных в каталоге преднастроенных коннекторов (`AC-10`).
    public static let allPresets: [MCPConnectorPresetDescriptor] = [
        MCPConnectorPresetDescriptor(
            id: Tokens.filesystemID, title: Tokens.filesystemTitle, summary: Tokens.filesystemSummary,
            symbolName: AppSymbols.connectorPresetFilesystem,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.fsPkg, Tokens.currentDir]),
            requiredEnvKeys: [], oauthConfig: nil, defaultReadOnlyTools: ["read_file", "list_directory", "get_file_info"]
        ),
        MCPConnectorPresetDescriptor(
            id: "git", title: "Git MCP", summary: "Read repository history, branches, commits, diffs, and staging status.",
            symbolName: AppSymbols.tabChanges,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.gitPkg]),
            requiredEnvKeys: [], oauthConfig: nil, defaultReadOnlyTools: ["git_status", "git_log", "git_diff"]
        ),
        MCPConnectorPresetDescriptor(
            id: "fetch", title: "Fetch MCP", summary: "Read and convert web pages and REST endpoints to markdown.",
            symbolName: AppSymbols.tileTagScopeGlobal,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.fetchPkg]),
            requiredEnvKeys: [], oauthConfig: nil, defaultReadOnlyTools: ["fetch"]
        ),
        MCPConnectorPresetDescriptor(
            id: "memory", title: "Memory Graph MCP", summary: "Persistent knowledge graph memory across agent turns and conversations.",
            symbolName: AppSymbols.processThinkingActivity,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.memPkg]),
            requiredEnvKeys: [], oauthConfig: nil, defaultReadOnlyTools: ["read_graph", "search_nodes"]
        ),
        MCPConnectorPresetDescriptor(
            id: "github", title: "GitHub MCP", summary: "Browse repositories, inspect pull requests, read issues, and manage GitHub workflows.",
            symbolName: AppSymbols.connectorPresetGitHub,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.ghPkg]),
            requiredEnvKeys: [Tokens.ghTokenKey], oauthConfig: nil, defaultReadOnlyTools: ["search_repositories", "get_file_contents", "list_issues", "get_issue"]
        ),
        MCPConnectorPresetDescriptor(
            id: "postgres", title: "PostgreSQL Inspector", summary: "Inspect database schemas, query tables read-only, and verify relational migrations.",
            symbolName: AppSymbols.connectorPresetPostgres,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.pgPkg]),
            requiredEnvKeys: [Tokens.pgConnKey], oauthConfig: nil, defaultReadOnlyTools: ["query", "describe_table", "list_tables"]
        ),
        MCPConnectorPresetDescriptor(
            id: "sqlite", title: "SQLite Inspector", summary: "Inspect SQLite databases, query tables read-only, and analyze local database files.",
            symbolName: AppSymbols.connectorPresetPostgres,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.sqlitePkg]),
            requiredEnvKeys: [], oauthConfig: nil, defaultReadOnlyTools: ["read_query", "list_tables", "describe_table"]
        ),
        MCPConnectorPresetDescriptor(
            id: "brave-search", title: "Brave Search", summary: "Web and local news search via Brave Search API for external grounding.",
            symbolName: AppSymbols.processAnalyzing,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.bravePkg]),
            requiredEnvKeys: [Tokens.braveKey], oauthConfig: nil, defaultReadOnlyTools: ["brave_web_search", "brave_local_search"]
        ),
        MCPConnectorPresetDescriptor(
            id: "linear", title: "Linear", summary: "Sync Linear issue tracking, cycles, project updates, and team triage.",
            symbolName: AppSymbols.connectorPresetLinear,
            defaultTransport: .streamableHTTP(url: Tokens.linearURL),
            requiredEnvKeys: [Tokens.linearKey], oauthConfig: nil, defaultReadOnlyTools: ["list_issues", "get_issue", "search_issues"]
        ),
        MCPConnectorPresetDescriptor(
            id: "slack", title: "Slack Workspace", summary: "Send notifications, search workspace channels, and read thread discussions.",
            symbolName: AppSymbols.connectorPresetSlack,
            defaultTransport: .stdio(command: Tokens.npx, args: [Tokens.npxFlagY, Tokens.slackPkg]),
            requiredEnvKeys: [Tokens.slackKey], oauthConfig: nil, defaultReadOnlyTools: ["list_channels", "get_channel_history"]
        ),
        MCPConnectorPresetDescriptor(
            id: "sentry", title: "Sentry Issues", summary: "Query crash diagnostics, breadcrumbs, unresolved error events, and stacktraces.",
            symbolName: AppSymbols.connectorPresetSentry,
            defaultTransport: .streamableHTTP(url: Tokens.sentryURL),
            requiredEnvKeys: [Tokens.sentryKey], oauthConfig: nil, defaultReadOnlyTools: ["list_issues", "get_issue", "get_event"]
        )
    ]

    /// Находит дескриптор пресета по его уникальному идентификатору.
    public static func preset(forID id: String) -> MCPConnectorPresetDescriptor? {
        allPresets.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
    }

    /// Удобный алиас для поиска пресета по id.
    public static func preset(id: String) -> MCPConnectorPresetDescriptor? {
        preset(forID: id)
    }

    /// Формирует дескриптор сущности харнеса `HarnessEntityDescriptor` из выбранного пресета (`AC-10`).
    public static func makeDescriptor(
        from preset: MCPConnectorPresetDescriptor,
        scope: HarnessScope = .local,
        workingDirectoryPath: String? = nil
    ) -> HarnessEntityDescriptor {
        var resolvedTransport = preset.defaultTransport
        if let workingDirectoryPath, case let .stdio(cmd, args) = preset.defaultTransport {
            let adjustedArgs = args.map { $0 == Tokens.currentDir ? workingDirectoryPath : $0 }
            resolvedTransport = .stdio(command: cmd, args: adjustedArgs)
        }

        let sourcePath = scope == .global
            ? "~/\(SandboxTokens.userProfileRootFolderName)/\(SandboxTokens.configFolderName)/\(SandboxTokens.mcpConfigFileName)"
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
