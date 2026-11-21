// ABOUTME: DomainTests/HarnessControlDeckTests.swift
// ROLE: Unit-тесты для HarnessEffectiveStateResolver, HarnessMCPOrderEngine и обратной совместимости Codable.
// BOUNDARIES: Чистые Swift Testing тесты без UI и дискового I/O.
// CONTEXT: Проверяет поагентное наследование [MA]/[SA], бюджет токенов, Eager/Lazy и 3-групповую сортировку MCP.

import Domain
import Foundation
import Testing

@Suite("Harness Control Deck Domain Engines")
struct HarnessControlDeckTests {
    private static func makeCatalog() -> HarnessCatalogSnapshot {
        HarnessCatalogSnapshot(items: [
            HarnessEntityDescriptor(
                id: "local:rule:agents",
                kind: .rule,
                scope: .local,
                title: "AGENTS.md",
                sourceDisplayPath: "AGENTS.md",
                canonicalFilePath: "/tmp/AGENTS.md",
                payload: .rule(sectionCount: 3, estimatedTokens: 420, sectionHeadings: ["Overview", "Rules", "Tests"])
            ),
            HarnessEntityDescriptor(
                id: "global:skill:swift",
                kind: .skill,
                scope: .global,
                title: "swift",
                sourceDisplayPath: "~/.mcp-coop/skills/swift/SKILL.md",
                canonicalFilePath: "/tmp/swift/SKILL.md",
                payload: .skill(
                    description: "Swift 6.2 idioms",
                    scriptNames: ["check.sh"],
                    referenceNames: [],
                    compatibility: nil,
                    allowedTools: ["read_file"]
                )
            ),
            HarnessEntityDescriptor(
                id: "local:hook:pre",
                kind: .hookEvent,
                scope: .local,
                title: "PreToolUse",
                sourceDisplayPath: ".mcp-coop/hooks.json",
                canonicalFilePath: "/tmp/hooks.json",
                payload: .hookEvent(
                    event: .preToolUse,
                    groupName: "safety",
                    commands: ["echo check"],
                    matchers: ["shell"],
                    timeouts: [10]
                )
            ),
            HarnessEntityDescriptor(
                id: "local:mcp:github",
                kind: .mcpServer,
                scope: .local,
                title: "github",
                sourceDisplayPath: ".mcp.json",
                canonicalFilePath: "/tmp/.mcp.json",
                payload: .mcpServer(
                    transport: .streamableHTTP(url: "https://api.githubcopilot.com/mcp/"),
                    envKeys: ["GITHUB_TOKEN"]
                )
            )
        ])
    }

    private static func makeMCP(id: String, title: String, status: MCPServerRuntimeStatus,
                                toolsCount: Int = 0) -> MCPServerSessionSnapshot {
        let tools = (0 ..< toolsCount).map { idx in
            MCPDiscoveredToolDescriptor(
                serverID: id,
                serverTitle: title,
                toolName: "tool_\(idx)",
                description: "Tool \(idx)"
            )
        }
        return MCPServerSessionSnapshot(
            serverID: id,
            serverTitle: title,
            scope: .local,
            transport: .stdio(command: "npx", args: []),
            status: status,
            discoveredTools: tools
        )
    }

    @Test
    func `Effective state resolver: [MA] default-on, [SA] default-off, Role Default and Session Override`() {
        let catalog = Self.makeCatalog()
        let sa1 = AgentActorTag.subAgent(index: 1)
        let sa2 = AgentActorTag.subAgent(index: 2)

        // [MA] defaults to all enabled
        let maDisabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .mainAgent,
            catalog: catalog,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        )
        #expect(maDisabled.isEmpty)

