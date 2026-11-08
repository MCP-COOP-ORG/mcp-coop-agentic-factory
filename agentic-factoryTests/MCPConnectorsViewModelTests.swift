//
//  MCPConnectorsViewModelTests.swift
//  agentic-factoryTests
//  Features/Workspace/ViewModels
//  Модульные тесты интеграции MCP-коннекторов в SettingsSection и WorkspaceViewModel:
//  живые снимки сессий, статус-аксессуары и теги плиток, клики и тумблеры привязки,
//  а также баннер эскалации безопасности к пользователю (AC-9..AC-12 / Swift Testing / @MainActor)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("MCPConnectorsViewModel Tests", .serialized)
@MainActor
struct MCPConnectorsViewModelTests {

    // MARK: - Тестовые фикстуры дескрипторов харнеса и серверов MCP

    private static func makeSampleHarnessCatalog() -> HarnessCatalogSnapshot {
        let server1 = HarnessEntityDescriptor(
            id: "mcp-server-github",
            kind: .mcpServer,
            scope: .global,
            title: "github",
            sourceDisplayPath: "~/.mcp-coop/config/mcp_config.json",
            canonicalFilePath: "/tmp/mcp_config.json",
            payload: .mcpServer(
                transport: .stdio(command: "npx", args: ["-y", "@modelcontextprotocol/server-github"]),
                envKeys: ["GITHUB_PERSONAL_ACCESS_TOKEN"]
            )
        )
        let server2 = HarnessEntityDescriptor(
            id: "mcp-server-postgres",
            kind: .mcpServer,
            scope: .local,
            title: "postgres",
            sourceDisplayPath: "~/project/.mcp.json",
            canonicalFilePath: "/tmp/.mcp.json",
            payload: .mcpServer(
                transport: .stdio(command: "npx", args: ["-y", "@modelcontextprotocol/server-postgres"]),
                envKeys: ["POSTGRES_CONNECTION_STRING"]
            )
        )
        let server3 = HarnessEntityDescriptor(
            id: "mcp-server-slack",
            kind: .mcpServer,
            scope: .global,
            title: "slack",
            sourceDisplayPath: "~/.mcp-coop/config/mcp_config.json",
            canonicalFilePath: "/tmp/mcp_config.json",
            payload: .mcpServer(
                transport: .stdio(command: "npx", args: ["-y", "@modelcontextprotocol/server-slack"]),
                envKeys: ["SLACK_BOT_TOKEN"]
            )
        )
        let server4 = HarnessEntityDescriptor(
            id: "mcp-server-linear",
            kind: .mcpServer,
            scope: .local,
            title: "linear",
            sourceDisplayPath: "~/project/.mcp.json",
            canonicalFilePath: "/tmp/.mcp.json",
            payload: .mcpServer(
                transport: .streamableHTTP(url: "https://mcp.linear.app/mcp"),
                envKeys: ["LINEAR_API_KEY"]
            )
        )
        let skillItem = HarnessEntityDescriptor(
            id: "skill-clean-arch",
            kind: .skill,
            scope: .local,
            title: "clean-arch",
            sourceDisplayPath: "~/project/.agents/skills/clean-arch/SKILL.md",
            canonicalFilePath: "/tmp/SKILL.md",
            payload: .skill(
                description: "Clean Architecture guidelines",
                scriptNames: [],
                referenceNames: [],
                compatibility: nil,
                allowedTools: []
            )
        )
        let ruleItem = HarnessEntityDescriptor(
            id: "rule-agents",
            kind: .rule,
            scope: .local,
            title: "AGENTS.md",
            sourceDisplayPath: "~/project/AGENTS.md",
            canonicalFilePath: "/tmp/AGENTS.md",
            payload: .rule(
                sectionCount: 3,
                estimatedTokens: 1200,
                sectionHeadings: ["Rule 1", "Rule 2"]
            )
        )

        return HarnessCatalogSnapshot(items: [server1, server2, server3, server4, skillItem, ruleItem])
    }

    // MARK: - 1. Тесты SettingsSection.connectors (AC-10)

