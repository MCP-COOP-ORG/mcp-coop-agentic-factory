//
//  AtMentionTokenizerAndCatalogTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты токенизатора ComposerTriggerScanner / AtMentionTokens и сервиса каталога AtMentionCatalogService
//  (AC-1, AC-2, AC-3 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AtMentionTokenizerAndCatalogTests (AC-1, AC-2, AC-3)", .serialized)
struct AtMentionTokenizerAndCatalogTests {
    private enum Tokens {
        static let tempDirPrefix = "mcpcoop-at-mention-catalog-test-"
        static let kernelRelativePath = "Sources/App/Kernel.swift"
        static let modelsRelativePath = "Sources/App/Models/User.swift"
        static let secretEnvRelativePath = ".env.local"
        static let gitHooksRelativePath = ".git/hooks/pre-commit"
        static let testCommitHash = "cad7456123456789abcdef0123456789abcdef01"
        static let testCommitShortHash = "cad7456"
        static let testCommitSubject = "Refactor runtime kernel"
        static let testPlanFileName = "implementation_plan.md"
        static let testMCPResourceURI = "docs/api"
        static let testMCPServerID = "local:docs"
        static let testMCPServerTitle = "Documentation Server"
    }

    // MARK: - 1. Тесты токенизатора триггеров композера (AC-2, AC-3)

    @Test("AC-2: AtMentionTokens.activeAutocompleteMatch активируется в начале строки, после пробела и переноса строки")
    func triggerActivationBoundaries() {
        // 1. Начало строки: @токен
        let atStart = "@agentic-factory/Core/Kernel.swift"
        let matchStart = AtMentionTokens.activeAutocompleteMatch(in: atStart, caretUTF16Offset: atStart.utf16.count)
        #expect(matchStart != nil)
        #expect(matchStart?.query == "agentic-factory/Core/Kernel.swift")
        #expect(matchStart?.atUTF16Location == 0)

        // 2. После пробела
        let afterSpace = "сверь @con-runtime-sandbox с эталоном"
        let caretAfterSpace = ("сверь @con-runtime-sandbox" as NSString).length // позиция сразу после @con-runtime-sandbox
        let matchSpace = AtMentionTokens.activeAutocompleteMatch(in: afterSpace, caretUTF16Offset: caretAfterSpace)
        #expect(matchSpace != nil)
        #expect(matchSpace?.query == "con-runtime-sandbox")

        // 3. После переноса строки
        let afterNewline = "Первая строка\n@git:diff"
        let matchNewline = AtMentionTokens.activeAutocompleteMatch(in: afterNewline, caretUTF16Offset: afterNewline.utf16.count)
        #expect(matchNewline != nil)
        #expect(matchNewline?.query == "git:diff")

        // 4. Поддержка спецсимволов пути и якорей: /, ., :, -, _, #
        let complexToken = "@PathCanonicalizer#L13"
        let matchComplex = AtMentionTokens.activeAutocompleteMatch(in: complexToken, caretUTF16Offset: complexToken.utf16.count)
        #expect(matchComplex != nil)
        #expect(matchComplex?.query == "PathCanonicalizer#L13")
    }

