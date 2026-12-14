// ABOUTME: DomainTests/HarnessCatalogMCPOverrideTests.swift
// ROLE: Модульные тесты правила Local overrides Global для MCP-серверов в HarnessCatalogSnapshot.
// BOUNDARIES: Чистые Swift Testing тесты над модулем Domain без файловой системы и сети.
// CONTEXT: Верифицирует детерминированное перекрытие одноимённых глобальных MCP локальными без дублей.

import Domain
import Foundation
import Testing

@Suite("HarnessCatalogSnapshot — Local overrides Global MCP")
struct HarnessCatalogMCPOverrideTests {
    private static func makeMCP(
        scope: HarnessScope,
        title: String,
        url: String
    ) -> HarnessEntityDescriptor {
        let path = scope == .local ? ".mcp.json" : "~/.mcp-coop/config/mcp_config.json"
        let id = HarnessEntityDescriptor.makeDeterministicID(
            scope: scope,
            kind: .mcpServer,
            uniqueKey: "\(path)::\(title)"
        )
        return HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: scope,
            title: title,
            sourceDisplayPath: path,
            canonicalFilePath: "/tmp/\(scope.rawValue)/\(title).json",
            payload: .mcpServer(transport: .streamableHTTP(url: url), envKeys: [])
        )
    }

    @Test
    func `Локальный MCP перекрывает глобальный с тем же ключом без учёта регистра`() {
        let localHarness = Self.makeMCP(scope: .local, title: "Harness", url: "http://127.0.0.1:9999/mcp")
        let globalHarness = Self.makeMCP(scope: .global, title: "harness", url: "http://127.0.0.1:8787/mcp")
        let globalGithub = Self.makeMCP(scope: .global, title: "github", url: "https://mcp.github.example/mcp")

        let catalog = HarnessCatalogSnapshot(items: [localHarness, globalHarness, globalGithub])

        #expect(catalog.overriddenGlobalMCPKeys == ["harness"])
        #expect(catalog.effectiveMCPServers.map(\.id) == [localHarness.id, globalGithub.id])
        #expect(
            HarnessCatalogSnapshot.overriddenGlobalMCPKeys(
                localTitles: ["Harness"],
                globalTitles: ["harness", "github"]
            ) == ["harness"]
        )

        let bound = catalog.resolvedBoundNames(excluding: [])
        #expect(bound.mcpServers.count == 2)
    }

    @Test
    func `Без совпадения ключей сохраняются все локальные и глобальные серверы`() {
        let localDB = Self.makeMCP(scope: .local, title: "postgres", url: "http://127.0.0.1:5432/mcp")
        let globalHarness = Self.makeMCP(scope: .global, title: "harness", url: "http://127.0.0.1:8787/mcp")

        let catalog = HarnessCatalogSnapshot(items: [localDB, globalHarness])

        #expect(catalog.overriddenGlobalMCPKeys.isEmpty)
        #expect(catalog.effectiveMCPServers.count == 2)
    }

    @Test
    func `MCPServerConfigurationDraft фабрики и withScope сохраняют поля конфигурации`() {
        let descriptor = Self.makeMCP(scope: .global, title: "harness", url: "http://127.0.0.1:8787/mcp")
        let localDraft = MCPServerConfigurationDraft(descriptor: descriptor, scope: .local)
        #expect(localDraft?.serverKey == "harness")
        #expect(localDraft?.scope == .local)
        #expect(localDraft?.withScope(.global).scope == .global)
    }

    @Test
    func `makeMCPServerID нормализует ключ и изолирует local от global`() {
        let localA = HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: " Harness ")
        let localB = HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: "harness")
        let globalA = HarnessEntityDescriptor.makeMCPServerID(scope: .global, serverKey: "harness")

        #expect(localA == localB)
        #expect(localA != globalA)
    }

    @Test
    func `mergeMCPServers объединяет дубликаты плагинов и соблюдает приоритет источников`() {
        let id = HarnessEntityDescriptor.makeMCPServerID(scope: .local, serverKey: "harness")
        let agentsPlugin = HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: .local,
            pluginName: "mcp-coop",
            title: "harness",
            sourceDisplayPath: ".agents/plugins/mcp-coop/mcp_config.json",
            canonicalFilePath: "/tmp/p/.agents/plugins/mcp-coop/mcp_config.json",
            payload: .mcpServer(transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"), envKeys: [])
        )
        let rootPlugin = HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: .local,
            pluginName: "mcp-coop",
            title: "harness",
            sourceDisplayPath: "plugins/mcp-coop/mcp_config.json",
            canonicalFilePath: "/tmp/p/plugins/mcp-coop/mcp_config.json",
            payload: .mcpServer(transport: .streamableHTTP(url: "http://127.0.0.1:8787/mcp"), envKeys: [])
        )
        let hiddenConfig = HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: .local,
            pluginName: nil,
            title: "harness",
            sourceDisplayPath: ".agents/mcp_config.json",
            canonicalFilePath: "/tmp/p/.agents/mcp_config.json",
            payload: .mcpServer(transport: .streamableHTTP(url: "http://127.0.0.1:8888/mcp"), envKeys: [])
        )
        let rootDotMCP = HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: .local,
            pluginName: nil,
            title: "harness",
            sourceDisplayPath: ".mcp.json",
            canonicalFilePath: "/tmp/p/.mcp.json",
            payload: .mcpServer(transport: .streamableHTTP(url: "http://127.0.0.1:9999/mcp"), envKeys: [])
        )

        let pluginsOnly = HarnessCatalogSnapshot.mergeMCPServers([agentsPlugin, rootPlugin])
        #expect(pluginsOnly.count == 1)

        let withHidden = HarnessCatalogSnapshot.mergeMCPServers([agentsPlugin, rootPlugin, hiddenConfig])
        #expect(withHidden.count == 1)
        #expect(withHidden.first?.sourceDisplayPath == ".agents/mcp_config.json")

        let withRoot = HarnessCatalogSnapshot.mergeMCPServers([agentsPlugin, hiddenConfig, rootDotMCP])
        #expect(withRoot.count == 1)
        #expect(withRoot.first?.sourceDisplayPath == ".mcp.json")
        #expect(withRoot.first?.pluginName == nil)
    }
}
