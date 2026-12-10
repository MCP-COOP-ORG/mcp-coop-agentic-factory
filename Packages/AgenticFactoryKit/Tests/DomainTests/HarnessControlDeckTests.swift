// ABOUTME: DomainTests/HarnessControlDeckTests.swift
// ROLE: Unit-тесты для HarnessEffectiveStateResolver, HarnessMCPOrderEngine и Codable round-trip.
// BOUNDARIES: Чистые Swift Testing тесты без UI и дискового I/O.
// CONTEXT: Проверяет поагентное наследование харнеса, бюджет токенов, Eager/Lazy и 3-групповую сортировку MCP.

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
    func `Effective state resolver: root coordinator default-on, child roles inherit coordinator default, Role Default and Session Override`() {
        let explorer = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let implementer = AgentInstanceID(roleSlug: "implementer", ordinal: 1)

        // Root coordinator defaults to all enabled
        let rootDisabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: .defaultRoot,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        )
        #expect(rootDisabled.isEmpty)

        // Explorer without own role default inherits coordinator default (empty when coordinator has none)
        let explorerDisabled = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: explorer,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        )
        #expect(explorerDisabled.isEmpty)
        #expect(!HarnessEffectiveStateResolver.hasSessionOverride(
            for: explorer,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: [:]
        ))

        // Explorer without own role default inherits coordinator's saved Role Default
        let coordinatorDefaults: [AgentInstanceID: Set<String>] = [.defaultRoot: ["local:rule:a"]]
        let explorerInherited = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: explorer,
            sessionDisabledByAgent: [:],
            roleDefaultDisabledByAgent: coordinatorDefaults
        )
        #expect(explorerInherited == ["local:rule:a"])

        // Implementer with Role Default uses Role Default; Session Override takes precedence and marks
        // hasSessionOverride
        let roleDefaults: [AgentInstanceID: Set<String>] = [implementer: ["local:hook:pre", "local:mcp:github"]]
        let sessionOverrides: [AgentInstanceID: Set<String>] = [implementer: ["local:hook:pre"]]

        let implementerEffective = HarnessEffectiveStateResolver.effectiveDisabledIDs(
            for: implementer,
            sessionDisabledByAgent: sessionOverrides,
            roleDefaultDisabledByAgent: roleDefaults
        )
        #expect(implementerEffective == ["local:hook:pre"])
        #expect(HarnessEffectiveStateResolver.hasSessionOverride(
            for: implementer,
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
            for: .defaultRoot,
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
    func `Clean Codable round-trip for SessionWorkspaceSnapshot and AgentManifestDescriptor`() throws {
        let workspaceSnapshot = SessionWorkspaceSnapshot(selectedAgentCode: AgentInstanceID.defaultRoot.code)
        let workspaceData = try JSONEncoder().encode(workspaceSnapshot)
        let workspace = try JSONDecoder().decode(SessionWorkspaceSnapshot.self, from: workspaceData)
        #expect(workspace.selectedAgentCode == "coordinator-1")
        #expect(workspace.mcpRibbonSnapshot == nil)
        #expect(workspace.harnessRibbonSnapshotsByKind == nil)

        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let originalManifest = AgentManifestDescriptor(
            id: explorerID.id,
            actorTag: explorerID,
            name: "Explorer",
            description: "Read-only codebase investigator",
            systemPrompt: "Prompt"
        )
        let manifestData = try JSONEncoder().encode(originalManifest)
        let agent = try JSONDecoder().decode(AgentManifestDescriptor.self, from: manifestData)
        #expect(agent == originalManifest)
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
        let ruleA = makeRule(id: "local:rule:a", title: "Alpha.md")
        let ruleB = makeRule(id: "local:rule:b", title: "Beta.md")
        let ruleC = makeRule(id: "local:rule:c", title: "Gamma.md")
        let rules = [ruleA, ruleB, ruleC]
        #expect(HarnessEntityOrderEngine.orderedEntities(from: rules, ribbonSnapshot: nil)
            .map(\.id) == [ruleA.id, ruleB.id, ruleC.id])

        let pinnedC = HarnessEntityOrderEngine.togglePin(entityID: ruleC.id, in: nil, entities: rules)
        let orderAfterPin = HarnessEntityOrderEngine.orderedEntities(
            from: rules,
            ribbonSnapshot: pinnedC
        )
        #expect(orderAfterPin.map(\.id) == [ruleC.id, ruleA.id, ruleB.id])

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

        let stopHook = makeHook(id: "hook:stop", title: "Stop", event: .stop)
        let startHook = makeHook(id: "hook:start", title: "SessionStart", event: .sessionStart)
        let orderedHooks = HarnessEntityOrderEngine.orderedEntities(
            from: [stopHook, startHook],
            ribbonSnapshot: nil
        )
        #expect(orderedHooks.map(\.id) == [startHook.id, stopHook.id])
    }

    private func makeRule(id: String, title: String) -> HarnessEntityDescriptor {
        HarnessEntityDescriptor(
            id: id,
            kind: .rule,
            scope: .local,
            title: title,
            sourceDisplayPath: title,
            canonicalFilePath: "/tmp/\(title)",
            payload: .rule(sectionCount: 1, estimatedTokens: 100, sectionHeadings: [])
        )
    }

    private func makeHook(id: String, title: String, event: HarnessHookLifecycleEvent) -> HarnessEntityDescriptor {
        HarnessEntityDescriptor(
            id: id,
            kind: .hookEvent,
            scope: .local,
            title: title,
            sourceDisplayPath: "hooks.json",
            canonicalFilePath: "/tmp/hooks.json",
            payload: .hookEvent(event: event, groupName: "", commands: [], matchers: [], timeouts: [])
        )
    }
}