    @Test("AC-2: Токенизатор строго отсекает email, символы без пробела слева и текст внутри обратных кавычек")
    func triggerRejectionsAndCodeSpanSafety() {
        // 1. Email-адреса не должны вызывать палитру
        let email = "user@domain.com"
        let matchEmail = AtMentionTokens.activeAutocompleteMatch(in: email, caretUTF16Offset: email.utf16.count)
        #expect(matchEmail == nil)

        // 2. Слияние с предшествующим словом без пробела
        let glued = "package@1.0.0"
        let matchGlued = AtMentionTokens.activeAutocompleteMatch(in: glued, caretUTF16Offset: glued.utf16.count)
        #expect(matchGlued == nil)

        let gluedWord = "foo@bar"
        let matchGluedWord = AtMentionTokens.activeAutocompleteMatch(in: gluedWord, caretUTF16Offset: gluedWord.utf16.count)
        #expect(matchGluedWord == nil)

        // 3. Внутри инлайн-кода (`@foo`)
        let inlineCode = "Смотри код `@ignored` в файле"
        let caretInsideInline = 19 // внутри @ignored
        let matchInline = AtMentionTokens.activeAutocompleteMatch(in: inlineCode, caretUTF16Offset: caretInsideInline)
        #expect(matchInline == nil)

        // 4. Внутри блочного кода (```...```)
        let fencedBlock = "```swift\nlet x = @unknown\n```"
        let caretInsideBlock = 20
        let matchBlock = AtMentionTokens.activeAutocompleteMatch(in: fencedBlock, caretUTF16Offset: caretInsideBlock)
        #expect(matchBlock == nil)
    }

