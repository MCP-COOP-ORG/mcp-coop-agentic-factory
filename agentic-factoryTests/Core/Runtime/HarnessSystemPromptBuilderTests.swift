//
//  HarnessSystemPromptBuilderTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты компоновщика системного промпта HarnessSystemPromptBuilder: инъекция активных Rules, XML-каталог <available_skills> для Progressive Disclosure, фильтрация disabledHarnessIDs и разрешение read-only папок навыков (AC-2)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("HarnessSystemPromptBuilder SDD Tests (AC-2)", .serialized)
struct HarnessSystemPromptBuilderTests {
    private static let tempDirPrefix = "mcpcoop-prompt-builder-"
    private static let ruleFileName = "AGENTS.md"
    private static let ruleTitle = "AGENTS.md"
    private static let ruleContent = "# Clean Code Rule\nZero magic numbers and zero God files."
    private static let skillFolderName = "swift-concurrency"
    private static let skillFileName = "SKILL.md"
    private static let skillTitle = "swift-concurrency"
    private static let skillDescription = "Swift 6 strict concurrency and actor isolation guidelines."

    @Test("AC-2: Injects active Rules and <available_skills> XML catalog, and excludes disabled harness IDs")
    func buildsPromptWithActiveRulesAndSkillsAndExcludesDisabled() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let ruleFileURL = tempRoot.appendingPathComponent(Self.ruleFileName)
        try Data(Self.ruleContent.utf8).write(to: ruleFileURL)

        let skillDirURL = tempRoot.appendingPathComponent(Self.skillFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: skillDirURL, withIntermediateDirectories: true)
        let skillFileURL = skillDirURL.appendingPathComponent(Self.skillFileName)
        try Data("# Skill body".utf8).write(to: skillFileURL)

        let ruleEntity = HarnessEntityDescriptor(
            id: "local:rule:agents",
            kind: .rule,
            scope: .local,
            title: Self.ruleTitle,
            sourceDisplayPath: Self.ruleFileName,
            canonicalFilePath: ruleFileURL.resolvingSymlinksInPath().path,
            payload: .rule(sectionCount: 1, estimatedTokens: 12, sectionHeadings: ["Clean Code Rule"])
        )

        let skillEntity = HarnessEntityDescriptor(
            id: "global:skill:swift-concurrency",
            kind: .skill,
            scope: .global,
            title: Self.skillTitle,
            sourceDisplayPath: "~/.mcp-coop/config/skills/swift-concurrency/SKILL.md",
            canonicalFilePath: skillFileURL.resolvingSymlinksInPath().path,
            payload: .skill(
                description: Self.skillDescription,
                scriptNames: [],
                referenceNames: ["actors.md"],
                compatibility: nil,
                allowedTools: []
            )
        )

        let catalog = HarnessCatalogSnapshot(items: [ruleEntity, skillEntity])
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let builder = HarnessSystemPromptBuilder()

        // 1. Все сущности включены по умолчанию (disabledHarnessIDs = [])
        let activeOutput = builder.build(
            manifest: manifest,
            harnessCatalog: catalog,
            disabledHarnessIDs: []
        )

        #expect(activeOutput.systemPrompt.contains(manifest.systemPrompt))
        #expect(activeOutput.systemPrompt.contains(AgentToolTokens.rulesSectionOpenTag))
        #expect(activeOutput.systemPrompt.contains(Self.ruleContent))
        #expect(activeOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(activeOutput.systemPrompt.contains("<name>\(Self.skillTitle)</name>"))
        #expect(activeOutput.systemPrompt.contains("<description>\(Self.skillDescription)</description>"))
        #expect(activeOutput.systemPrompt.contains("<location>\(skillEntity.canonicalFilePath)</location>"))
        #expect(activeOutput.allowedReadOnlySkillDirectoryPaths == [skillDirURL.resolvingSymlinksInPath().path])

        // 2. Отключаем правило и скилл через disabledHarnessIDs -> секции исчезают
        let disabledOutput = builder.build(
            manifest: manifest,
            harnessCatalog: catalog,
            disabledHarnessIDs: [ruleEntity.id, skillEntity.id]
        )

        #expect(disabledOutput.systemPrompt == manifest.systemPrompt)
        #expect(!disabledOutput.systemPrompt.contains(AgentToolTokens.rulesSectionOpenTag))
        #expect(!disabledOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(disabledOutput.allowedReadOnlySkillDirectoryPaths.isEmpty)
    }
}