        // [SA-1] without role default starts default-off (all disabled)
        let sa1Disabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: sa1,
            catalog: catalog,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        )
        #expect(sa1Disabled.count == 4)
        #expect(!HarnessEffectiveStateResolver.hasSessionOverride(
            for: sa1,
            catalog: catalog,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        ))

        // [SA-2] with Role Default uses Role Default; Session Override takes precedence and marks hasSessionOverride
        let roleDefaults: [AgentActorTag: Set<String>] = [sa2: ["local:hook:pre", "local:mcp:github"]]
        let sessionOverrides: [AgentActorTag: Set<String>] = [sa2: ["local:hook:pre"]]

        let sa2Effective = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: sa2,
            catalog: catalog,
            sessionDisabledByAgent: sessionOverrides,
            roleDefaultDisabledByAgent: roleDefaults
        )
        #expect(sa2Effective == ["local:hook:pre"])
        #expect(HarnessEffectiveStateResolver.hasSessionOverride(
            for: sa2,
            catalog: catalog,
            sessionDisabledByAgent: sessionOverrides,
            roleDefaultDisabledByAgent: roleDefaults
        ))
    }

    @Test
    func `Summary computes rule tokens and Eager/Lazy threshold at 20 tools`() {
        let catalog = Self.makeCatalog()
        let mcp = Self.makeMCP(
            id: "local:mcp:github",
            title: "github",
            status: .connected(toolsCount: 21, resourcesCount: 0, promptsCount: 0),
            toolsCount: 21
        )

        let summary = HarnessEffectiveStateResolver.makeSummary(
            for: .mainAgent,
            catalog: catalog,
            mcpSnapshotsByServerID: ["local:mcp:github": mcp],
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        )

        #expect(summary.enabledRulesCount == 1)
        #expect(summary.estimatedRuleTokens == 420)
        #expect(summary.activeMCPToolsCount == 21)
        #expect(summary.isMCPLazyDisclosureActive == true)
    }

    @Test
    func `MCP order engine maintains Pinned -> Active -> Inactive and reorders only within group`() {
        let s1 = Self.makeMCP(id: "s1", title: "Alpha", status: .disconnected)
        let s2 = Self.makeMCP(
            id: "s2",
            title: "Beta",
            status: .connected(toolsCount: 2, resourcesCount: 0, promptsCount: 0)
        )
        let s3 = Self.makeMCP(id: "s3", title: "Gamma", status: .disconnected)
        let s4 = Self.makeMCP(id: "s4", title: "Delta", status: .disconnected)
        let snapshots = [s4, s3, s2, s1]

        let initialRibbon = SessionTileListSnapshot(orderedTileIDs: ["s4", "s3", "s2", "s1"], pinnedTileIDs: ["s1"])
        let ordered = HarnessMCPOrderEngine.orderedSnapshots(
            from: snapshots,
            enabledServerIDs: ["s2", "s3"],
            ribbonSnapshot: initialRibbon
        )
        // Pinned: s1; Active: s3, s2; Inactive: s4
        #expect(ordered.map(\.serverID) == ["s1", "s3", "s2", "s4"])

        // Reordering s2 before s3 (both Active) succeeds
        let reorderedSameGroup = HarnessMCPOrderEngine.reorder(
            sourceID: "s2",
            before: "s3",
            in: initialRibbon,
            snapshots: snapshots,
            enabledServerIDs: ["s2", "s3"]
        )
        #expect(reorderedSameGroup.orderedTileIDs == ["s1", "s2", "s3", "s4"])

        // Reordering s4 (Inactive) before s2 (Active) is ignored (cross-group forbidden)
        let crossGroup = HarnessMCPOrderEngine.reorder(
            sourceID: "s4",
            before: "s2",
            in: reorderedSameGroup,
            snapshots: snapshots,
            enabledServerIDs: ["s2", "s3"]
        )
        #expect(crossGroup.orderedTileIDs == ["s1", "s2", "s3", "s4"])
    }

    @Test
    func `Backward-compatible Codable decoding for SessionWorkspaceSnapshot and AgentManifestDescriptor`() throws {
        let legacyWorkspaceJSON = #"{"selectedAgentCode":"MA","agentsByCode":{}}"#
        let workspace = try JSONDecoder().decode(SessionWorkspaceSnapshot.self, from: Data(legacyWorkspaceJSON.utf8))
        #expect(workspace.mcpRibbonSnapshot == nil)
        #expect(workspace.harnessRibbonSnapshotsByKind == nil)

        let legacyAgentJSON = #"{"id":"sa-1","actorTag":{"subAgent":{"index":1}},"name":"Explorer","description":"Read","systemPrompt":"Prompt"}"#
        let agent = try JSONDecoder().decode(AgentManifestDescriptor.self, from: Data(legacyAgentJSON.utf8))
        #expect(agent.hasCustomHarnessDefaults == false)
    }

    @Test
    func `Skill and Rule estimatedDeckTokens compute truthful non-negative estimates`() {
        let catalog = Self.makeCatalog()
        let rule = catalog.rules[0]
        let skill = catalog.skills[0]
        let hook = catalog.hooks[0]

        #expect(rule.estimatedDeckTokens == 420)
        #expect(skill.estimatedDeckTokens > 0)
        #expect(hook.estimatedDeckTokens == 0)
    }

    @Test
    func `Rules and Skills keep position when toggled (Pinned -> Unpinned only), while Hooks follow lifecycle order`() {
        let ruleA = HarnessEntityDescriptor(
            id: "local:rule:a",
            kind: .rule,
            scope: .local,
            title: "Alpha.md",
            sourceDisplayPath: "Alpha.md",
            canonicalFilePath: "/tmp/Alpha.md",
            payload: .rule(sectionCount: 1, estimatedTokens: 100, sectionHeadings: [])
        )
        let ruleB = HarnessEntityDescriptor(
            id: "local:rule:b",
            kind: .rule,
            scope: .local,
            title: "Beta.md",
            sourceDisplayPath: "Beta.md",
            canonicalFilePath: "/tmp/Beta.md",
            payload: .rule(sectionCount: 1, estimatedTokens: 100, sectionHeadings: [])
        )
        let ruleC = HarnessEntityDescriptor(
            id: "local:rule:c",
            kind: .rule,
            scope: .local,
            title: "Gamma.md",
            sourceDisplayPath: "Gamma.md",
            canonicalFilePath: "/tmp/Gamma.md",
            payload: .rule(sectionCount: 1, estimatedTokens: 100, sectionHeadings: [])
        )

        let rules = [ruleA, ruleB, ruleC]
        let orderWithNoneEnabled = HarnessEntityOrderEngine.orderedEntities(
            from: rules,
            enabledIDs: [],
            ribbonSnapshot: nil
        )
        let orderWithOnlyCEnabled = HarnessEntityOrderEngine.orderedEntities(
            from: rules,
            enabledIDs: [ruleC.id],
            ribbonSnapshot: nil
        )
        #expect(orderWithNoneEnabled.map(\.id) == [ruleA.id, ruleB.id, ruleC.id])
        #expect(orderWithOnlyCEnabled.map(\.id) == [ruleA.id, ruleB.id, ruleC.id])

        // Pinning ruleC moves it to Pinned group
        let pinnedC = HarnessEntityOrderEngine.togglePin(entityID: ruleC.id, in: nil, entities: rules)
        let orderAfterPin = HarnessEntityOrderEngine.orderedEntities(
            from: rules,
            enabledIDs: [],
            ribbonSnapshot: pinnedC
        )
        #expect(orderAfterPin.map(\.id) == [ruleC.id, ruleA.id, ruleB.id])

        // Reordering ruleB before ruleA (both Unpinned) succeeds; cross-group (Unpinned before Pinned) is ignored
        let reorderedUnpinned = HarnessEntityOrderEngine.reorder(
            sourceID: ruleB.id,
            before: ruleA.id,
            in: pinnedC,
            entities: rules
        )
        #expect(reorderedUnpinned.orderedTileIDs == [ruleC.id, ruleB.id, ruleA.id])

        let crossGroupAttempt = HarnessEntityOrderEngine.reorder(
            sourceID: ruleB.id,
            before: ruleC.id,
            in: reorderedUnpinned,
            entities: rules
        )
        #expect(crossGroupAttempt.orderedTileIDs == [ruleC.id, ruleB.id, ruleA.id])

        // Hooks always sort by lifecycleSortOrder
        let stopHook = HarnessEntityDescriptor(
            id: "hook:stop",
            kind: .hookEvent,
            scope: .local,
            title: "Stop",
            sourceDisplayPath: "hooks.json",
            canonicalFilePath: "/tmp/hooks.json",
            payload: .hookEvent(event: .stop, groupName: "", commands: [], matchers: [], timeouts: [])
        )
        let startHook = HarnessEntityDescriptor(
            id: "hook:start",
            kind: .hookEvent,
            scope: .local,
            title: "SessionStart",
            sourceDisplayPath: "hooks.json",
            canonicalFilePath: "/tmp/hooks.json",
            payload: .hookEvent(event: .sessionStart, groupName: "", commands: [], matchers: [], timeouts: [])
        )
        let orderedHooks = HarnessEntityOrderEngine.orderedEntities(
            from: [stopHook, startHook],
            enabledIDs: [],
            ribbonSnapshot: nil
        )
        #expect(orderedHooks.map(\.id) == [startHook.id, stopHook.id])
    }
}
