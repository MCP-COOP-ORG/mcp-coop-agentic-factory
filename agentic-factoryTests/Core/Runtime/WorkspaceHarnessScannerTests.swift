//
//  WorkspaceHarnessScannerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Боевые модульные SDD-тесты мульти-форматного сканера харнеса WorkspaceHarnessScanner:
//  двойной контур (Global ~/.mcp-coop/ + Local папка проекта) и изоляция Scratch (AC-1, AC-5),
//  гранулярность активных хуков hooks.json (AC-2), парсинг Rules ([RULE]), Skills ([SKILL]),
//  MCP (Stdio & HTTP) (AC-3, AC-4) и дедупликация канонических путей (Clean Architecture / SOLID / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("WorkspaceHarnessScanner Multi-Format Discovery & Parsing SDD Tests (AC-1..AC-8)", .serialized)
struct WorkspaceHarnessScannerTests {
    // MARK: - Централизованные тестовые константы (Zero Magic Numbers & Strings)

    private enum TestTokens {
        static let tempDirectoryPrefix = "mcpcoop-harness-tests-"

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
        static let localSkillCompatibility = "macOS 15+"
        static let localSkillAllowedTools = ["read_file", "edit_file"]
        static let localScriptName = "run.sh"
        static let localReferenceName = "guide.md"
        static let localHookCommand = "local_pre_tool.sh"
        static let localHookMatcher = "write_file"
        static let localMCPTitle = "local-mcp"
        static let localMCPURL = "http://127.0.0.1:8080/sse"

        static let activePluginName = "active-plugin"
        static let activePluginRuleH1 = "Active Plugin Rule"
        static let activePluginRuleH2 = "Plugin Policy"
        static let disabledPluginName = "disabled-plugin"
        static let disabledPluginRuleH1 = "Disabled Plugin Rule"

        static let hookGroupIDActive = "active-hooks"
        static let hookGroupIDDisabled = "disabled-hooks"
        static let hookPreToolCommand = "verify_write.sh"
        static let hookPostToolCommand1 = "lint.sh"
        static let hookPostToolCommand2 = "format.sh"
        static let hookDisabledCommand = "init.sh"
        static let hookTimeoutSeconds: Int = 15

        static let complexRuleH1 = "Complex Architecture Standards"
        static let complexRuleH2First = "Section 1: Memory Safety"
        static let complexRuleH2Second = "Section 2: Sendable Contracts"
        static let complexSkillName = "complex-skill"
        static let complexSkillDescription = "Multi-line description of the complex skill for thorough testing."
        static let complexSkillCompatibility = "macOS 15+"
        static let complexScript1 = "build.sh"
        static let complexScript2 = "audit.py"
        static let complexRef1 = "guide.md"
        static let complexRef2 = "spec.json"

        static let stdioMCPTitle = "local-stdio-server"
        static let stdioMCPCommand = "python3"
        static let stdioMCPArgs = ["-m", "mcp_server", "--port", "3000"]
        static let stdioMCPEnvKey1 = "API_KEY"
        static let stdioMCPEnvKey2 = "DEBUG"
        static let stdioMCPEnvValue1 = "secret"
        static let stdioMCPEnvValue2 = "true"
        static let stdioExpectedEndpoint = "python3 -m mcp_server --port 3000"

        static let httpMCPTitle = "local-http-server"
        static let httpMCPURL = "https://mcp.local:8443/events"

        static let expectedTwoItems: Int = 2
        static let expectedThreeItems: Int = 3
        static let expectedZeroTokens: Int = 0
    }

    // MARK: - Test 1: Dual-Scope & Scratch Isolation & Deduplication (AC-1, AC-5)

