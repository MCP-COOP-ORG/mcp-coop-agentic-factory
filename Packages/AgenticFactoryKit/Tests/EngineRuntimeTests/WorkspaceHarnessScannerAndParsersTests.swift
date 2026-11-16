// ABOUTME: EngineRuntimeTests/WorkspaceHarnessScannerAndParsersTests.swift
// ROLE: Модульные тесты сканера харнеса, сборщика каталога, парсеров Rules/Skills/Hooks/MCP и атомарного писателя MCP-конфигов.
// BOUNDARIES: Запрещены обращения к боевому профилю ~/.mcp-coop пользователя, запуск реальных процессов и UI-зависимости.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import Testing

@Suite("WorkspaceHarnessScanner, Parsers & MCPConfigWriter Tests")
struct WorkspaceHarnessScannerAndParsersTests {
    private enum Tokens {
        static let tempPrefix = "afkit-harness-scanner-tests-"
        static let globalRuleH1 = "Global Governance Rules"
        static let globalRuleH2 = "Deliberate Execution"
        static let globalSkillName = "global-skill"
        static let globalSkillDescription = "Global skill for testing"
        static let globalHookCommand = "global_post_tool.sh"
        static let globalHookMatcher = "read_file"
        static let globalMCPTitle = "global-mcp"
        static let globalMCPCommand = "global-mcp-bin"
        static let globalMCPArg = "serve"

        static let localRuleH1 = "Local Project Architecture"
        static let localRuleH2 = "Context Graph Maintenance"
        static let localSkillName = "local-skill"
        static let localSkillDescription = "Local skill for testing"
        static let localSkillCompatibility = "macOS 26+"
        static let localSkillAllowedTools = ["read_file", "edit_file"]
        static let localScriptName = "run.sh"
        static let localReferenceName = "guide.md"
        static let localHookCommand = "local_pre_tool.sh"
        static let localHookMatcher = "write_file"
        static let localMCPTitle = "local-mcp"
        static let localMCPURL = "http://127.0.0.1:8080/mcp"

        static let activePluginName = "active-plugin"
        static let activePluginRuleH1 = "Active Plugin Rule"
        static let disabledPluginName = "disabled-plugin"
        static let disabledPluginRuleH1 = "Disabled Plugin Rule"

        static let hookGroupActive = "active-hooks"
        static let hookGroupDisabled = "disabled-hooks"
        static let hookPreCommand = "verify_write.sh"
        static let hookPostCommand1 = "lint.sh"
        static let hookPostCommand2 = "format.sh"
        static let hookTimeoutSeconds: Int = 15