    @Test("AC-3: extractStandaloneMentions извлекает несколько токенов, соседствует со слэш-командами и игнорирует код")
    func extractStandaloneMentionsMultiTokenAndCodeSafety() {
        let prompt = "сверь @AgentKernel.swift с @con-runtime-sandbox и @git:diff через @explorer и команду /plan"
        let extracted = AtMentionTokens.extractStandaloneMentions(in: prompt)

        #expect(extracted.count == 4)
        #expect(extracted.map(\.query) == [
            "AgentKernel.swift",
            "con-runtime-sandbox",
            "git:diff",
            "explorer"
        ])

        // Проверка сосуществования с кодовыми блоками
        let mixedWithCode = "не трогай `@ignored` но прочитай @valid.swift и `@still_ignored`"
        let mixedExtracted = AtMentionTokens.extractStandaloneMentions(in: mixedWithCode)

        #expect(mixedExtracted.count == 1)
        #expect(mixedExtracted.first?.query == "valid.swift")
    }

    // MARK: - 2. Тесты каталога AtMentionCatalogService и Zero-Trust обходчика (AC-1, AC-2)

    @Test("AC-1, AC-2: Каталог проектного WorkspaceAuthority собирает все 7 контуров без Rules и с безопасным обходом")
    func catalogFullProjectContourCollection() throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Создаём структуру проектных файлов
        let sourcesURL = tempDir.appendingPathComponent("Sources/App/Models", isDirectory: true)
        try FileManager.default.createDirectory(at: sourcesURL, withIntermediateDirectories: true)

        let kernelURL = tempDir.appendingPathComponent(Tokens.kernelRelativePath)
        try Data("struct AgentKernel {}\n".utf8).write(to: kernelURL)

        let modelsURL = tempDir.appendingPathComponent(Tokens.modelsRelativePath)
        try Data("struct User {}\n".utf8).write(to: modelsURL)

        // Создаём защищённые файлы (должны быть отфильтрованы!)
        let envURL = tempDir.appendingPathComponent(Tokens.secretEnvRelativePath)
        try Data("SECRET=1\n".utf8).write(to: envURL)

        let hooksURL = tempDir.appendingPathComponent(".git/hooks", isDirectory: true)
        try FileManager.default.createDirectory(at: hooksURL, withIntermediateDirectories: true)
        let hookFileURL = tempDir.appendingPathComponent(Tokens.gitHooksRelativePath)
        try Data("#!/bin/sh\n".utf8).write(to: hookFileURL)

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempDir)

        // Формируем граф контекста с узлом и символом
        let astSymbol = SwiftASTSymbolDescriptor(
            kind: .structDecl,
            name: "AgentKernel",
            inheritanceTypes: ["Sendable"],
            relativeFilePath: Tokens.kernelRelativePath,
            lineNumber: 1
        )
        let contextNode = ContextGraphNodeDescriptor(
            id: "con-runtime-sandbox",
            fileStem: "con-runtime-sandbox",
            kind: .contract,
            layer: .crossCutting,
            title: "Runtime Sandbox Architecture",
            summaryText: "Seatbelt & Boundary specs",
            markdownBody: "# Runtime Sandbox Architecture Spec",
            updatedAt: "2026-11-11",
            tags: ["sandbox"],
            sourceFiles: [Tokens.kernelRelativePath],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [astSymbol],
            validationIssues: [],
            canonicalFilePath: tempDir.appendingPathComponent(".context/entities/contracts/con-runtime-sandbox.md").path,
            relativeDisplayPath: ".context/entities/contracts/con-runtime-sandbox.md"
        )
        let graphSnapshot = ContextGraphSnapshot(
            rootIndexNode: nil,
            nodesByID: [contextNode.id: contextNode],
            orderedNodes: [contextNode]
        )

        // Изменённые файлы из Changes
        let changedFiles = [
            AgentChangedFileItem(
                directoryPath: "Sources/App",
                fileName: "Kernel.swift",
                kind: .modified,
                addedLines: 10,
                deletedLines: 2
            )
        ]

        // Незапушенные коммиты
        let unpushedCommits = [
            AgentUnpushedCommitItem(
                commitHash: Tokens.testCommitHash,
                shortHash: Tokens.testCommitShortHash,
                subject: Tokens.testCommitSubject
            )
        ]

        // Ростер саб-агентов отряда (исключая .mainAgent)
        let squadSpecs = [
            SystemHarnessAgentRoleSpec.defaultFallbackSpec(for: .mainAgent),
            SystemHarnessAgentRoleSpec(
                id: "role:explorer",
                actorTag: .subAgent(index: 1),
                roleSlug: "explorer",
                displayName: "Explorer Subagent",
                description: "Codebase explorer",
                promptTemplateName: "explorer",
                allowedToolKinds: [.searchCodebase, .readFile],
                filesystemWriteAllowed: false
            ),
            SystemHarnessAgentRoleSpec(
                id: "role:implementer",
                actorTag: .subAgent(index: 2),
                roleSlug: "implementer",
                displayName: "Implementer Subagent",
                description: "Code implementer",
                promptTemplateName: "implementer",
                allowedToolKinds: [.writeFile, .editFile],
                filesystemWriteAllowed: true
            ),
            SystemHarnessAgentRoleSpec(
                id: "role:reviewer",
                actorTag: .subAgent(index: 3),
                roleSlug: "reviewer",
                displayName: "Reviewer Subagent",
                description: "Code reviewer",
                promptTemplateName: "reviewer",
                allowedToolKinds: [.searchCodebase, .readFile],
                filesystemWriteAllowed: false
            )
        ]

        // Сессионные артефакты
        let artifacts = [
            AgentArtifactItem(
                fileName: Tokens.testPlanFileName,
                kind: .plan,
                artifactFilePath: tempDir.appendingPathComponent(Tokens.testPlanFileName).path,
                byteCount: 120
            )
        ]

        // MCP ресурсы
        let mcpResources = [
            MCPDiscoveredResourceDescriptor(
                serverID: Tokens.testMCPServerID,
                serverTitle: Tokens.testMCPServerTitle,
                uri: Tokens.testMCPResourceURI,
                name: "api-reference"
            )
        ]

        let input = AtMentionCatalogInput(
            workspaceAuthority: authority,
            contextGraphMode: .enabled,
            contextGraphSnapshot: graphSnapshot,
            changedFiles: changedFiles,
            unpushedCommits: unpushedCommits,
            sessionArtifacts: artifacts,
            mcpResources: mcpResources,
            squadSpecs: squadSpecs
        )

        let service = AtMentionCatalogService()
        let snapshot = service.buildCatalogSnapshot(input: input)

        // 1. Присутствуют все 7 контуров
        #expect(snapshot.categories.count == AtMentionCategoryKind.allCases.count)
        #expect(snapshot.categories.contains(.filesAndFolders))
        #expect(snapshot.categories.contains(.astSymbols))
        #expect(snapshot.categories.contains(.contextGraph))
        #expect(snapshot.categories.contains(.git))
        #expect(snapshot.categories.contains(.subagents))
        #expect(snapshot.categories.contains(.artifacts))
        #expect(snapshot.categories.contains(.mcpResources))

        // 2. Инвариант: Rules явно исключены из каталога (они компилируются в pinnedSystemPrompt)
        let ruleCandidate = snapshot.allCandidates.first { $0.category.rawValue.contains("rule") }
        #expect(ruleCandidate == nil)

        // 3. Главный агент [MA] исключён из кандидатов саб-агентов
        let agentCandidates = snapshot.allCandidates.filter { $0.category == .subagents }
        #expect(agentCandidates.count == 3)
        #expect(agentCandidates.map(\.insertionToken).sorted() == ["explorer", "implementer", "reviewer"])

        // 4. Git diff и коммиты присутствуют
        let gitDiffCandidate = snapshot.allCandidates.first { $0.insertionToken == AtMentionTokens.gitDiffTokenBody }
        #expect(gitDiffCandidate != nil)
        #expect(gitDiffCandidate?.isPrioritySessionItem == true)

        let commitCandidate = snapshot.allCandidates.first { $0.insertionToken.contains(Tokens.testCommitShortHash) }
        #expect(commitCandidate != nil)

        // 5. Защищённые файлы .env и .git/hooks НЕ должны попасть в каталог
        let leakedSecret = snapshot.allCandidates.first { $0.insertionToken.contains(".env") || $0.insertionToken.contains(".git") }
        #expect(leakedSecret == nil)

        // 6. Приоритетные элементы сессии
        #expect(snapshot.priorityCandidates.contains { $0.insertionToken == AtMentionTokens.gitDiffTokenBody })
        #expect(snapshot.priorityCandidates.contains { $0.insertionToken == Tokens.kernelRelativePath })
    }

    @Test("AC-1: В режиме Scratch доступны ТОЛЬКО [.subagents, .artifacts, .mcpResources]")
    func catalogScratchModeHonestContourIsolation() throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Scratch authority (0o700)
        let scratchSessionID = UUID()
        let scratchAuthority = WorkspaceAuthority(
            sessionID: scratchSessionID,
            mode: .scratch(sessionID: scratchSessionID),
            rootDirectoryURL: tempDir
        )

        let squadSpecs = [
            SystemHarnessAgentRoleSpec(
                id: "role:explorer",
                actorTag: .subAgent(index: 1),
                roleSlug: "explorer",
                displayName: "Explorer Subagent",
                description: "Explorer",
                promptTemplateName: "explorer",
                allowedToolKinds: [.readFile]
            )
        ]

        let input = AtMentionCatalogInput(
            workspaceAuthority: scratchAuthority,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            changedFiles: [],
            unpushedCommits: [],
            sessionArtifacts: [
                AgentArtifactItem(fileName: "note.txt", kind: .attachment)
            ],
            mcpResources: [],
            squadSpecs: squadSpecs
        )

        let service = AtMentionCatalogService()
        let snapshot = service.buildCatalogSnapshot(input: input)

        // Доступны только сессионные контуры
        #expect(snapshot.categories.count == 3)
        #expect(snapshot.categories == [.subagents, .artifacts, .mcpResources])
        #expect(!snapshot.categories.contains(.filesAndFolders))
        #expect(!snapshot.categories.contains(.astSymbols))
        #expect(!snapshot.categories.contains(.contextGraph))
        #expect(!snapshot.categories.contains(.git))

        // В кандидатах отсутствуют файловые сущности
        let fileItem = snapshot.allCandidates.first { $0.category == .filesAndFolders }
        #expect(fileItem == nil)
    }

    @Test("AC-1: При ContextGraphMode == .disabled контур contextGraph и [CTX] кандидаты полностью исключаются")
    func catalogDisabledContextGraphABIsolation() throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempDir)

        let node = ContextGraphNodeDescriptor(
            id: "mod-core-runtime",
            fileStem: "mod-core-runtime",
            kind: .module,
            layer: .core,
            title: "Core Runtime",
            summaryText: "Runtime specs",
            markdownBody: "Content",
            updatedAt: "2026-11-11",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/path",
            relativeDisplayPath: ".context/modules/mod-core-runtime.md"
        )
        let graph = ContextGraphSnapshot(orderedNodes: [node])

        let inputDisabled = AtMentionCatalogInput(
            workspaceAuthority: authority,
            contextGraphMode: .disabled,
            contextGraphSnapshot: graph,
            changedFiles: [],
            unpushedCommits: [],
            sessionArtifacts: [],
            mcpResources: [],
            squadSpecs: []
        )

        let service = AtMentionCatalogService()
        let snapshotDisabled = service.buildCatalogSnapshot(input: inputDisabled)

        #expect(!snapshotDisabled.categories.contains(.contextGraph))
        #expect(!snapshotDisabled.categories.contains(.astSymbols))
        #expect(snapshotDisabled.allCandidates.first { $0.category == .contextGraph } == nil)
    }

    @Test("AC-2: Ранжирование filterCandidates учитывает exact, camelCase/boundary, prefix и cap 30 результатов")
    func catalogFilterCandidatesRankingTiers() {
        let candidateKernel = AtMentionCandidateDescriptor(
            id: "file:AgentKernel.swift",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: "agentic-factory/Core/Kernel/AgentKernel.swift",
            title: "AgentKernel.swift",
            subtitle: "agentic-factory/Core/Kernel/AgentKernel.swift",
            target: .workspaceFile(relativePath: "agentic-factory/Core/Kernel/AgentKernel.swift"),
            isPrioritySessionItem: false
        )

        let candidateOther = AtMentionCandidateDescriptor(
            id: "file:KernelOther.swift",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: "Some/Path/KernelOther.swift",
            title: "KernelOther.swift",
            subtitle: "Some/Path/KernelOther.swift",
            target: .workspaceFile(relativePath: "Some/Path/KernelOther.swift"),
            isPrioritySessionItem: false
        )

        let candidateSubstring = AtMentionCandidateDescriptor(
            id: "file:Myakerfile.swift",
            category: .filesAndFolders,
            badge: .file,
            insertionToken: "Sources/Myakerfile.swift",
            title: "Myakerfile.swift",
            subtitle: "Sources/Myakerfile.swift",
            target: .workspaceFile(relativePath: "Sources/Myakerfile.swift"),
            isPrioritySessionItem: false
        )

        let snapshot = AtMentionCatalogSnapshot(
            categories: [.filesAndFolders],
            priorityCandidates: [candidateKernel],
            allCandidates: [candidateSubstring, candidateOther, candidateKernel]
        )

        // 1. Пустой запрос: возвращает приоритетные элементы
        let emptyQueryResults = snapshot.filterCandidates(query: "")
        #expect(emptyQueryResults == [candidateKernel])

        // 2. Boundary / camelCase совпадение: запрос "ker"
        // "AgentKernel.swift" матчится на границе заглавной K (boundary score 700)
        // "Myakerfile.swift" матчится только как внутренняя подстрока (substring score 100/200)
        let queryResults = snapshot.filterCandidates(query: "ker")
        #expect(queryResults.first?.id == candidateKernel.id)

        // 3. Ограничение maxResults
        let manyCandidates = (0..<50).map { idx in
            AtMentionCandidateDescriptor(
                id: "file:\(idx).swift",
                category: .filesAndFolders,
                badge: .file,
                insertionToken: "File\(idx).swift",
                title: "File\(idx).swift",
                target: .workspaceFile(relativePath: "File\(idx).swift")
            )
        }
        let largeSnapshot = AtMentionCatalogSnapshot(
            categories: [.filesAndFolders],
            priorityCandidates: [],
            allCandidates: manyCandidates
        )
        let cappedResults = largeSnapshot.filterCandidates(query: "File", maxResults: 30)
        #expect(cappedResults.count == 30)
    }
}