    @Test("SettingsSection contains .connectors with non-empty iconName, title, and subtitle")
    func settingsSectionConnectorsProperties() {
        // Проверяем наличие .connectors в общем перечислении разделов настроек
        #expect(SettingsSection.allCases.contains(.connectors))

        let section = SettingsSection.connectors
        #expect(section.id == "connectors")
        #expect(section.group == .settings)

        // Проверяем, что иконка, заголовок и описание не пустые
        #expect(!section.iconName.isEmpty)
        #expect(!section.title.isEmpty)
        #expect(!section.subtitle.isEmpty)

        // Проверяем корректность идентификаторов доступности
        #expect(section.navigationAccessibilityID == AppAccessibilityIDs.settingsNavConnectors)
        #expect(section.pageTitleAccessibilityID == AppAccessibilityIDs.settingsConnectorsTitle)
    }

    // MARK: - 2. Тесты applyMCPServerSnapshots в WorkspaceViewModel (AC-11)

    @Test("applyMCPServerSnapshots updates mcpServerSnapshots and updates tile statusAccessory and tag")
    func applyMCPServerSnapshotsUpdatesTiles() {
        let viewModel = WorkspaceViewModel()
        let catalog = Self.makeSampleHarnessCatalog()
        viewModel.applyHarnessCatalog(catalog)

        // Формируем 4 снимка с различными статусами рантайма
        let snapshots: [String: MCPServerRuntimeSnapshot] = [
            "mcp-server-github": .ready(serverID: "mcp-server-github", toolsCount: 4, title: "github"),
            "mcp-server-postgres": .needsAuth(serverID: "mcp-server-postgres", title: "postgres"),
            "mcp-server-slack": .connecting(serverID: "mcp-server-slack", title: "slack"),
            "mcp-server-linear": .failed(serverID: "mcp-server-linear", title: "linear", message: "Connection refused")
        ]

        viewModel.applyMCPServerSnapshots(snapshots)

        // 1. Проверяем, что словарь снимков в ViewModel обновился по ID серверов
        #expect(viewModel.mcpServerSnapshots.count == 4)
        #expect(viewModel.mcpServerSnapshots["mcp-server-github"]?.status == .connected(toolsCount: 4, resourcesCount: 0, promptsCount: 0))
        #expect(viewModel.mcpServerSnapshots["mcp-server-postgres"]?.status.requiresAuthentication == true)
        #expect(viewModel.mcpServerSnapshots["mcp-server-slack"]?.status == .connecting)
        #expect(viewModel.mcpServerSnapshots["mcp-server-linear"]?.status == .error(message: "Connection refused"))

        // 2. Проверяем плитки MCP в activeSession.harnessItems
        let harnessMCPTiles = viewModel.activeSession.harnessItems.filter { $0.kind == .mcp }
        #expect(harnessMCPTiles.count == 4)

        // Готовый сервер (.ready): статус .connected и тег со статусом "Connected"
        let githubTile = harnessMCPTiles.first { $0.id == "mcp-server-github" }
        #expect(githubTile != nil)
        #expect(githubTile?.statusAccessory == .connected)
        #expect(githubTile?.tag?.valueText == "Connected")

        // Сервер, требующий авторизации (.needsAuth): статус .needsAuth и тег "Auth Required"
        let postgresTile = harnessMCPTiles.first { $0.id == "mcp-server-postgres" }
        #expect(postgresTile != nil)
        #expect(postgresTile?.statusAccessory == .needsAuth)
        #expect(postgresTile?.tag?.valueText == "Auth Required")

        // Подключающийся сервер (.connecting): статус .starting и тег "Connecting"
        let slackTile = harnessMCPTiles.first { $0.id == "mcp-server-slack" }
        #expect(slackTile != nil)
        #expect(slackTile?.statusAccessory == .starting)
        #expect(slackTile?.tag?.valueText == "Connecting")

        // Сервер с ошибкой (.failed): статус .error и тег "Error"
        let linearTile = harnessMCPTiles.first { $0.id == "mcp-server-linear" }
        #expect(linearTile != nil)
        #expect(linearTile?.statusAccessory == .error)
        #expect(linearTile?.tag?.valueText == "Error")

        // 3. Проверяем плитки MCP в activeSession.pipelineItems (аксессуары кольца активности / ошибки)
        let pipelineMCPTiles = viewModel.activeSession.pipelineItems.filter { $0.kind == .mcp }
        let pipelineLinearTile = pipelineMCPTiles.first { $0.id == "mcp-server-linear" }
        #expect(pipelineLinearTile?.statusAccessory == .error)

        let pipelineSlackTile = pipelineMCPTiles.first { $0.id == "mcp-server-slack" }
        #expect(pipelineSlackTile?.statusAccessory == .starting)

        let pipelinePostgresTile = pipelineMCPTiles.first { $0.id == "mcp-server-postgres" }
        #expect(pipelinePostgresTile?.statusAccessory == .needsAuth)

        let pipelineGithubTile = pipelineMCPTiles.first { $0.id == "mcp-server-github" }
        #expect(pipelineGithubTile?.statusAccessory == .connected)
    }