        static let stdioServerKey = "filesystem"
        static let stdioCommand = "npx"
        static let stdioArgs = ["-y", "@modelcontextprotocol/server-filesystem"]
        static let envSecretKey = "GITHUB_TOKEN"
        static let expectedPlaceholder = "${GITHUB_TOKEN}"
        static let httpServerKey = "remote-docs"
        static let httpServerURL = "https://mcp.example.com/sse"
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Tokens.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Dual-scope discovery, Scratch isolation, canonical symlink deduplication, and plugin disabled filtering")
    func dualScopeScratchIsolationAndDeduplication() throws {
        let fm = FileManager.default
        let homeURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: homeURL) }
        let projectURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: projectURL) }

        try SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: homeURL)
        let globalRootURL = SandboxTokens.userProfileRootURL(homeDirectoryURL: homeURL)

        try Data("# \(Tokens.globalRuleH1)\n## \(Tokens.globalRuleH2)\nStrict Swift 6.".utf8)
            .write(to: globalRootURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName))

        let globalSkillDir = SandboxTokens.skillsConfigRootURL(homeDirectoryURL: homeURL)
            .appendingPathComponent(Tokens.globalSkillName, isDirectory: true)
        try fm.createDirectory(at: globalSkillDir, withIntermediateDirectories: true)
        let globalSkillMD = """
        ---
        name: \(Tokens.globalSkillName)
        description: \(Tokens.globalSkillDescription)
        ---
        # Body
        """
        try Data(globalSkillMD.utf8).write(to: globalSkillDir.appendingPathComponent(SandboxTokens.skillMarkdownFileName))

        let globalHooksJSON = """
        {"hooks":{"PostToolUse":[{"command":"\(Tokens.globalHookCommand)","matcher":"\(Tokens.globalHookMatcher)"}]}}
        """
        try Data(globalHooksJSON.utf8).write(to: SandboxTokens.hooksConfigFileURL(homeDirectoryURL: homeURL))

        let globalMCPJSON = """
        {"mcpServers":{"\(Tokens.globalMCPTitle)":{"command":"\(Tokens.globalMCPCommand)","args":["\(Tokens.globalMCPArg)"]}}}
        """
        try Data(globalMCPJSON.utf8).write(to: SandboxTokens.mcpConfigFileURL(homeDirectoryURL: homeURL))

        // Local project files + CLAUDE.md symlink to AGENTS.md
        let localAgentsURL = projectURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        try Data("# \(Tokens.localRuleH1)\n## \(Tokens.localRuleH2)\nLocal rule.".utf8).write(to: localAgentsURL)
        try fm.createSymbolicLink(
            at: projectURL.appendingPathComponent(SandboxTokens.claudeMarkdownFileName),
            withDestinationURL: localAgentsURL
        )

        let localSkillDir = projectURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
            .appendingPathComponent(Tokens.localSkillName, isDirectory: true)
        let scriptsDir = localSkillDir.appendingPathComponent(SandboxTokens.scriptsFolderName, isDirectory: true)
        let refsDir = localSkillDir.appendingPathComponent(SandboxTokens.referencesFolderName, isDirectory: true)
        try fm.createDirectory(at: scriptsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: refsDir, withIntermediateDirectories: true)
        let localSkillMD = """
        ---
        name: \(Tokens.localSkillName)
        description: >-
          \(Tokens.localSkillDescription)
        compatibility: \(Tokens.localSkillCompatibility)
        allowed-tools: [read_file, edit_file]
        ---
        # Skill
        """
        try Data(localSkillMD.utf8).write(to: localSkillDir.appendingPathComponent(SandboxTokens.skillMarkdownFileName))
        try Data("echo ok".utf8).write(to: scriptsDir.appendingPathComponent(Tokens.localScriptName))
        try Data("# Ref".utf8).write(to: refsDir.appendingPathComponent(Tokens.localReferenceName))

        let activePluginDir = projectURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.pluginsFolderName, isDirectory: true)
            .appendingPathComponent(Tokens.activePluginName, isDirectory: true)
        try fm.createDirectory(at: activePluginDir, withIntermediateDirectories: true)
        try Data("{\"name\":\"\(Tokens.activePluginName)\",\"disabled\":false}".utf8)
            .write(to: activePluginDir.appendingPathComponent(SandboxTokens.pluginManifestFileName))
        try Data("# \(Tokens.activePluginRuleH1)\nBody".utf8)
            .write(to: activePluginDir.appendingPathComponent(SandboxTokens.agentsMarkdownFileName))

        let disabledPluginDir = projectURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.pluginsFolderName, isDirectory: true)
            .appendingPathComponent(Tokens.disabledPluginName, isDirectory: true)
        try fm.createDirectory(at: disabledPluginDir, withIntermediateDirectories: true)
        try Data("{\"name\":\"\(Tokens.disabledPluginName)\",\"disabled\":true}".utf8)
            .write(to: disabledPluginDir.appendingPathComponent(SandboxTokens.pluginManifestFileName))
        try Data("# \(Tokens.disabledPluginRuleH1)\nBody".utf8)
            .write(to: disabledPluginDir.appendingPathComponent(SandboxTokens.agentsMarkdownFileName))

        let scanner = WorkspaceHarnessScanner()

        // 1. Scratch session sees ONLY global profile items
        let scratchAuth = WorkspaceAuthority(
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: projectURL
        )
        let scratchSnap = scanner.scanHarness(workspaceAuthority: scratchAuth, homeDirectoryURL: homeURL)
        #expect(!scratchSnap.items.isEmpty)
        #expect(scratchSnap.items.allSatisfy { $0.scope == .global })

        // 2. Trusted project session sees Local before Global, deduplicates symlink, skips disabled plugin
        let projectAuth = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectURL.path),
            rootDirectoryURL: projectURL
        )
        let projectSnap = scanner.scanHarness(workspaceAuthority: projectAuth, homeDirectoryURL: homeURL)
        let firstGlobalIndex = try #require(projectSnap.items.firstIndex { $0.scope == .global })
        #expect(projectSnap.items[..<firstGlobalIndex].allSatisfy { $0.scope == .local })
        #expect(projectSnap.items[firstGlobalIndex...].allSatisfy { $0.scope == .global })

        let canonicalLocalAgents = localAgentsURL.resolvingSymlinksInPath().standardizedFileURL.path
        #expect(projectSnap.rules.filter { $0.canonicalFilePath == canonicalLocalAgents }.count == 1)
        #expect(projectSnap.items.contains { $0.pluginName == Tokens.activePluginName })
        #expect(!projectSnap.items.contains { $0.pluginName == Tokens.disabledPluginName })

        let parsedLocalSkill = try #require(projectSnap.skills.first { $0.title == Tokens.localSkillName })
        if case let .skill(desc, scripts, refs, compat, tools) = parsedLocalSkill.payload {
            #expect(desc == Tokens.localSkillDescription)
            #expect(scripts == [Tokens.localScriptName])
            #expect(refs == [Tokens.localReferenceName])
            #expect(compat == Tokens.localSkillCompatibility)
            #expect(tools == Tokens.localSkillAllowedTools)
        } else {
            Issue.record("Expected skill payload")
        }
    }

    @Test("Workspace Trust Gate blocks untrusted local harness until explicitly trusted")
    func workspaceTrustGateBlocksUntrustedProject() throws {
        let fm = FileManager.default
        let homeURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: homeURL) }
        let projectURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: projectURL) }

        try SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: homeURL)
        try Data("# \(Tokens.globalRuleH1)\nGlobal".utf8).write(
            to: SandboxTokens.userProfileRootURL(homeDirectoryURL: homeURL)
                .appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        )
        try Data("# \(Tokens.localRuleH1)\nUntrusted local".utf8).write(
            to: projectURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        )
        try Data("{\"mcpServers\":{\"\(Tokens.localMCPTitle)\":{\"url\":\"\(Tokens.localMCPURL)\"}}}".utf8).write(
            to: projectURL.appendingPathComponent(SandboxTokens.dotMCPConfigFileName)
        )

        let scanner = WorkspaceHarnessScanner()
        let untrusted = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectURL.path),
            rootDirectoryURL: projectURL,
            isWorkspaceTrusted: false
        )
        let restricted = scanner.scanHarness(workspaceAuthority: untrusted, homeDirectoryURL: homeURL)
        #expect(restricted.items.allSatisfy { $0.scope == .global })
        #expect(!restricted.rules.contains { $0.title == Tokens.localRuleH1 })
        #expect(restricted.mcpServers.isEmpty)

        let trusted = untrusted.updatingWorkspaceTrust(true)
        let unlocked = scanner.scanHarness(workspaceAuthority: trusted, homeDirectoryURL: homeURL)
        #expect(unlocked.rules.contains { $0.title == Tokens.localRuleH1 })
        #expect(unlocked.mcpServers.contains { $0.title == Tokens.localMCPTitle })
    }

    @Test("Rule fenced-code heading skip, AAIF skill policy parsing, and multi-format hooks filtering")
    func ruleCodeFencesSkillPolicyAndHooksGranularity() throws {
        let fm = FileManager.default
        let rootURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: rootURL) }

        let markdown = """
        # Main Title
        ```swift
        # Ignored H1 Inside Fence
        ## Ignored H2 Inside Fence
        ```
        ## Real Section
        """
        let extracted = HarnessRuleParser.extractMarkdownHeadings(from: markdown)
        #expect(extracted.firstH1 == "Main Title")
        #expect(extracted.headings == ["Main Title", "Real Section"])
        #expect(HarnessRuleParser.estimateTokens(forByteCount: 0) == 0)
        #expect(HarnessRuleParser.estimateTokens(for: markdown) > 0)

        let frontmatter = """
        ---
        name: "audit-skill"
        description: |
          Line one
          Line two
        user_invocable: no
        disable_model_invocation: yes
        argument_hint: "[module]"
        ---
        # Heading
        Fallback paragraph.
        """
        let skillParsed = HarnessSkillParser.parseSkillFrontmatterAndBody(from: frontmatter)
        #expect(skillParsed.name == "audit-skill")
        #expect(skillParsed.description == "Line one Line two")
        #expect(skillParsed.isUserInvocable == false)
        #expect(skillParsed.isModelInvocationDisabled == true)
        #expect(skillParsed.argumentHint == "[module]")
        #expect(skillParsed.firstBodyParagraph == "Fallback paragraph.")

        let hooksURL = rootURL.appendingPathComponent(SandboxTokens.hooksConfigFileName)
        let hooksJSON = """
        {
          "hooks": [
            {
              "id": "\(Tokens.hookGroupActive)",
              "enabled": true,
              "hooks": {
                "PreToolUse": [{"command": "\(Tokens.hookPreCommand)", "matcher": "\(Tokens.localHookMatcher)", "timeout": \(Tokens.hookTimeoutSeconds)}],
                "PostToolUse": [{"command": "\(Tokens.hookPostCommand1)"}, {"command": "\(Tokens.hookPostCommand2)"}],
                "Stop": []
              }
            },
            {
              "id": "\(Tokens.hookGroupDisabled)",
              "enabled": false,
              "hooks": {
                "SessionStart": [{"command": "should_not_appear.sh"}]
              }
            }
          ]
        }
        """
        try Data(hooksJSON.utf8).write(to: hooksURL)
        var assembler = WorkspaceHarnessCatalogAssembler()
        let hooks = HarnessHooksParser.parseHooksFileIfValid(
            at: hooksURL,
            scope: .local,
            pluginName: nil,
            displayBaseURL: rootURL,
            displayPrefix: "",
            assembler: &assembler
        )
        #expect(hooks.map(\.title) == [
            HarnessHookLifecycleEvent.preToolUse.rawValue,
            HarnessHookLifecycleEvent.postToolUse.rawValue
        ])
    }

    @Test("HarnessMCPConfigWriter upserts secret placeholders, parses round-trip via HarnessMCPConfigParser, and removes servers")
    func mcpConfigWriterPlaceholderSafetyAndRoundTrip() throws {
        let fm = FileManager.default
        let tempURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: tempURL) }
        let workspaceURL = tempURL.appendingPathComponent("workspace", isDirectory: true)
        let homeURL = tempURL.appendingPathComponent("home", isDirectory: true)
        try fm.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: homeURL, withIntermediateDirectories: true)

        let writer = HarnessMCPConfigWriter()
        let stdioDraft = MCPServerConfigurationDraft(
            serverKey: Tokens.stdioServerKey,
            scope: .local,
            transport: .stdio(command: Tokens.stdioCommand, args: Tokens.stdioArgs),
            envKeyNames: [Tokens.envSecretKey]
        )

        #expect(throws: HarnessMCPConfigWriterError.missingWorkspaceRoot) {
            _ = try writer.upsertServer(stdioDraft, workspaceRootURL: nil, homeDirectoryURL: homeURL)
        }

        let writtenLocalURL = try writer.upsertServer(
            stdioDraft,
            workspaceRootURL: workspaceURL,
            homeDirectoryURL: homeURL
        )
        let rawJSON = try String(contentsOf: writtenLocalURL, encoding: .utf8)
        #expect(rawJSON.contains(Tokens.expectedPlaceholder))

        let httpDraft = MCPServerConfigurationDraft(
            serverKey: Tokens.httpServerKey,
            scope: .local,
            transport: .streamableHTTP(url: Tokens.httpServerURL)
        )
        _ = try writer.upsertServer(httpDraft, workspaceRootURL: workspaceURL, homeDirectoryURL: homeURL)

        let parsed = HarnessMCPConfigParser.parseConfigFile(at: writtenLocalURL, scope: .local)
        #expect(parsed.count == 2)
        let stdioEntity = try #require(parsed.first { $0.title == Tokens.stdioServerKey })
        if case let .mcpServer(transport, envKeys) = stdioEntity.payload {
            #expect(transport == .stdio(command: Tokens.stdioCommand, args: Tokens.stdioArgs))
            #expect(envKeys == [Tokens.envSecretKey])
        } else {
            Issue.record("Expected stdio MCP server payload")
        }

        try writer.removeServer(
            serverKey: Tokens.stdioServerKey,
            scope: .local,
            workspaceRootURL: workspaceURL,
            homeDirectoryURL: homeURL
        )
        let remaining = HarnessMCPConfigParser.parseConfigFile(at: writtenLocalURL, scope: .local)
        #expect(remaining.map(\.title) == [Tokens.httpServerKey])
    }
}
