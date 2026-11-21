// ABOUTME: EngineRuntimeTests/HarnessLearningAndPromptBuilderTests.swift
// ROLE: Модульные тесты атомарной записи /learn (HarnessLearningWriter) и фасада системного промпта (HarnessSystemPromptBuilder).
// BOUNDARIES: Запрещены сетевые вызовы LLM, модификация реального домашнего каталога и UI-зависимости.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("HarnessLearningWriter & HarnessSystemPromptBuilder Tests")
struct HarnessLearningAndPromptBuilderTests {
    private enum Tokens {
        static let tempPrefix = "afkit-learning-prompt-tests-"
        static let skillSlug = "swift-glass-audit"
        static let skillTitle = "Swift Glass Audit"
        static let skillSummary = "Checklist for liquid glass layout."
        static let ruleSlug = "concurrency-guardrails"
        static let ruleTitle = "Concurrency Guardrails"
        static let ruleSummary = "Always isolate mutable state."
        static let maliciousSlug = "../../evil/../../escape"
        static let sanitizedSlug = "evil-escape"
        static let manualOnlySkillID = "local:skill:manual-only"
        static let manualOnlySkillTitle = "manual-only"
        static let loopWorkflowMarker = "Loop Engineering Protocol"
        static let graphWorkflowMarker = "Cognitive Graph Routing Protocol"
        static let lazyMCPTag = "<mcp_lazy_tools><server name=\"docs\"/></mcp_lazy_tools>"
        static let sampleRuleID = "local:rule:agents"
        static let sampleRuleContent = "# Clean Architecture Rule\nZero God files."
        static let sampleSkillID = "global:skill:swift"
        static let sampleSkillTitle = "swift"
        static let sampleSkillDescription = "Modern Swift 6 patterns."
        static let sampleNodeDate = "2026-11-14"
        static let sampleNodeSummary = "Root architecture index"
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Tokens.tempPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test
    func `HarnessLearningWriter persists skills/rules to local and global scopes, routes worktree to project root, and sanitizes traversal`(
    ) throws {
        let fm = FileManager.default
        let tempURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: tempURL) }

        let projectRoot = tempURL.appendingPathComponent("project", isDirectory: true)
        let worktreeRoot = tempURL.appendingPathComponent("worktree", isDirectory: true)
        let homeRoot = tempURL.appendingPathComponent("home", isDirectory: true)
        try fm.createDirectory(at: projectRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: worktreeRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: homeRoot, withIntermediateDirectories: true)