    // MARK: - 3. Тесты handleHarnessTileSingleClick (AC-11)

    @Test("handleHarnessTileSingleClick sets popover ID for MCP tiles without toggling isEnabled, and toggles isEnabled for skills/rules")
    func handleHarnessTileSingleClickBehavior() {
        let viewModel = WorkspaceViewModel()
        let catalog = Self.makeSampleHarnessCatalog()
        viewModel.applyHarnessCatalog(catalog)

        // 1. Одиночный клик по плитке MCP открывает поповер (activeMCPPopoverTileID), но НЕ меняет активность (isEnabled)
        guard let mcpTile = viewModel.activeSession.harnessItems.first(where: { $0.kind == .mcp }) else {
            Issue.record("MCP tile not found in harnessItems")
            return
        }
        let initialMCPEnabled = mcpTile.isEnabled
        #expect(initialMCPEnabled == true)

        viewModel.handleHarnessTileSingleClick(mcpTile)
        #expect(viewModel.activeMCPPopoverTileID == mcpTile.id)

        let mcpTileAfterClick = viewModel.activeSession.harnessItems.first(where: { $0.id == mcpTile.id })
        #expect(mcpTileAfterClick?.isEnabled == initialMCPEnabled)

        // 2. Одиночный клик по плитке навыка (skill) переключает isEnabled и сбрасывает activeMCPPopoverTileID
        guard let skillTile = viewModel.activeSession.harnessItems.first(where: { $0.id == "skill-clean-arch" }) else {
            Issue.record("Skill tile not found in harnessItems")
            return
        }
        let initialSkillEnabled = skillTile.isEnabled
        #expect(initialSkillEnabled == true)

        viewModel.handleHarnessTileSingleClick(skillTile)
        #expect(viewModel.activeMCPPopoverTileID == nil)

        let skillTileAfterClick = viewModel.activeSession.harnessItems.first(where: { $0.id == skillTile.id })
        #expect(skillTileAfterClick?.isEnabled == false)

        // 3. Одиночный клик по плитке правила (rule) аналогично переключает isEnabled
        guard let ruleTile = viewModel.activeSession.harnessItems.first(where: { $0.id == "rule-agents" }) else {
            Issue.record("Rule tile not found in harnessItems")
            return
        }
        let initialRuleEnabled = ruleTile.isEnabled
        #expect(initialRuleEnabled == true)

        viewModel.handleHarnessTileSingleClick(ruleTile)
        let ruleTileAfterClick = viewModel.activeSession.harnessItems.first(where: { $0.id == ruleTile.id })
        #expect(ruleTileAfterClick?.isEnabled == false)
    }

    // MARK: - 4. Тесты toggleMCPTileEnabled (AC-6, AC-11)

    @Test("toggleMCPTileEnabled flips isEnabled in activeSession harness items")
    func toggleMCPTileEnabledFlipsState() {
        let viewModel = WorkspaceViewModel()
        let catalog = Self.makeSampleHarnessCatalog()
        viewModel.applyHarnessCatalog(catalog)

        guard let initialTile = viewModel.activeSession.harnessItems.first(where: { $0.id == "mcp-server-github" }) else {
            Issue.record("GitHub MCP tile not found in harnessItems")
            return
        }
        #expect(initialTile.isEnabled == true)

        // Первое переключение: выключает привязку (isEnabled -> false)
        viewModel.toggleMCPTileEnabled(id: "mcp-server-github")
        let tileAfterFirstToggle = viewModel.activeSession.harnessItems.first(where: { $0.id == "mcp-server-github" })
        #expect(tileAfterFirstToggle?.isEnabled == false)

        // Второе переключение: возвращает в активное состояние (isEnabled -> true)
        viewModel.toggleMCPTileEnabled(id: "mcp-server-github")
        let tileAfterSecondToggle = viewModel.activeSession.harnessItems.first(where: { $0.id == "mcp-server-github" })
        #expect(tileAfterSecondToggle?.isEnabled == true)
    }

