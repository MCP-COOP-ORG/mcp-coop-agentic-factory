//
//  HarnessLearningWriterAndAAIFSkillTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты парсера AAIF SKILL.md, компилятора промпта и сервиса безопасной записи HarnessLearningWriter (AC-2, AC-9 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("HarnessLearningWriterAndAAIFSkillTests (AC-2, AC-9)")
struct HarnessLearningWriterAndAAIFSkillTests {
    private enum Tokens {
        static let tempDirPrefix = "mcpcoop-learn-tests-"
        static let skillName = "swift-glass-audit"
        static let skillTitle = "SwiftUI Glass Audit"
        static let skillSummary = "Learned checklist for liquid glass UI."
        static let ruleName = "swift-concurrency"
        static let ruleTitle = "Swift Concurrency Invariants"
        static let ruleSummary = "Always use Sendable and Mutex."

        static let evilSlug = "../../evil/../../hack"
        static let sanitizedEvilSlug = "evil-hack"

        static let skillFrontmatter = """
        ---
        name: swift-glass-audit
        description: Learned checklist for liquid glass UI.
        user-invocable: false
        disable-model-invocation: true
        argument-hint: "<view-name>"
        ---

        # Instructions
        Inspect all glass materials.
        """

        static let standardSkillFrontmatter = """
        ---
        name: standard-skill
        description: Standard AAIF skill without explicit policy.
        ---

        # Standard Instructions
        Do work.
        """

        static let snakeCaseSkillFrontmatter = """
        ---
        name: snake-skill
        description: Snake case frontmatter test.
        user_invocable: no
        disable_model_invocation: yes
        argument_hint: "[target]"
        ---

        # Body
        """

        static let ruleContent = """
        # Concurrency Invariants
        Never use mutable shared state without Synchronization.Mutex.
        """
    }

    // MARK: - Тест 1: Парсер AAIF SKILL.md извлекает политику вызова (AC-2)

    @Test("AC-2: HarnessSkillParser парсит user-invocable, disable-model-invocation, argument-hint и выставляет дефолты")
    func skillParserExtractsInvocationPolicyAndDefaults() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let scanner = WorkspaceHarnessScanner()

        // 1. Скилл с явными значениями (user-invocable: false, disable-model-invocation: true, argument-hint)
        let customSkillFolder = tempRoot.appendingPathComponent(Tokens.skillName, isDirectory: true)
        try FileManager.default.createDirectory(at: customSkillFolder, withIntermediateDirectories: true)
        let customSkillFile = customSkillFolder.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        try Data(Tokens.skillFrontmatter.utf8).write(to: customSkillFile)