        let worktreeAuthority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRoot.path),
            rootDirectoryURL: worktreeRoot,
            checkoutContext: WorkspaceCheckoutContext(
                projectRootDirectoryPath: projectRoot.path,
                isGitRepository: true,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: worktreeRoot.path
            )
        )

        let writer = HarnessLearningWriter()
        let (skillProposal, ruleProposal) = makeLearningProposals()

        let localSkillRes = try writer.persistProposal(
            skillProposal,
            targetScope: .local,
            workspaceAuthority: worktreeAuthority,
            homeDirectoryURL: homeRoot
        )
        #expect(localSkillRes.writtenFileURL.path.hasPrefix(projectRoot.resolvingSymlinksInPath().path))
        #expect(!localSkillRes.writtenFileURL.path.hasPrefix(worktreeRoot.resolvingSymlinksInPath().path))
        #expect(localSkillRes.writtenFileURL.path.contains("/.agents/skills/\(Tokens.skillSlug)/SKILL.md"))

        let globalRuleRes = try writer.persistProposal(
            ruleProposal,
            targetScope: .global,
            workspaceAuthority: nil,
            homeDirectoryURL: homeRoot
        )
        #expect(globalRuleRes.slug == Tokens.sanitizedSlug)
        #expect(!globalRuleRes.writtenFileURL.path.contains(".."))
        #expect(globalRuleRes.writtenFileURL.path.contains("/.mcp-coop/config/rules/\(Tokens.sanitizedSlug).md"))

        assertLocalPersistenceRejected(writer: writer, proposal: skillProposal, tempURL: tempURL, homeRoot: homeRoot)

        let catalog = WorkspaceHarnessScanner().scanHarness(
            workspaceAuthority: worktreeAuthority,
            homeDirectoryURL: homeRoot
        )
        let discoveredSkill = try #require(catalog.skills.first { $0.title == Tokens.skillSlug })
        #expect(discoveredSkill.scope == .local)
        #expect(discoveredSkill.resolvedSkillInvocationPolicy.argumentHint == "[target]")
        #expect(catalog.rules.contains { $0.scope == .global })
    }

    private func makeLearningProposals() -> (HarnessLearnProposal, HarnessLearnProposal) {
        let skillMD = """
        ---
        name: \(Tokens.skillSlug)
        description: \(Tokens.skillSummary)
        argument-hint: "[target]"
        ---
        # Body
        """
        let skillProposal = HarnessLearnProposal(
            kind: .skill,
            suggestedSlug: Tokens.skillSlug,
            title: Tokens.skillTitle,
            summary: Tokens.skillSummary,
            recommendedScope: .local,
            markdownContent: skillMD
        )
        let ruleProposal = HarnessLearnProposal(
            kind: .rule,
            suggestedSlug: Tokens.maliciousSlug,
            title: Tokens.ruleTitle,
            summary: Tokens.ruleSummary,
            recommendedScope: .global,
            markdownContent: Tokens.sampleRuleContent
        )
        return (skillProposal, ruleProposal)
    }

    private func assertLocalPersistenceRejected(
        writer: HarnessLearningWriter,
        proposal: HarnessLearnProposal,
        tempURL: URL,
        homeRoot: URL
    ) {
        let scratchAuthority = WorkspaceAuthority(
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: tempURL.appendingPathComponent("scratch", isDirectory: true)
        )
        #expect(throws: HarnessLearningWriteError.missingLocalWorkspace) {
            _ = try writer.persistProposal(
                proposal,
                targetScope: .local,
                workspaceAuthority: scratchAuthority,
                homeDirectoryURL: homeRoot
            )
        }
        #expect(throws: HarnessLearningWriteError.missingLocalWorkspace) {
            _ = try writer.persistProposal(
                proposal,
                targetScope: .local,
                workspaceAuthority: nil,
                homeDirectoryURL: homeRoot
            )
        }
    }

    @Test
    func `HarnessSystemPromptBuilder injects active rules/skills, respects disabled IDs and AAIF hidden skills, and isolates Context Graph mode`(
    ) throws {
        let fm = FileManager.default
        let tempURL = try Self.makeTempDir()
        defer { try? fm.removeItem(at: tempURL) }

        let fixture = try makePromptBuilderCatalog(fm: fm, tempURL: tempURL)
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let builder = HarnessSystemPromptBuilder()

        let activeOutput = builder.build(
            manifest: manifest,
            harnessCatalog: fixture.catalog,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            engineeringMode: .graph,
            mcpLazyToolsXMLSection: Tokens.lazyMCPTag
        )
        #expect(activeOutput.systemPrompt.contains(AgentToolTokens.rulesSectionOpenTag))
        #expect(activeOutput.systemPrompt.contains(Tokens.sampleRuleContent))
        #expect(activeOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(activeOutput.systemPrompt.contains(Tokens.sampleSkillTitle))
        #expect(!activeOutput.systemPrompt.contains(Tokens.manualOnlySkillTitle))
        #expect(activeOutput.systemPrompt.contains(Tokens.lazyMCPTag))
        #expect(activeOutput.systemPrompt.contains(Tokens.graphWorkflowMarker))
        #expect(activeOutput.allowedReadOnlySkillDirectoryPaths.count == 2)
        #expect(activeOutput.allowedReadOnlySkillDirectoryPaths
            .contains(fixture.hiddenSkillDir.resolvingSymlinksInPath().path))

        let disabledOutput = builder.build(
            manifest: manifest,
            harnessCatalog: fixture.catalog,
            disabledHarnessIDs: fixture.allIDs,
            engineeringMode: .loop
        )
        #expect(!disabledOutput.systemPrompt.contains(AgentToolTokens.rulesSectionOpenTag))
        #expect(!disabledOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(disabledOutput.systemPrompt.contains(Tokens.loopWorkflowMarker))
        #expect(disabledOutput.allowedReadOnlySkillDirectoryPaths.isEmpty)

        let decisionOutput = builder.build(
            manifest: manifest,
            harnessCatalog: fixture.catalog,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .decision,
            engineeringMode: .graph
        )
        #expect(!decisionOutput.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(!decisionOutput.systemPrompt.contains(AgentToolTokens.toolGuidelinesOpenTag))

        assertContextGraphPromptIsolation(builder: builder, manifest: manifest)
    }

    private func makePromptBuilderCatalog(
        fm: FileManager,
        tempURL: URL
    ) throws -> (catalog: HarnessCatalogSnapshot, allIDs: Set<String>, hiddenSkillDir: URL) {
        let ruleFileURL = tempURL.appendingPathComponent(SandboxTokens.agentsMarkdownFileName)
        try Data(Tokens.sampleRuleContent.utf8).write(to: ruleFileURL)

        let visibleSkillDir = tempURL.appendingPathComponent("visible-skill", isDirectory: true)
        let hiddenSkillDir = tempURL.appendingPathComponent("hidden-skill", isDirectory: true)
        try fm.createDirectory(at: visibleSkillDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: hiddenSkillDir, withIntermediateDirectories: true)
        let visibleSkillFile = visibleSkillDir.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        let hiddenSkillFile = hiddenSkillDir.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        try Data("# Visible".utf8).write(to: visibleSkillFile)
        try Data("# Hidden".utf8).write(to: hiddenSkillFile)

        let ruleEntity = HarnessEntityDescriptor(
            id: Tokens.sampleRuleID,
            kind: .rule,
            scope: .local,
            title: SandboxTokens.agentsMarkdownFileName,
            sourceDisplayPath: SandboxTokens.agentsMarkdownFileName,
            canonicalFilePath: ruleFileURL.resolvingSymlinksInPath().path,
            payload: .rule(sectionCount: 1, estimatedTokens: 10, sectionHeadings: ["Clean Architecture Rule"])
        )
        let visibleSkill = HarnessEntityDescriptor(
            id: Tokens.sampleSkillID, kind: .skill, scope: .global, title: Tokens.sampleSkillTitle,
            sourceDisplayPath: visibleSkillFile.path,
            canonicalFilePath: visibleSkillFile.resolvingSymlinksInPath().path,
            payload: .skill(
                description: Tokens.sampleSkillDescription,
                scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []
            )
        )
        let hiddenSkill = HarnessEntityDescriptor(
            id: Tokens.manualOnlySkillID, kind: .skill, scope: .local, title: Tokens.manualOnlySkillTitle,
            sourceDisplayPath: hiddenSkillFile.path,
            canonicalFilePath: hiddenSkillFile.resolvingSymlinksInPath().path,
            payload: .skill(
                description: "Manual slash only",
                scriptNames: [], referenceNames: [], compatibility: nil, allowedTools: []
            ),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(
                isUserInvocable: true, isModelInvocationDisabled: true
            )
        )
        return (
            HarnessCatalogSnapshot(items: [ruleEntity, visibleSkill, hiddenSkill]),
            [ruleEntity.id, visibleSkill.id, hiddenSkill.id],
            hiddenSkillDir
        )
    }

    private func assertContextGraphPromptIsolation(
        builder: HarnessSystemPromptBuilder,
        manifest: AgentManifestDescriptor
    ) {
        let rootNode = ContextGraphNodeDescriptor(
            id: ContextGraphTokens.indexNodeDefaultID,
            fileStem: ContextGraphTokens.indexFileStem,
            kind: .index,
            layer: .crossCutting,
            title: ContextGraphTokens.indexFileName,
            summaryText: Tokens.sampleNodeSummary,
            markdownBody: "# Ontology",
            updatedAt: Tokens.sampleNodeDate,
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/.context/index.md",
            relativeDisplayPath: ".context/index.md"
        )
        let graphSnapshot = ContextGraphSnapshot(
            rootIndexNode: rootNode,
            nodesByID: [rootNode.id: rootNode],
            orderedNodes: [rootNode]
        )

        let enabledGraphPrompt = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: graphSnapshot,
            contextGraphMode: .enabled
        )
        #expect(enabledGraphPrompt.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(enabledGraphPrompt.systemPrompt.contains(AgentToolTokens.queryContextToolName))

        let disabledGraphPrompt = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraph: graphSnapshot,
            contextGraphMode: .disabled
        )
        #expect(!disabledGraphPrompt.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
        #expect(!disabledGraphPrompt.systemPrompt.contains(AgentToolTokens.queryContextToolName))
    }
}