    // MARK: - 5. Тесты dismissPendingMCPEscalation (AC-9)

    @Test("dismissPendingMCPEscalation removes active escalation request")
    func dismissPendingMCPEscalationClearsEvent() {
        let viewModel = WorkspaceViewModel()

        let sampleEvent = MCPUserEscalationEvent(
            serverID: "mcp-server-github",
            serverTitle: "github",
            kind: .destructiveToolConfirmation(
                toolName: "delete_repository",
                argumentsSummary: "repo=MCP-COOP-DAO/agentic-factory"
            )
        )

        // Заполняем pendingMCPEscalations тестовым событием эскалации
        viewModel.pendingMCPEscalations = [sampleEvent]
        #expect(viewModel.pendingMCPEscalations.count == 1)
        #expect(viewModel.activeMCPEscalationRequest?.serverID == "mcp-server-github")

        // Отклоняем/закрываем эскалацию
        viewModel.dismissPendingMCPEscalation()

        // Проверяем, что событие очищено
        #expect(viewModel.pendingMCPEscalations.isEmpty)
        #expect(viewModel.activeMCPEscalationRequest == nil)
    }

    // MARK: - 6. Тесты обнаруженных ресурсов и действий поповера (AC-11, AC-12)

    @Test("availableMCPResources aggregates and sorts resources across all server snapshots")
    func availableMCPResourcesAggregatesAndSorts() {
        let viewModel = WorkspaceViewModel()

        let resourceA = MCPDiscoveredResourceDescriptor(
            serverID: "server-1",
            serverTitle: "GitHub",
            uri: "github://repo/readme",
            name: "Zeta Readme"
        )
        let resourceB = MCPDiscoveredResourceDescriptor(
            serverID: "server-2",
            serverTitle: "Postgres",
            uri: "postgres://schema/users",
            name: "Alpha Users Table"
        )

        let snapshot1 = MCPServerSessionSnapshot(
            serverID: "server-1",
            serverTitle: "GitHub",
            scope: .global,
            transport: .stdio(command: "npx", args: []),
            status: .connected(toolsCount: 0, resourcesCount: 1, promptsCount: 0),
            discoveredResources: [resourceA]
        )
        let snapshot2 = MCPServerSessionSnapshot(
            serverID: "server-2",
            serverTitle: "Postgres",
            scope: .local,
            transport: .stdio(command: "npx", args: []),
            status: .connected(toolsCount: 0, resourcesCount: 1, promptsCount: 0),
            discoveredResources: [resourceB]
        )

        viewModel.applyMCPServerSnapshots(["server-1": snapshot1, "server-2": snapshot2])

        let resources = viewModel.availableMCPResources
        #expect(resources.count == 2)
        // Проверяем сортировку по имени (Alpha перед Zeta)
        #expect(resources.first?.name == "Alpha Users Table")
        #expect(resources.last?.name == "Zeta Readme")
    }

    @Test("attachMCPResource invokes callback and dismisses resource picker")
    func attachMCPResourceInvokesCallback() {
        let viewModel = WorkspaceViewModel()
        viewModel.isMCPResourcePickerPresented = true

        var attachedServerID: String?
        var attachedURI: String?

        viewModel.onAttachMCPResourceRequested = { serverID, uri in
            attachedServerID = serverID
            attachedURI = uri
        }

        viewModel.attachMCPResource(serverID: "server-1", uri: "github://repo/file.swift")

        #expect(attachedServerID == "server-1")
        #expect(attachedURI == "github://repo/file.swift")
        #expect(viewModel.isMCPResourcePickerPresented == false)
    }
}
