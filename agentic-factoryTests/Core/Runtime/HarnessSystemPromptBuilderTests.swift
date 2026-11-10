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

    // MARK: - SDD AC-11: A/B изоляция системного промпта и инструментов при отключении Context Graph

    private static let testCallID = "call-ac11-query-context"
    private static let sampleNodeSummary = "Sample root index description"
    private static let sampleNodeMarkdown = "# Index\nOntology root map."
    private static let sampleNodeDate = "2026-11-10"
    private static let sampleNodeCanonicalPath = "/tmp/.context/index.md"
    private static let sampleNodeDisplayPath = ".context/index.md"
    private static let sampleQueryContextArgs = "{\"node_id\":\"\(ContextGraphTokens.indexNodeDefaultID)\"}"
    private static let expectedEnabledWorkspaceToolCount = 6
    private static let expectedDisabledWorkspaceToolCount = 5

    private static func makeSampleContextGraphSnapshot() -> ContextGraphSnapshot {
        let rootNode = ContextGraphNodeDescriptor(
            id: ContextGraphTokens.indexNodeDefaultID,
            fileStem: ContextGraphTokens.indexFileStem,
            kind: .index,
            layer: .crossCutting,
            title: ContextGraphTokens.indexFileName,
            summaryText: Self.sampleNodeSummary,
            markdownBody: Self.sampleNodeMarkdown,
            updatedAt: Self.sampleNodeDate,
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: Self.sampleNodeCanonicalPath,
            relativeDisplayPath: Self.sampleNodeDisplayPath
        )
        return ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [rootNode.id: rootNode],
            orderedNodes: [rootNode]
        )
    }

    @Test("AC-11: Isolates prompt and workspace tools when Context Graph mode is disabled")
    func isolatesPromptAndToolsWhenContextGraphModeIsDisabled() async throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempRoot)
        let sampleSnapshot = Self.makeSampleContextGraphSnapshot()
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let blueprint = DefaultSystemHarnessProvider.shared.blueprint(for: .mainAgent)
        let builder = HarnessSystemPromptBuilder()
        let dispatcher = AgentToolDispatcher()

        let enabledContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority,
            contextGraphSnapshot: sampleSnapshot,
            contextGraphMode: .enabled
        )

        let disabledContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: authority,
            contextGraphSnapshot: sampleSnapshot,
            contextGraphMode: .disabled
        )

        // 1. При contextGraphMode: .enabled и непустом snapshot скомпилированный промпт содержит <context_graph_index> и query_context
        let enabledOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: sampleSnapshot,
            contextGraphMode: .enabled,
            moduleKind: .thinking,
            engineeringMode: .graph
        )
        #expect(enabledOutput.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(enabledOutput.systemPrompt.contains(AgentToolTokens.queryContextToolName))

        let enabledTools = enabledContext.activeWorkspaceTools(
            from: dispatcher.registeredDefinitions,
            blueprint: blueprint
        )
        #expect(enabledTools.count == Self.expectedEnabledWorkspaceToolCount)
        #expect(enabledTools.contains(where: { $0.name == AgentToolTokens.queryContextToolName }))

        // 2. При contextGraphMode: .disabled скомпилированный промпт в .loop и .graph НЕ содержит тегов и инструкций query_context
        let disabledLoopOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: sampleSnapshot,
            contextGraphMode: .disabled,
            moduleKind: .thinking,
            engineeringMode: .loop
        )
        #expect(!disabledLoopOutput.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(!disabledLoopOutput.systemPrompt.contains(AgentToolTokens.queryContextToolName))

        let disabledGraphOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: sampleSnapshot,
            contextGraphMode: .disabled,
            moduleKind: .thinking,
            engineeringMode: .graph
        )
        #expect(!disabledGraphOutput.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(!disabledGraphOutput.systemPrompt.contains(AgentToolTokens.queryContextToolName))

        // 3. activeWorkspaceTools исключает query_context, оставляя остальные 5 инструментов
        let disabledTools = disabledContext.activeWorkspaceTools(
            from: dispatcher.registeredDefinitions,
            blueprint: blueprint
        )
        #expect(disabledTools.count == Self.expectedDisabledWorkspaceToolCount)
        #expect(!disabledTools.contains(where: { $0.name == AgentToolTokens.queryContextToolName }))

        // 4. Прямой вызов AgentToolDispatcher блокирует query_context при отключённом режиме и возвращает ошибку
        let queryCall = AgentToolCall(
            id: Self.testCallID,
            toolName: AgentToolTokens.queryContextToolName,
            argumentsJSON: Self.sampleQueryContextArgs
        )
        let blockedOutcome = await dispatcher.dispatch(call: queryCall, context: disabledContext)
        #expect(blockedOutcome.result.isError)
        #expect(blockedOutcome.emittedLogs.contains(where: { $0.level == .warning }))

        // 5. Проверка симметрии: в режиме .enabled прямой вызов query_context успешно выполняется
        let allowedOutcome = await dispatcher.dispatch(call: queryCall, context: enabledContext)
        #expect(!allowedOutcome.result.isError)
    }
}