        var seenPaths = Set<String>()
        let customDescriptor = try #require(
            scanner.parseSkillFolderIfValid(
                at: customSkillFolder,
                scope: .local,
                pluginName: nil,
                displayBaseURL: tempRoot,
                displayPrefix: "",
                fileManager: FileManager.default,
                seenCanonicalPaths: &seenPaths
            )
        )

        let customPolicy = customDescriptor.resolvedSkillInvocationPolicy
        #expect(customPolicy.isUserInvocable == false)
        #expect(customPolicy.isModelInvocationDisabled == true)
        #expect(customPolicy.argumentHint == "<view-name>")

        // 2. Стандартный скилл без явной политики -> применяются дефолты
        let standardSkillFolder = tempRoot.appendingPathComponent("standard-skill", isDirectory: true)
        try FileManager.default.createDirectory(at: standardSkillFolder, withIntermediateDirectories: true)
        let standardSkillFile = standardSkillFolder.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        try Data(Tokens.standardSkillFrontmatter.utf8).write(to: standardSkillFile)

        let standardDescriptor = try #require(
            scanner.parseSkillFolderIfValid(
                at: standardSkillFolder,
                scope: .local,
                pluginName: nil,
                displayBaseURL: tempRoot,
                displayPrefix: "",
                fileManager: FileManager.default,
                seenCanonicalPaths: &seenPaths
            )
        )

        let standardPolicy = standardDescriptor.resolvedSkillInvocationPolicy
        #expect(standardPolicy.isUserInvocable == true)
        #expect(standardPolicy.isModelInvocationDisabled == false)
        #expect(standardPolicy.argumentHint == nil)

        // 3. Snake_case и литералы yes/no
        let parsedSnake = scanner.parseSkillFrontmatterAndBody(from: Tokens.snakeCaseSkillFrontmatter)
        #expect(parsedSnake.isUserInvocable == false)
        #expect(parsedSnake.isModelInvocationDisabled == true)
        #expect(parsedSnake.argumentHint == "[target]")
    }

    // MARK: - Тест 2: SystemHarnessPromptCompiler исключает disable-model-invocation скиллы из XML (AC-2)

    @Test("AC-2: Навык с disable-model-invocation исключается из <available_skills>, но его папка сохраняется в allowedReadOnlySkillDirectoryPaths")
    func promptCompilerExcludesHiddenSkillFromXMLButPreservesAllowedDirectory() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let skillDir = tempRoot.appendingPathComponent("manual-only-skill", isDirectory: true)
        try FileManager.default.createDirectory(at: skillDir, withIntermediateDirectories: true)
        let skillFile = skillDir.appendingPathComponent(SandboxTokens.skillMarkdownFileName)
        try Data("# Manual Skill Body".utf8).write(to: skillFile)

        let manualSkill = HarnessEntityDescriptor(
            id: "local:skill:manual-only-skill",
            kind: .skill,
            scope: .local,
            title: "manual-only-skill",
            sourceDisplayPath: skillFile.path,
            canonicalFilePath: skillFile.resolvingSymlinksInPath().path,
            payload: .skill(
                description: "Skill for manual slash command only.",
                scriptNames: [],
                referenceNames: [],
                compatibility: nil,
                allowedTools: []
            ),
            skillInvocationPolicy: AAIFSkillInvocationPolicy(
                isUserInvocable: true,
                isModelInvocationDisabled: true
            )
        )

        let catalog = HarnessCatalogSnapshot(items: [manualSkill])
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let builder = HarnessSystemPromptBuilder()

        let output = builder.build(
            manifest: manifest,
            harnessCatalog: catalog,
            disabledHarnessIDs: []
        )

        // XML-каталог <available_skills> не должен содержать этот навык
        #expect(!output.systemPrompt.contains(AgentToolTokens.availableSkillsOpenTag))
        #expect(!output.systemPrompt.contains("manual-only-skill"))

        // При этом директория навыка доступна в песочнице для чтения ресурсов по /manual-only-skill
        #expect(output.allowedReadOnlySkillDirectoryPaths.contains(skillDir.resolvingSymlinksInPath().path))
    }

    // MARK: - Тест 3: HarnessLearningWriter сохраняет Local и Global артефакты (AC-9)

    @Test("AC-9: HarnessLearningWriter атомарно сохраняет .skill и .rule в .local и .global директории")
    func learningWriterPersistsSkillAndRuleToLocalAndGlobalScopes() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let projectRoot = tempRoot.appendingPathComponent("project", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)

        let homeDir = tempRoot.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: homeDir, withIntermediateDirectories: true)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRoot.path),
            rootDirectoryURL: projectRoot
        )

        let writer = HarnessLearningWriter()

        // 1. Запись навыка в Local (.agents/skills/<slug>/SKILL.md)
        let skillProposal = HarnessLearnProposal(
            kind: .skill,
            suggestedSlug: Tokens.skillName,
            title: Tokens.skillTitle,
            summary: Tokens.skillSummary,
            recommendedScope: .local,
            markdownContent: Tokens.skillFrontmatter
        )

        let localSkillResult = try writer.persistProposal(
            skillProposal,
            targetScope: .local,
            workspaceAuthority: authority,
            homeDirectoryURL: homeDir
        )

        #expect(FileManager.default.fileExists(atPath: localSkillResult.writtenFileURL.path))
        #expect(localSkillResult.writtenFileURL.lastPathComponent == SandboxTokens.skillMarkdownFileName)
        #expect(localSkillResult.writtenFileURL.path.contains("/.agents/skills/\(Tokens.skillName)/SKILL.md"))
        let readLocalSkillContent = try String(contentsOf: localSkillResult.writtenFileURL, encoding: .utf8)
        #expect(readLocalSkillContent == Tokens.skillFrontmatter)

        // 2. Запись правила в Local (.agents/rules/<slug>.md)
        let ruleProposal = HarnessLearnProposal(
            kind: .rule,
            suggestedSlug: Tokens.ruleName,
            title: Tokens.ruleTitle,
            summary: Tokens.ruleSummary,
            recommendedScope: .local,
            markdownContent: Tokens.ruleContent
        )

        let localRuleResult = try writer.persistProposal(
            ruleProposal,
            targetScope: .local,
            workspaceAuthority: authority,
            homeDirectoryURL: homeDir
        )

        #expect(FileManager.default.fileExists(atPath: localRuleResult.writtenFileURL.path))
        #expect(localRuleResult.writtenFileURL.path.contains("/.agents/rules/\(Tokens.ruleName).md"))

        // 3. Запись правила в Global (~/.mcp-coop/config/rules/<slug>.md)
        let globalRuleResult = try writer.persistProposal(
            ruleProposal,
            targetScope: .global,
            workspaceAuthority: authority,
            homeDirectoryURL: homeDir
        )

        #expect(FileManager.default.fileExists(atPath: globalRuleResult.writtenFileURL.path))
        #expect(globalRuleResult.writtenFileURL.path.contains("/.mcp-coop/config/rules/\(Tokens.ruleName).md"))

        // 4. Запись навыка в Global (~/.mcp-coop/config/skills/<slug>/SKILL.md)
        let globalSkillResult = try writer.persistProposal(
            skillProposal,
            targetScope: .global,
            workspaceAuthority: authority,
            homeDirectoryURL: homeDir
        )

        #expect(FileManager.default.fileExists(atPath: globalSkillResult.writtenFileURL.path))
        #expect(globalSkillResult.writtenFileURL.path.contains("/.mcp-coop/config/skills/\(Tokens.skillName)/SKILL.md"))
    }

    // MARK: - Тест 4: Запись в Worktree изолированном режиме идёт в projectRootDirectoryURL (AC-9)

    @Test("AC-9: Запись в режиме Worktree (.isolatedSnapshot) направляется в projectRootDirectoryURL")
    func learningWriterWritesToProjectRootInWorktreeMode() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let projectRoot = tempRoot.appendingPathComponent("main-project", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)

        let worktreeDir = tempRoot.appendingPathComponent("isolated-worktree", isDirectory: true)
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let checkoutContext = WorkspaceCheckoutContext(
            projectRootDirectoryPath: projectRoot.path,
            isGitRepository: true,
            isolationMode: .isolatedSnapshot,
            isolatedDirectoryPath: worktreeDir.path
        )

        let worktreeAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRoot.path),
            rootDirectoryURL: worktreeDir,
            checkoutContext: checkoutContext
        )

        let writer = HarnessLearningWriter()
        let proposal = HarnessLearnProposal(
            kind: .rule,
            suggestedSlug: "worktree-rule",
            title: "Worktree Rule",
            summary: "Rule captured in worktree.",
            recommendedScope: .local,
            markdownContent: Tokens.ruleContent
        )

        let result = try writer.persistProposal(
            proposal,
            targetScope: .local,
            workspaceAuthority: worktreeAuthority,
            homeDirectoryURL: tempRoot
        )

        // Запись должна быть в корне проекта (projectRoot), а не во временном worktree
        #expect(result.writtenFileURL.path.hasPrefix(projectRoot.resolvingSymlinksInPath().path))
        #expect(!result.writtenFileURL.path.hasPrefix(worktreeDir.resolvingSymlinksInPath().path))
    }

    // MARK: - Тест 5: Защита от Path Traversal и обработка Scratch-сессий (AC-9)

    @Test("AC-9: Санитизация slug защищает от Path Traversal, а Scratch-сессия блокирует local-запись")
    func learningWriterPathTraversalSanitizationAndScratchIsolation() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let projectRoot = tempRoot.appendingPathComponent("project", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRoot.path),
            rootDirectoryURL: projectRoot
        )

        let writer = HarnessLearningWriter()

        // 1. Попытка Path Traversal: "../../evil/../../hack"
        let maliciousProposal = HarnessLearnProposal(
            kind: .skill,
            suggestedSlug: Tokens.evilSlug,
            title: "Evil Hack",
            summary: "Traversal attack.",
            recommendedScope: .local,
            markdownContent: Tokens.skillFrontmatter
        )

        let sanitizedResult = try writer.persistProposal(
            maliciousProposal,
            targetScope: .local,
            workspaceAuthority: authority,
            homeDirectoryURL: tempRoot
        )

        #expect(sanitizedResult.slug == Tokens.sanitizedEvilSlug)
        #expect(sanitizedResult.writtenFileURL.path.contains("/.agents/skills/\(Tokens.sanitizedEvilSlug)/SKILL.md"))
        #expect(!sanitizedResult.writtenFileURL.path.contains(".."))

        // 2. workspaceAuthority == nil при targetScope == .local выбрасывает missingLocalWorkspace
        #expect(throws: HarnessLearningWriteError.missingLocalWorkspace) {
            try writer.persistProposal(
                maliciousProposal,
                targetScope: .local,
                workspaceAuthority: nil,
                homeDirectoryURL: tempRoot
            )
        }

        // 3. Scratch-сессия при targetScope == .local выбрасывает missingLocalWorkspace
        let scratchAuthority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .scratch(sessionID: UUID()),
            rootDirectoryURL: tempRoot.appendingPathComponent("scratch", isDirectory: true)
        )

        #expect(throws: HarnessLearningWriteError.missingLocalWorkspace) {
            try writer.persistProposal(
                maliciousProposal,
                targetScope: .local,
                workspaceAuthority: scratchAuthority,
                homeDirectoryURL: tempRoot
            )
        }

        // 4. Scratch-сессия при targetScope == .global успешно сохраняет артефакт в глобальный профиль
        let globalScratchResult = try writer.persistProposal(
            maliciousProposal,
            targetScope: .global,
            workspaceAuthority: scratchAuthority,
            homeDirectoryURL: tempRoot
        )
        #expect(FileManager.default.fileExists(atPath: globalScratchResult.writtenFileURL.path))
    }

    // MARK: - Тест 6: Круговой цикл Round-Trip (AC-2, AC-9)

    @Test("AC-2, AC-9: Round-Trip: записанный через HarnessLearningWriter навык обнаруживается сканером и палитрой /")
    func learningWriterRoundTripDiscoveryAndCatalogIntegration() throws {
        let tempRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let projectRoot = tempRoot.appendingPathComponent("project", isDirectory: true)
        try FileManager.default.createDirectory(at: projectRoot, withIntermediateDirectories: true)

        let homeDir = tempRoot.appendingPathComponent("home", isDirectory: true)
        try FileManager.default.createDirectory(at: homeDir, withIntermediateDirectories: true)
        try SandboxTokens.bootstrapUserProfileHierarchy(homeDirectoryURL: homeDir)

        let authority = WorkspaceAuthority(
            sessionID: UUID(),
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRoot.path),
            rootDirectoryURL: projectRoot
        )

        // 1. Пишем скилл через HarnessLearningWriter
        let writer = HarnessLearningWriter()
        let proposal = HarnessLearnProposal(
            kind: .skill,
            suggestedSlug: "roundtrip-skill",
            title: "Roundtrip Skill",
            summary: "Roundtrip test skill.",
            recommendedScope: .local,
            markdownContent: """
            ---
            name: roundtrip-skill
            description: Roundtrip test skill.
            user-invocable: true
            argument-hint: "[target]"
            ---

            # Instructions
            Verified roundtrip.
            """
        )

        let writeResult = try writer.persistProposal(
            proposal,
            targetScope: .local,
            workspaceAuthority: authority,
            homeDirectoryURL: homeDir
        )
        #expect(FileManager.default.fileExists(atPath: writeResult.writtenFileURL.path))

        // 2. Сканируем харнес рабочей области
        let scanner = WorkspaceHarnessScanner()
        let catalog = scanner.scanHarness(
            workspaceAuthority: authority,
            homeDirectoryURL: homeDir
        )

        let discoveredSkill = try #require(catalog.skills.first { $0.title == "roundtrip-skill" })
        #expect(discoveredSkill.scope == .local)
        #expect(discoveredSkill.resolvedSkillInvocationPolicy.isUserInvocable == true)
        #expect(discoveredSkill.resolvedSkillInvocationPolicy.argumentHint == "[target]")

        // 3. Формируем каталог команд для палитры /
        let catalogService = SlashCommandCatalogService()
        let availableCommands = catalogService.availableCommands(
            harnessCatalog: catalog,
            disabledHarnessIDs: []
        )

        let skillCommand = try #require(availableCommands.first { $0.slug == "roundtrip-skill" })
        #expect(skillCommand.source.badgeCode == SlashCommandTokens.skillBadgeCode)
        #expect(skillCommand.symbolName == AppSymbols.slashCommandSkill)
        #expect(skillCommand.argumentHint == "[target]")
    }
}
