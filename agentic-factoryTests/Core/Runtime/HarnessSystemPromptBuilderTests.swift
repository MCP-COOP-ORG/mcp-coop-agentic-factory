//
//  HarnessSystemPromptBuilderTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты компоновщика системного промпта HarnessSystemPromptBuilder: инъекция активных Rules, XML-каталог <available_skills> для Progressive Disclosure, фильтрация disabledHarnessIDs и разрешение read-only папок навыков (AC-2 / Zero Magic Tokens)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("HarnessSystemPromptBuilder SDD Tests (AC-2)", .serialized)
struct HarnessSystemPromptBuilderTests {
    private static let tempDirPrefix = "mcpcoop-prompt-builder-"
    private static let ruleID = "local:rule:agents"
    private static let ruleFileName = "AGENTS.md"
    private static let ruleTitle = "AGENTS.md"
    private static let ruleSectionHeading = "Clean Code Rule"
    private static let ruleSectionCount = 1
    private static let ruleEstimatedTokens = 12
    private static let ruleContent = "# Clean Code Rule\nZero magic numbers and zero God files."

    private static let skillID = "global:skill:swift-concurrency"
    private static let skillFolderName = "swift-concurrency"
    private static let skillFileName = "SKILL.md"
    private static let skillTitle = "swift-concurrency"
    private static let skillDisplayPath = "~/.mcp-coop/config/skills/swift-concurrency/SKILL.md"
    private static let skillBodyContent = "# Skill body"
    private static let skillReferenceFileName = "actors.md"
    private static let skillDescription = "Swift 6 strict concurrency and actor isolation guidelines."
    private static let loopWorkflowMarker = "Loop Engineering Protocol"
    private static let graphWorkflowMarker = "Cognitive Graph Routing Protocol"

    @Test("AC-2: Injects active Rules and <available_skills> XML catalog, and excludes disabled harness IDs")
    func buildsPromptWithActiveRulesAndSkillsAndExcludesDisabled() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let ruleFileURL = tempRoot.appendingPathComponent(Self.ruleFileName)
        try Data(Self.ruleContent.utf8).write(to: ruleFileURL)

        let skillDirURL = tempRoot.appendingPathComponent(Self.skillFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: skillDirURL, withIntermediateDirectories: true)
        let skillFileURL = skillDirURL.appendingPathComponent(Self.skillFileName)
        try Data(Self.skillBodyContent.utf8).write(to: skillFileURL)

        let ruleEntity = HarnessEntityDescriptor(
            id: Self.ruleID,
            kind: .rule,
            scope: .local,
            title: Self.ruleTitle,
            sourceDisplayPath: Self.ruleFileName,
            canonicalFilePath: ruleFileURL.resolvingSymlinksInPath().path,
            payload: .rule(
                sectionCount: Self.ruleSectionCount,
                estimatedTokens: Self.ruleEstimatedTokens,
                sectionHeadings: [Self.ruleSectionHeading]
            )
        )

        let skillEntity = HarnessEntityDescriptor(
            id: Self.skillID,
            kind: .skill,
            scope: .global,
            title: Self.skillTitle,
            sourceDisplayPath: Self.skillDisplayPath,
            canonicalFilePath: skillFileURL.resolvingSymlinksInPath().path,
            payload: .skill(
                description: Self.skillDescription,
                scriptNames: [],
                referenceNames: [Self.skillReferenceFileName],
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

        let expectedNameLine = "\(AgentToolTokens.skillNameOpenTag)\(Self.skillTitle)\(AgentToolTokens.skillNameCloseTag)"
        let expectedDescriptionLine = "\(AgentToolTokens.skillDescriptionOpenTag)\(Self.skillDescription)\(AgentToolTokens.skillDescriptionCloseTag)"
        let expectedLocationLine = "\(AgentToolTokens.skillLocationOpenTag)\(skillEntity.canonicalFilePath)\(AgentToolTokens.skillLocationCloseTag)"

        #expect(activeOutput.systemPrompt.contains(manifest.systemPrompt))
        #expect(activeOutput.systemPrompt.contains(AgentToolTokens.rulesSectionOpenTag))
        #expect(activeOutput.systemPrompt.contains(Self.ruleContent))
        #expect(activeOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(activeOutput.systemPrompt.contains(expectedNameLine))
        #expect(activeOutput.systemPrompt.contains(expectedDescriptionLine))
        #expect(activeOutput.systemPrompt.contains(expectedLocationLine))
        #expect(activeOutput.allowedReadOnlySkillDirectoryPaths == [skillDirURL.resolvingSymlinksInPath().path])

        // 2. Отключаем правило и скилл через disabledHarnessIDs -> секции исчезают
        let disabledOutput = builder.build(
            manifest: manifest,
            harnessCatalog: catalog,
            disabledHarnessIDs: [ruleEntity.id, skillEntity.id]
        )

        #expect(disabledOutput.systemPrompt.contains(manifest.systemPrompt))
        #expect(!disabledOutput.systemPrompt.contains(AgentToolTokens.rulesSectionOpenTag))
        #expect(!disabledOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(disabledOutput.allowedReadOnlySkillDirectoryPaths.isEmpty)
    }

    @Test("AC-1 & AC-2: Separates Loop Engineering vs Graph Engineering workflows and <tool_use_guidelines> across [THK], [DEC], [EXC]")
    func separatesLoopAndGraphWorkflowsAndToolGuidelines() {
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let builder = HarnessSystemPromptBuilder()

        // 1. Loop Engineering (.loop): содержит Loop Workflow и только 6 базовых инструментов без consult_decision / delegate_execution
        let loopOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .thinking,
            engineeringMode: .loop
        )
        #expect(loopOutput.systemPrompt.contains(Self.loopWorkflowMarker))
        #expect(!loopOutput.systemPrompt.contains(Self.graphWorkflowMarker))
        #expect(loopOutput.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))
        #expect(!loopOutput.systemPrompt.contains(AgentToolTokens.optionsParam))
        #expect(!loopOutput.systemPrompt.contains(AgentToolTokens.taskSpecificationParam))

        // 2. Graph Engineering [THK] (.graph, .thinking): содержит Graph Workflow + consult_decision и delegate_execution
        let graphThinkingOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .thinking,
            engineeringMode: .graph
        )
        #expect(graphThinkingOutput.systemPrompt.contains(Self.graphWorkflowMarker))
        #expect(graphThinkingOutput.systemPrompt.contains(AgentToolTokens.consultDecisionToolName))
        #expect(graphThinkingOutput.systemPrompt.contains(AgentToolTokens.delegateExecutionToolName))

        // 3. Graph Engineering [EXC] (.graph, .execution): содержит только 6 базовых инструментов без consult_decision / delegate_execution
        let graphExecutionOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .execution,
            engineeringMode: .graph
        )
        #expect(graphExecutionOutput.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))
        #expect(!graphExecutionOutput.systemPrompt.contains(AgentToolTokens.consultDecisionToolName))
        #expect(!graphExecutionOutput.systemPrompt.contains(AgentToolTokens.delegateExecutionToolName))
    }
}