    @Test("AC-1, AC-5: Dual-Scope discovery (Global ~/.mcp-coop + Local Project Root), Scratch isolation, canonical deduplication (CLAUDE.md symlink), disabled-plugin skip, and leading scope tags")
    func dualScopeDiscoveryScratchIsolationAndDeduplication() throws {
        let fileManager = FileManager.default
        let homeDirectoryURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: homeDirectoryURL) }

        let projectRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: projectRootURL) }

        // 1. Инициализируем глобальный контур ~/.mcp-coop/
        try SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: homeDirectoryURL)
        let globalRootURL = SandboxTokens.userProfileRootURL(homeDirectoryURL: homeDirectoryURL)

        // ~/.mcp-coop/AGENTS.md
        let globalAgentsURL = globalRootURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        let globalAgentsContent = """
        # \(TestTokens.globalRuleH1)
        ## \(TestTokens.globalRuleH2)
        Always maintain strict concurrency.
        """
        try Data(globalAgentsContent.utf8).write(to: globalAgentsURL)

        // ~/.mcp-coop/config/skills/global-skill/SKILL.md
        let globalSkillDirURL = SandboxTokens.skillsConfigRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(TestTokens.globalSkillName, isDirectory: true)
        try fileManager.createDirectory(at: globalSkillDirURL, withIntermediateDirectories: true)
        let globalSkillFileURL = globalSkillDirURL.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        let globalSkillContent = """
        ---
        name: \(TestTokens.globalSkillName)
        description: \(TestTokens.globalSkillDescription)
        ---
        # \(TestTokens.globalSkillName)
        Global skill documentation.
        """
        try Data(globalSkillContent.utf8).write(to: globalSkillFileURL)

        // ~/.mcp-coop/config/hooks.json
        let globalHooksFileURL = SandboxTokens.hooksConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        let globalHooksContent = """
        {
          "hooks": {
            "PostToolUse": [
              {
                "command": "\(TestTokens.globalHookCommand)",
                "matcher": "\(TestTokens.globalHookMatcher)"
              }
            ]
          }
        }
        """
        try Data(globalHooksContent.utf8).write(to: globalHooksFileURL)

        // ~/.mcp-coop/config/mcp_config.json
        let globalMCPFileURL = SandboxTokens.mcpConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        let globalMCPContent = """
        {
          "mcpServers": {
            "\(TestTokens.globalMCPTitle)": {
              "command": "\(TestTokens.globalMCPCommand)",
              "args": ["\(TestTokens.globalMCPArg)"]
            }
          }
        }
        """
        try Data(globalMCPContent.utf8).write(to: globalMCPFileURL)

        // 2. Инициализируем локальный контур projectRootURL
        // projectRootURL/AGENTS.md
        let localAgentsURL = projectRootURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        let localAgentsContent = """
        # \(TestTokens.localRuleH1)
        ## \(TestTokens.localRuleH2)
        Keep .context graph synchronized.
        """
        try Data(localAgentsContent.utf8).write(to: localAgentsURL)

        // projectRootURL/CLAUDE.md -> симлинк на AGENTS.md (проверка дедупликации канонических путей!)
        let localClaudeSymlinkURL = projectRootURL.appendingPathComponent(SandboxTokens.claudeMarkdownFileName)
        try fileManager.createSymbolicLink(at: localClaudeSymlinkURL, withDestinationURL: localAgentsURL)

        // projectRootURL/.agents/skills/local-skill/SKILL.md (с scripts/run.sh и references/guide.md)
        let localSkillDirURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
            .appendingPathComponent(TestTokens.localSkillName, isDirectory: true)
        let localScriptsDirURL = localSkillDirURL.appendingPathComponent(SandboxTokens.scriptsFolderName, isDirectory: true)
        let localRefsDirURL = localSkillDirURL.appendingPathComponent(SandboxTokens.referencesFolderName, isDirectory: true)
        try fileManager.createDirectory(at: localScriptsDirURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: localRefsDirURL, withIntermediateDirectories: true)

        let localSkillFileURL = localSkillDirURL.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        let localSkillContent = """
        ---
        name: \(TestTokens.localSkillName)
        description: \(TestTokens.localSkillDescription)
        compatibility: \(TestTokens.localSkillCompatibility)
        allowed-tools:
          - \(TestTokens.localSkillAllowedTools[0])
          - \(TestTokens.localSkillAllowedTools[1])
        ---
        # \(TestTokens.localSkillName)
        Local skill documentation.
        """
        try Data(localSkillContent.utf8).write(to: localSkillFileURL)
        try Data("echo run".utf8).write(to: localScriptsDirURL.appendingPathComponent(TestTokens.localScriptName))
        try Data("# Guide".utf8).write(to: localRefsDirURL.appendingPathComponent(TestTokens.localReferenceName))

        // projectRootURL/.agents/hooks.json
        let localHooksFileURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.hooksConfigFileName)
        let localHooksContent = """
        {
          "hooks": {
            "PreToolUse": [
              {
                "command": "\(TestTokens.localHookCommand)",
                "matcher": "\(TestTokens.localHookMatcher)"
              }
            ]
          }
        }
        """
        try Data(localHooksContent.utf8).write(to: localHooksFileURL)

        // projectRootURL/.mcp.json
        let localMCPFileURL = projectRootURL.appendingPathComponent(SandboxTokens.dotMCPConfigFileName)
        let localMCPContent = """
        {
          "mcpServers": {
            "\(TestTokens.localMCPTitle)": {
              "url": "\(TestTokens.localMCPURL)"
            }
          }
        }
        """
        try Data(localMCPContent.utf8).write(to: localMCPFileURL)

        // projectRootURL/.agents/plugins/active-plugin (disabled == false)
        let activePluginDirURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.pluginsFolderName, isDirectory: true)
            .appendingPathComponent(TestTokens.activePluginName, isDirectory: true)
        try fileManager.createDirectory(at: activePluginDirURL, withIntermediateDirectories: true)
        let activePluginManifestURL = activePluginDirURL.appendingPathComponent(SandboxTokens.pluginManifestFileName)
        let activePluginManifestContent = """
        {
          "name": "\(TestTokens.activePluginName)",
          "disabled": false
        }
        """
        try Data(activePluginManifestContent.utf8).write(to: activePluginManifestURL)
        let activePluginRuleURL = activePluginDirURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        let activePluginRuleContent = """
        # \(TestTokens.activePluginRuleH1)
        ## \(TestTokens.activePluginRuleH2)
        Plugin policy content.
        """
        try Data(activePluginRuleContent.utf8).write(to: activePluginRuleURL)

        // projectRootURL/.agents/plugins/disabled-plugin (disabled == true)
        let disabledPluginDirURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.pluginsFolderName, isDirectory: true)
            .appendingPathComponent(TestTokens.disabledPluginName, isDirectory: true)
        try fileManager.createDirectory(at: disabledPluginDirURL, withIntermediateDirectories: true)
        let disabledPluginManifestURL = disabledPluginDirURL.appendingPathComponent(SandboxTokens.pluginManifestFileName)
        let disabledPluginManifestContent = """
        {
          "name": "\(TestTokens.disabledPluginName)",
          "disabled": true
        }
        """
        try Data(disabledPluginManifestContent.utf8).write(to: disabledPluginManifestURL)
        let disabledPluginRuleURL = disabledPluginDirURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        let disabledPluginRuleContent = """
        # \(TestTokens.disabledPluginRuleH1)
        Disabled plugin policy.
        """
        try Data(disabledPluginRuleContent.utf8).write(to: disabledPluginRuleURL)

        let scanner = WorkspaceHarnessScanner()

        // 3. Проверка режима .scratch (возвращает ТОЛЬКО глобальные элементы профиля ~/.mcp-coop/)
        let scratchAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: projectRootURL
        )
        let scratchSnapshot = scanner.scanHarness(
            workspaceAuthority: scratchAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        #expect(!scratchSnapshot.items.isEmpty)
        #expect(scratchSnapshot.items.allSatisfy { $0.scope == .global })
        #expect(scratchSnapshot.rules.contains { $0.title == TestTokens.globalRuleH1 })
        #expect(scratchSnapshot.skills.contains { $0.title == TestTokens.globalSkillName })
        #expect(scratchSnapshot.mcpServers.contains { $0.title == TestTokens.globalMCPTitle })

        // 4. Проверка режима .projectFolder (возвращает Local + Global, Local перед Global, дедупликация CLAUDE.md, пропуск disabled-plugin)
        let projectAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            capabilities: .defaultProjectCapabilities
        )
        let projectSnapshot = scanner.scanHarness(
            workspaceAuthority: projectAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        let allItems = projectSnapshot.items

        #expect(allItems.contains { $0.scope == .local })
        #expect(allItems.contains { $0.scope == .global })

        // Проверяем детерминированный порядок сортировки: все .local сущности предшествуют .global сущностям
        if let firstGlobalIndex = allItems.firstIndex(where: { $0.scope == .global }) {
            #expect(allItems[..<firstGlobalIndex].allSatisfy { $0.scope == .local })
            #expect(allItems[firstGlobalIndex...].allSatisfy { $0.scope == .global })
        } else {
            Issue.record("Expected both Local and Global items in project mode")
        }

        // Проверяем дедупликацию симлинка CLAUDE.md: правило AGENTS.md добавлено ровно 1 раз
        let canonicalLocalAgentsPath = localAgentsURL.resolvingSymlinksInPath().standardizedFileURL.path
        let localAgentsMatches = projectSnapshot.rules.filter { $0.canonicalFilePath == canonicalLocalAgentsPath }
        #expect(localAgentsMatches.count == 1)
        #expect(!projectSnapshot.rules.contains { $0.title == SandboxTokens.claudeMarkdownFileName })
        #expect(!projectSnapshot.rules.contains { $0.sourceDisplayPath.contains(SandboxTokens.claudeMarkdownFileName) })

        // Проверяем активный и отключённый плагины
        #expect(allItems.contains { $0.pluginName == TestTokens.activePluginName })
        #expect(allItems.contains { $0.title == TestTokens.activePluginRuleH1 })
        #expect(!allItems.contains { $0.pluginName == TestTokens.disabledPluginName })
        #expect(!allItems.contains { $0.title == TestTokens.disabledPluginRuleH1 })
        #expect(!allItems.contains { $0.sourceDisplayPath.contains(TestTokens.disabledPluginName) })

        // Проверяем чипы-теги makeTileTags(): tags[0] всегда .scopeLocal ("Local") или .scopeGlobal ("Global")
        for item in allItems {
            let tags = item.makeTileTags()
            #expect(!tags.isEmpty)
            let leadingTag = tags[0]
            if item.scope == .local {
                #expect(leadingTag.category == .scopeLocal)
                #expect(leadingTag.valueText == HarnessTokens.localScopeBadgeText)
            } else {
                #expect(leadingTag.category == .scopeGlobal)
                #expect(leadingTag.valueText == HarnessTokens.globalScopeBadgeText)
            }
        }
    }

    // MARK: - Test 2: Active-Only Hooks Granularity (AC-2)

    @Test("AC-2: Active-only hooks granularity: parses PreToolUse and PostToolUse, filters out empty Stop and disabled SessionStart")
    func activeOnlyHooksGranularityAndFiltering() throws {
        let fileManager = FileManager.default
        let emptyHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: emptyHomeURL) }

        let projectRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: projectRootURL) }

        let hooksFileURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.hooksConfigFileName)
        try fileManager.createDirectory(
            at: hooksFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let hooksJSONContent = """
        {
          "hooks": [
            {
              "id": "\(TestTokens.hookGroupIDActive)",
              "title": "\(TestTokens.hookGroupIDActive)",
              "enabled": true,
              "hooks": {
                "PreToolUse": [
                  {
                    "command": "\(TestTokens.hookPreToolCommand)",
                    "matcher": "\(TestTokens.localHookMatcher)",
                    "timeout": \(TestTokens.hookTimeoutSeconds)
                  }
                ],
                "PostToolUse": [
                  {
                    "command": "\(TestTokens.hookPostToolCommand1)"
                  },
                  {
                    "command": "\(TestTokens.hookPostToolCommand2)"
                  }
                ],
                "Stop": []
              }
            },
            {
              "id": "\(TestTokens.hookGroupIDDisabled)",
              "enabled": false,
              "hooks": {
                "SessionStart": [
                  {
                    "command": "\(TestTokens.hookDisabledCommand)"
                  }
                ]
              }
            }
          ]
        }
        """
        try Data(hooksJSONContent.utf8).write(to: hooksFileURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            capabilities: .defaultProjectCapabilities
        )

        let scanner = WorkspaceHarnessScanner()
        let snapshot = scanner.scanHarness(workspaceAuthority: authority, homeDirectoryURL: emptyHomeURL)
        let hookTiles = snapshot.hooks

        #expect(hookTiles.count == TestTokens.expectedTwoItems)
        #expect(hookTiles.map(\.title) == [
            HarnessHookLifecycleEvent.preToolUse.rawValue,
            HarnessHookLifecycleEvent.postToolUse.rawValue
        ])
        #expect(!hookTiles.contains { $0.title == HarnessHookLifecycleEvent.stop.rawValue })
        #expect(!hookTiles.contains { $0.title == HarnessHookLifecycleEvent.sessionStart.rawValue })

        // Проверяем payload активного PreToolUse
        let preToolDescriptor = try #require(hookTiles.first(where: { $0.title == HarnessHookLifecycleEvent.preToolUse.rawValue }))
        #expect(preToolDescriptor.kind == .hookEvent)
        #expect(preToolDescriptor.kind.codeBadge == nil)
        if case let .hookEvent(event, groupName, commands, matchers, timeouts) = preToolDescriptor.payload {
            #expect(event == .preToolUse)
            #expect(groupName == TestTokens.hookGroupIDActive)
            #expect(commands == [TestTokens.hookPreToolCommand])
            #expect(matchers == [TestTokens.localHookMatcher])
            #expect(timeouts == [TestTokens.hookTimeoutSeconds])
        } else {
            Issue.record("Expected hookEvent payload for PreToolUse")
        }

        // Проверяем payload активного PostToolUse с 2 командами
        let postToolDescriptor = try #require(hookTiles.first(where: { $0.title == HarnessHookLifecycleEvent.postToolUse.rawValue }))
        #expect(postToolDescriptor.kind == .hookEvent)
        #expect(postToolDescriptor.kind.codeBadge == nil)
        if case let .hookEvent(event, groupName, commands, matchers, timeouts) = postToolDescriptor.payload {
            #expect(event == .postToolUse)
            #expect(groupName == TestTokens.hookGroupIDActive)
            #expect(commands == [TestTokens.hookPostToolCommand1, TestTokens.hookPostToolCommand2])
            #expect(matchers.isEmpty)
            #expect(timeouts.isEmpty)
        } else {
            Issue.record("Expected hookEvent payload for PostToolUse")
        }
    }

    // MARK: - Test 3: Rules, Skills & MCP Parsing (AC-3, AC-4)

    @Test("AC-3, AC-4: Parses Markdown Rules ([RULE] badge, headings, token estimate), YAML Skills ([SKILL] badge, multi-line description, tool list, script/reference count), and MCP (Stdio & HTTP transports)")
    func rulesSkillsAndMCPParsing() throws {
        let fileManager = FileManager.default
        let emptyHomeURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: emptyHomeURL) }

        let projectRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: projectRootURL) }

        // 1. Правило в .agents/rules/coding-standards.md
        let rulesDirURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.rulesFolderName, isDirectory: true)
        try fileManager.createDirectory(at: rulesDirURL, withIntermediateDirectories: true)
        let ruleFileURL = rulesDirURL.appendingPathComponent("coding-standards.md")
        let ruleContent = """
        # \(TestTokens.complexRuleH1)
        Introductory text for standards.
        ## \(TestTokens.complexRuleH2First)
        Memory safety details.
        ```swift
        let safeBuffer = [1, 2, 3]
        ## Fake Heading inside code fence should not be extracted
        ```
        ## \(TestTokens.complexRuleH2Second)
        Sendable guarantees.
        """
        try Data(ruleContent.utf8).write(to: ruleFileURL)

        // 2. Скилл в .agents/skills/complex-skill/SKILL.md с многострочным описанием, 2 скриптами и 2 референсами
        let skillFolderURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
            .appendingPathComponent(TestTokens.complexSkillName, isDirectory: true)
        let skillScriptsURL = skillFolderURL.appendingPathComponent(SandboxTokens.scriptsFolderName, isDirectory: true)
        let skillRefsURL = skillFolderURL.appendingPathComponent(SandboxTokens.referencesFolderName, isDirectory: true)
        try fileManager.createDirectory(at: skillScriptsURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: skillRefsURL, withIntermediateDirectories: true)

        let skillFileURL = skillFolderURL.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        let skillContent = """
        ---
        name: \(TestTokens.complexSkillName)
        description: >-
          Multi-line description
          of the complex skill
          for thorough testing.
        compatibility: \(TestTokens.complexSkillCompatibility)
        allowed-tools:
          - read_file
          - edit_file
        ---
        # Skill Body Title
        First body paragraph.
        """
        try Data(skillContent.utf8).write(to: skillFileURL)
        try Data("#!/bin/sh".utf8).write(to: skillScriptsURL.appendingPathComponent(TestTokens.complexScript1))
        try Data("#!/usr/bin/env python3".utf8).write(to: skillScriptsURL.appendingPathComponent(TestTokens.complexScript2))
        try Data("# Guide".utf8).write(to: skillRefsURL.appendingPathComponent(TestTokens.complexRef1))
        try Data("{}".utf8).write(to: skillRefsURL.appendingPathComponent(TestTokens.complexRef2))

        // 3. MCP-конфигурация в .mcp.json (Stdio с аргументами и env-ключами + HTTP с url)
        let mcpFileURL = projectRootURL.appendingPathComponent(SandboxTokens.dotMCPConfigFileName)
        let mcpContent = """
        {
          "mcpServers": {
            "\(TestTokens.stdioMCPTitle)": {
              "command": "\(TestTokens.stdioMCPCommand)",
              "args": ["-m", "mcp_server", "--port", "3000"],
              "env": {
                "\(TestTokens.stdioMCPEnvKey1)": "\(TestTokens.stdioMCPEnvValue1)",
                "\(TestTokens.stdioMCPEnvKey2)": "\(TestTokens.stdioMCPEnvValue2)"
              }
            },
            "\(TestTokens.httpMCPTitle)": {
              "url": "\(TestTokens.httpMCPURL)"
            }
          }
        }
        """
        try Data(mcpContent.utf8).write(to: mcpFileURL)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            capabilities: .defaultProjectCapabilities
        )

        let scanner = WorkspaceHarnessScanner()
        let snapshot = scanner.scanHarness(workspaceAuthority: authority, homeDirectoryURL: emptyHomeURL)

        // Проверяем парсинг Правила ([RULE])
        let ruleDescriptor = try #require(snapshot.rules.first(where: { $0.title == TestTokens.complexRuleH1 }))
        #expect(ruleDescriptor.kind == .rule)
        #expect(ruleDescriptor.kind.codeBadge == HarnessTokens.ruleCodeBadge)
        if case let .rule(sectionCount, estimatedTokens, headings) = ruleDescriptor.payload {
            #expect(sectionCount == TestTokens.expectedThreeItems)
            #expect(headings == [
                TestTokens.complexRuleH1,
                TestTokens.complexRuleH2First,
                TestTokens.complexRuleH2Second
            ])
            #expect(estimatedTokens > TestTokens.expectedZeroTokens)
            #expect(estimatedTokens == ruleContent.utf8.count / HarnessTokens.charsPerTokenEstimate)
        } else {
            Issue.record("Expected rule payload for coding-standards")
        }

        // Проверяем парсинг Скилла ([SKILL])
        let skillDescriptor = try #require(snapshot.skills.first(where: { $0.title == TestTokens.complexSkillName }))
        #expect(skillDescriptor.kind == .skill)
        #expect(skillDescriptor.kind.codeBadge == HarnessTokens.skillCodeBadge)
        if case let .skill(description, scriptNames, referenceNames, compatibility, allowedTools) = skillDescriptor.payload {
            #expect(description == TestTokens.complexSkillDescription)
            #expect(compatibility == TestTokens.complexSkillCompatibility)
            #expect(allowedTools == TestTokens.localSkillAllowedTools)
            #expect(Set(scriptNames) == [TestTokens.complexScript1, TestTokens.complexScript2])
            #expect(Set(referenceNames) == [TestTokens.complexRef1, TestTokens.complexRef2])
        } else {
            Issue.record("Expected skill payload for complex-skill")
        }

        // Проверяем парсинг MCP: Stdio
        let stdioDescriptor = try #require(snapshot.mcpServers.first(where: { $0.title == TestTokens.stdioMCPTitle }))
        #expect(stdioDescriptor.kind == .mcpServer)
        #expect(stdioDescriptor.kind.codeBadge == nil)
        if case let .mcpServer(transport, envKeys) = stdioDescriptor.payload {
            #expect(transport == .stdio(command: TestTokens.stdioMCPCommand, args: TestTokens.stdioMCPArgs))
            #expect(transport.shortLabel == HarnessTokens.stdioTransportLabel)
            #expect(transport.endpointDescription == TestTokens.stdioExpectedEndpoint)
            #expect(envKeys == [TestTokens.stdioMCPEnvKey1, TestTokens.stdioMCPEnvKey2])
        } else {
            Issue.record("Expected Stdio mcpServer payload")
        }

        // Проверяем парсинг MCP: Streamable HTTP
        let httpDescriptor = try #require(snapshot.mcpServers.first(where: { $0.title == TestTokens.httpMCPTitle }))
        #expect(httpDescriptor.kind == .mcpServer)
        #expect(httpDescriptor.kind.codeBadge == nil)
        if case let .mcpServer(transport, envKeys) = httpDescriptor.payload {
            #expect(transport == .streamableHTTP(url: TestTokens.httpMCPURL))
            #expect(transport.shortLabel == HarnessTokens.httpTransportLabel)
            #expect(transport.endpointDescription == TestTokens.httpMCPURL)
            #expect(envKeys.isEmpty)
        } else {
            Issue.record("Expected HTTP mcpServer payload")
        }
    }

    // MARK: - Test 4: Workspace Trust Gate Isolation & Immediate Activation (AC-13)

    @Test("AC-13: Untrusted project folder blocks local .mcp.json, hooks.json, AGENTS.md, and SKILL.md while preserving global ~/.mcp-coop items, then scans them immediately after updatingWorkspaceTrust(true)")
    func workspaceTrustGateBlocksUntrustedLocalHarnessUntilTrusted() throws {
        let fileManager = FileManager.default
        let homeDirectoryURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: homeDirectoryURL) }

        let projectRootURL = try SandboxTestSupport.makeTemporaryDirectory(prefix: TestTokens.tempDirectoryPrefix)
        defer { try? fileManager.removeItem(at: projectRootURL) }

        // 1. Доверенный глобальный контур ~/.mcp-coop/AGENTS.md
        try SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: homeDirectoryURL)
        let globalAgentsURL = SandboxTokens.userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        let globalAgentsContent = """
        # \(TestTokens.globalRuleH1)
        ## \(TestTokens.globalRuleH2)
        Trusted global rule content.
        """
        try Data(globalAgentsContent.utf8).write(to: globalAgentsURL)

        // 2. Локальный репозиторий с AGENTS.md, SKILL.md, hooks.json и .mcp.json
        let localAgentsURL = projectRootURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        let localAgentsContent = """
        # \(TestTokens.localRuleH1)
        ## \(TestTokens.localRuleH2)
        Untrusted repository rule content.
        """
        try Data(localAgentsContent.utf8).write(to: localAgentsURL)

        let localSkillDirURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
            .appendingPathComponent(TestTokens.localSkillName, isDirectory: true)
        try fileManager.createDirectory(at: localSkillDirURL, withIntermediateDirectories: true)
        let localSkillFileURL = localSkillDirURL.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        let localSkillContent = """
        ---
        name: \(TestTokens.localSkillName)
        description: \(TestTokens.localSkillDescription)
        ---
        # \(TestTokens.localSkillName)
        Untrusted skill body.
        """
        try Data(localSkillContent.utf8).write(to: localSkillFileURL)

        let localHooksFileURL = projectRootURL
            .appendingPathComponent(SandboxTokens.agentsHiddenFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.hooksConfigFileName)
        let localHooksContent = """
        {
          "hooks": {
            "PreToolUse": [
              {
                "command": "\(TestTokens.localHookCommand)",
                "matcher": "\(TestTokens.localHookMatcher)"
              }
            ]
          }
        }
        """
        try Data(localHooksContent.utf8).write(to: localHooksFileURL)

        let localMCPFileURL = projectRootURL.appendingPathComponent(SandboxTokens.dotMCPConfigFileName)
        let localMCPContent = """
        {
          "mcpServers": {
            "\(TestTokens.localMCPTitle)": {
              "url": "\(TestTokens.localMCPURL)"
            }
          }
        }
        """
        try Data(localMCPContent.utf8).write(to: localMCPFileURL)

        let scanner = WorkspaceHarnessScanner()

        // 3. Недоверенная проектная сессия (isWorkspaceTrusted == false): все локальные сущности заблокированы, глобальные остаются
        let untrustedAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            capabilities: .defaultProjectCapabilities,
            isWorkspaceTrusted: false
        )
        let restrictedSnapshot = scanner.scanHarness(
            workspaceAuthority: untrustedAuthority,
            homeDirectoryURL: homeDirectoryURL
        )

        #expect(!restrictedSnapshot.items.isEmpty)
        #expect(restrictedSnapshot.items.allSatisfy { $0.scope == .global })
        #expect(restrictedSnapshot.rules.contains { $0.title == TestTokens.globalRuleH1 })
        #expect(!restrictedSnapshot.rules.contains { $0.title == TestTokens.localRuleH1 })
        #expect(!restrictedSnapshot.skills.contains { $0.title == TestTokens.localSkillName })
        #expect(restrictedSnapshot.hooks.isEmpty)
        #expect(!restrictedSnapshot.mcpServers.contains { $0.title == TestTokens.localMCPTitle })

        // 4. После явного апрува updatingWorkspaceTrust(true) локальные .mcp.json, hooks.json, AGENTS.md и SKILL.md сразу обнаруживаются
        let trustedAuthority = untrustedAuthority.updatingWorkspaceTrust(true)
        let trustedSnapshot = scanner.scanHarness(
            workspaceAuthority: trustedAuthority,
            homeDirectoryURL: homeDirectoryURL
        )

        #expect(trustedSnapshot.items.contains { $0.scope == .local })
        #expect(trustedSnapshot.rules.contains { $0.title == TestTokens.globalRuleH1 })
        #expect(trustedSnapshot.rules.contains { $0.title == TestTokens.localRuleH1 })
        #expect(trustedSnapshot.skills.contains { $0.title == TestTokens.localSkillName })
        #expect(!trustedSnapshot.hooks.isEmpty)
        #expect(trustedSnapshot.mcpServers.contains { $0.title == TestTokens.localMCPTitle })
    }
}
