//
//  AtMentionResolverSecurityAndCacheTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты резолвера AtMentionContextResolver: Smart Progressive Injection, прогрев Контура #4 Read Cache,
//  директивы саб-агентов и Zero-Trust безопасность (AC-4, AC-5, AC-7 / Swift Testing / Sendable / Zero Magic)
//

import Foundation
import Testing
@testable import MCP_Coop_Agentic_Factory

@Suite("AtMentionResolverSecurityAndCacheTests (AC-4, AC-5, AC-7)", .serialized)
struct AtMentionResolverSecurityAndCacheTests {
    private enum Tokens {
        static let tempDirPrefix = "mcpcoop-at-mention-resolver-test-"
        static let smallFileName = "Small.swift"
        static let largeFileName = "Large.swift"
        static let serviceFileName = "Service.swift"
        static let escapeFileName = "escape.swift"
        static let secretEnvName = ".env.local"
        static let secretKeyName = "id_rsa"
        static let contextNodeID = "con-runtime-sandbox"
        static let contextNodePath = ".context/entities/contracts/con-runtime-sandbox.md"
        static let externalSecretContent = "SUPER_SECRET_TOKEN=xyz"
    }

    // MARK: - 1. Smart Progressive Injection для файлов (малый vs оверсайзд) (AC-4)

    @Test("AC-4: Малый файл инжектится полностью в формате ReadFileToolExecutor, а оверсайзд (>400 строк) — как структурный паспорт")
    func fileProgressiveInjectionThresholds() async throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 1. Малый файл: 20 строк
        let smallLines = (1...20).map { "let line\($0) = \($0)" }.joined(separator: "\n")
        let smallURL = tempDir.appendingPathComponent(Tokens.smallFileName)
        try Data(smallLines.utf8).write(to: smallURL)

        // 2. Оверсайзд файл: 450 строк
        var largeLinesBuffer = ["class HugeService {"]
        for idx in 1...448 {
            largeLinesBuffer.append("    func action\(idx)() -> Int { \(idx) }")
        }
        largeLinesBuffer.append("}")
        let largeContent = largeLinesBuffer.joined(separator: "\n")
        let largeURL = tempDir.appendingPathComponent(Tokens.largeFileName)
        try Data(largeContent.utf8).write(to: largeURL)

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempDir)

        let catalogInput = AtMentionCatalogInput(
            workspaceAuthority: authority,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            changedFiles: [],
            unpushedCommits: [],
            sessionArtifacts: [],
            mcpResources: [],
            squadSpecs: []
        )
        let catalogService = AtMentionCatalogService()
        let catalogSnapshot = catalogService.buildCatalogSnapshot(input: catalogInput)

        let resolver = AtMentionContextResolver()

        // Запрос с малым и большим файлами
        let prompt = "Изучи @Small.swift и проверь @Large.swift"
        let request = AtMentionResolutionRequest(
            promptText: prompt,
            explicitAttachments: [],
            catalogSnapshot: catalogSnapshot,
            workspaceAuthority: authority,
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            blocksMutatingToolsInTurn: false
        )

        let outcome = await resolver.resolve(request)
        let xml = try #require(outcome.renderedMentionedContextXML)

        // Малый файл должен быть injection="full" с нумерованным выводом строк
        #expect(xml.contains("injection=\"full\""))
        #expect(xml.contains("Showing lines 1-20 of 20"))
        #expect(xml.contains("1: let line1 = 1"))

        // Большой файл должен быть injection="structural_passport" с превью и сигнатурами
        #expect(xml.contains("injection=\"structural_passport\""))
        #expect(xml.contains("[File Structural Passport — 450 lines"))
        #expect(xml.contains("Use read_file(path: \"Large.swift\""))
        #expect(xml.contains("class HugeService"))

        // В warnings должно быть зафиксировано превышение бюджета для Large.swift
        #expect(outcome.warnings.contains { warning in
            if case let .tokenBudgetExceeded(token, _) = warning {
                return token.contains("Large.swift")
            }
            return false
        })

        // В preloadedReadCacheEntries должна присутствовать запись для Small.swift
        let smallCacheEntry = outcome.preloadedReadCacheEntries.first { $0.targetKey == Tokens.smallFileName }
        #expect(smallCacheEntry != nil)
        #expect(smallCacheEntry?.toolName == AgentToolTokens.readFileToolName)
    }

    // MARK: - 2. Прогрессивное раскрытие символов, директорий и узлов графа контекста (AC-4)

    @Test("AC-4: Инжекция AST-среза символа, паспорта директории и изоляция узлов графа контекста")
    func symbolsDirectoriesAndContextNodesInjection() async throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Создаём файл с символом на строке 30
        var serviceLines: [String] = []
        for idx in 1...29 {
            serviceLines.append("// Header comment line \(idx)")
        }
        serviceLines.append("func processPaymentOrder(orderID: String) -> Bool {")
        for idx in 31...70 {
            serviceLines.append("    let step\(idx) = \(idx)")
        }
        serviceLines.append("}")
        let serviceURL = tempDir.appendingPathComponent(Tokens.serviceFileName)
        try Data(serviceLines.joined(separator: "\n").utf8).write(to: serviceURL)

        // Создаём вложенную директорию с файлами
        let subDirURL = tempDir.appendingPathComponent("Sources/Components", isDirectory: true)
        try FileManager.default.createDirectory(at: subDirURL, withIntermediateDirectories: true)
        try Data("struct CompA {}\n".utf8).write(to: subDirURL.appendingPathComponent("CompA.swift"))
        try Data("struct CompB {}\n".utf8).write(to: subDirURL.appendingPathComponent("CompB.swift"))

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempDir)

        let contextNode = ContextGraphNodeDescriptor(
            id: Tokens.contextNodeID,
            fileStem: "con-runtime-sandbox",
            kind: .contract,
            layer: .crossCutting,
            title: "Runtime Sandbox Architecture",
            summaryText: "Seatbelt specs",
            markdownBody: "## Sandbox Specification\nSeatbelt isolation rules.",
            updatedAt: "2026-11-11",
            tags: ["sandbox"],
            sourceFiles: [Tokens.serviceFileName],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: tempDir.appendingPathComponent(Tokens.contextNodePath).path,
            relativeDisplayPath: Tokens.contextNodePath
        )
        let graphSnapshot = ContextGraphSnapshot(orderedNodes: [contextNode])

        let symbolTarget = AtMentionTarget.astSymbol(
            relativeFilePath: Tokens.serviceFileName,
            symbolName: "processPaymentOrder",
            kindRawValue: "func",
            line: 30
        )
        let symbolAttachment = AtMentionAttachment(
            id: symbolTarget.canonicalTargetKey,
            badge: .symbol,
            insertionToken: "processPaymentOrder#L30",
            displayTitle: "processPaymentOrder",
            target: symbolTarget
        )

        let dirTarget = AtMentionTarget.workspaceDirectory(relativePath: "Sources/Components")
        let dirAttachment = AtMentionAttachment(
            id: dirTarget.canonicalTargetKey,
            badge: .directory,
            insertionToken: "Sources/Components",
            displayTitle: "Components",
            target: dirTarget
        )

        let nodeTarget = AtMentionTarget.contextNode(nodeID: Tokens.contextNodeID, relativeFilePath: Tokens.contextNodePath)
        let nodeAttachment = AtMentionAttachment(
            id: nodeTarget.canonicalTargetKey,
            badge: .contextNode,
            insertionToken: "con-runtime-sandbox",
            displayTitle: "Runtime Sandbox Architecture",
            target: nodeTarget
        )

        let resolver = AtMentionContextResolver()

        // 1. Прогон при ContextGraphMode == .enabled
        let requestEnabled = AtMentionResolutionRequest(
            promptText: "Проанализируй архитектуру",
            explicitAttachments: [symbolAttachment, dirAttachment, nodeAttachment],
            catalogSnapshot: .empty,
            workspaceAuthority: authority,
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            contextGraphMode: .enabled,
            contextGraphSnapshot: graphSnapshot,
            blocksMutatingToolsInTurn: false
        )
        let outcomeEnabled = await resolver.resolve(requestEnabled)
        let xmlEnabled = try #require(outcomeEnabled.renderedMentionedContextXML)

        // Проверяем срез символа (line 30 - 10 = line 20 до line 30 + 45 = line 71)
        #expect(xmlEnabled.contains("injection=\"symbol_slice\""))
        #expect(xmlEnabled.contains("Showing lines 20-71 of 71"))
        #expect(xmlEnabled.contains("30: func processPaymentOrder"))

        // Проверяем структурный паспорт каталога
        #expect(xmlEnabled.contains("injection=\"structural_passport\""))
        #expect(xmlEnabled.contains("[Directory Structural Passport — 2 items"))
        #expect(xmlEnabled.contains("CompA.swift"))
        #expect(xmlEnabled.contains("CompB.swift"))

        // Проверяем инжекцию узла графа контекста
        #expect(xmlEnabled.contains("kind=\"context_node\""))
        #expect(xmlEnabled.contains("id=\"con-runtime-sandbox\""))
        #expect(xmlEnabled.contains("## Sandbox Specification"))

        // 2. Прогон при ContextGraphMode == .disabled (A/B изоляция)
        let requestDisabled = AtMentionResolutionRequest(
            promptText: "Проанализируй архитектуру",
            explicitAttachments: [nodeAttachment],
            catalogSnapshot: .empty,
            workspaceAuthority: authority,
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            contextGraphMode: .disabled,
            contextGraphSnapshot: graphSnapshot,
            blocksMutatingToolsInTurn: false
        )
        let outcomeDisabled = await resolver.resolve(requestDisabled)
        #expect(outcomeDisabled.renderedMentionedContextXML == nil)
    }

    // MARK: - 3. Прогрев Контура #4 SHA-256 Read Cache и 100% Cache Hit (AC-4)

    @Test("AC-4: Инжекция файла и узла графа контекста прогревает Контур #4 Read Cache, обеспечивая 100% hit последующих вызовов")
    func readCachePreloadAndSubsequentToolHit() async throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileContent = (1...20)
            .map { "    let cacheLine\($0) = \"deterministic-read-cache-payload-line-\($0)\"" }
            .joined(separator: "\n")
            .appending("\n")
        let wrappedFileContent = "struct FastCacheService {\n\(fileContent)}\n"
        let fileURL = tempDir.appendingPathComponent("FastCacheService.swift")
        try Data(wrappedFileContent.utf8).write(to: fileURL)

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempDir)
        let sessionID = authority.sessionID

        let attachment = AtMentionAttachment(
            id: "file:FastCacheService.swift",
            badge: .file,
            insertionToken: "FastCacheService.swift",
            displayTitle: "FastCacheService.swift",
            target: .workspaceFile(relativePath: "FastCacheService.swift")
        )

        let resolver = AtMentionContextResolver()
        let request = AtMentionResolutionRequest(
            promptText: "Посмотри @FastCacheService.swift",
            explicitAttachments: [attachment],
            catalogSnapshot: .empty,
            workspaceAuthority: authority,
            sessionID: sessionID,
            actorTag: .mainAgent,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            blocksMutatingToolsInTurn: false
        )

        let outcome = await resolver.resolve(request)
        let cacheEntry = try #require(outcome.preloadedReadCacheEntries.first)

        // Инициализируем хранилище кеша чтения Контура #4
        let readCacheStore = ToolOutputReadCacheStore()

        // Прогреваем кэш полученной записью меншена
        readCacheStore.seedPreloadedRead(
            sessionID: sessionID,
            actorTag: .mainAgent,
            toolName: cacheEntry.toolName,
            targetKey: cacheEntry.targetKey,
            content: cacheEntry.outputContent,
            fileModificationGuardSHA256: cacheEntry.sha256Hex
        )

        // Имитируем последующий вызов read_file тем же агентом на шаге 1
        let toolCheck = readCacheStore.deduplicateIfUnchanged(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .execution,
            stepIndex: 1,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: cacheEntry.targetKey,
            freshOutput: cacheEntry.outputContent,
            fileModificationGuardSHA256: cacheEntry.sha256Hex
        )

        // Проверяем 100% попадание в Контур #4 Read Cache
        #expect(toolCheck.wasCacheHit == true)
        #expect(toolCheck.savedTokens > 0)
        #expect(toolCheck.output.contains("[Cached unchanged"))
    }

    // MARK: - 4. Директива делегирования саб-агентам и липкий режим Sticky Read-Only (AC-5)

    @Test("AC-5: Упоминание саб-агентов формирует subagent_delegation_directive с правилами Sticky Read-Only")
    func subagentDelegationDirectivesWithStickyReadOnly() async {
        let explorerTarget = AtMentionTarget.subagent(
            actorTag: .subAgent(index: 1),
            roleSlug: "explorer",
            displayName: "Explorer Subagent",
            allowsFilesystemWrite: false
        )
        let implementerTarget = AtMentionTarget.subagent(
            actorTag: .subAgent(index: 2),
            roleSlug: "implementer",
            displayName: "Implementer Subagent",
            allowsFilesystemWrite: true
        )

        let explorerAttachment = AtMentionAttachment(
            id: explorerTarget.canonicalTargetKey,
            badge: .subagent,
            insertionToken: "explorer",
            displayTitle: "Explorer",
            target: explorerTarget
        )
        let implementerAttachment = AtMentionAttachment(
            id: implementerTarget.canonicalTargetKey,
            badge: .subagent,
            insertionToken: "implementer",
            displayTitle: "Implementer",
            target: implementerTarget
        )

        let resolver = AtMentionContextResolver()

        // 1. Обычный ход (мутации разрешены)
        let requestNormal = AtMentionResolutionRequest(
            promptText: "Делегируй задачу",
            explicitAttachments: [explorerAttachment, implementerAttachment],
            catalogSnapshot: .empty,
            workspaceAuthority: nil,
            sessionID: UUID(),
            actorTag: .mainAgent,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            blocksMutatingToolsInTurn: false
        )
        let outcomeNormal = await resolver.resolve(requestNormal)
        let xmlNormal = outcomeNormal.renderedMentionedContextXML ?? ""

        #expect(xmlNormal.contains("<subagent_delegation_directive read_only=\"false\">"))
        #expect(xmlNormal.contains("@explorer (SA-1)"))
        #expect(xmlNormal.contains("@implementer (SA-2)"))
        #expect(xmlNormal.contains("You MUST delegate the corresponding subtasks to these subagents via `delegate_subagent`"))

        // 2. Липкий режим Sticky Read-Only (/plan или /grill-me)
        let requestReadOnly = AtMentionResolutionRequest(
            promptText: "Делегируй задачу",
            explicitAttachments: [explorerAttachment, implementerAttachment],
            catalogSnapshot: .empty,
            workspaceAuthority: nil,
            sessionID: UUID(),
            actorTag: .mainAgent,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            blocksMutatingToolsInTurn: true
        )
        let outcomeReadOnly = await resolver.resolve(requestReadOnly)
        let xmlReadOnly = outcomeReadOnly.renderedMentionedContextXML ?? ""

        #expect(xmlReadOnly.contains("<subagent_delegation_directive read_only=\"true\">"))
        #expect(xmlReadOnly.contains("CRITICAL: The current turn is running under Sticky Read-Only mode."))
    }

    // MARK: - 5. Zero-Trust безопасность, симлинки, секреты и отказоустойчивость (AC-7)

    @Test("AC-7: Симлинки наружу и файлы секретов блокируются, а несуществующие цели не ломают валидные меншены")
    func zeroTrustSecuritySymlinksSecretsAndResilience() async throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        let externalDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Tokens.tempDirPrefix)
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            try? FileManager.default.removeItem(at: externalDir)
        }

        // 1. Создаём внешний секретный файл
        let externalSecretURL = externalDir.appendingPathComponent("external_secret.txt")
        try Data(Tokens.externalSecretContent.utf8).write(to: externalSecretURL)

        // 2. Создаём симлинк внутри рабочей области, указывающий наружу (Symlink Escape)
        let symlinkURL = tempDir.appendingPathComponent(Tokens.escapeFileName)
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: externalSecretURL)

        // 3. Создаём локальный файл секретов .env.local
        let envURL = tempDir.appendingPathComponent(Tokens.secretEnvName)
        try Data("DATABASE_PASSWORD=secret123\n".utf8).write(to: envURL)

        // 4. Создаём валидный файл
        let validURL = tempDir.appendingPathComponent("Valid.swift")
        try Data("struct ValidModel {}\n".utf8).write(to: validURL)

        let authority = SandboxTestSupport.makeProjectAuthority(rootURL: tempDir)

        let resolver = AtMentionContextResolver()

        // Промпт содержит:
        // - симлинк @escape.swift
        // - секрет @.env.local
        // - несуществующий файл @missing/nonexistent.swift
        // - валидный файл @Valid.swift
        let prompt = "Сравни @escape.swift с @.env.local, проверь @missing/nonexistent.swift и прочитай @Valid.swift"
        let request = AtMentionResolutionRequest(
            promptText: prompt,
            explicitAttachments: [],
            catalogSnapshot: .empty,
            workspaceAuthority: authority,
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            contextGraphMode: .enabled,
            contextGraphSnapshot: .empty,
            blocksMutatingToolsInTurn: false
        )

        let outcome = await resolver.resolve(request)

        // 1. Симлинк наружу отклонён
        #expect(outcome.warnings.contains { warning in
            if case let .symlinkEscapeRejected(path) = warning {
                return path.contains(Tokens.escapeFileName)
            }
            return false
        })

        // 2. Секретный файл .env.local заблокирован
        #expect(outcome.warnings.contains { warning in
            if case let .protectedPathBlocked(path) = warning {
                return path.contains(Tokens.secretEnvName)
            }
            return false
        })

        // 3. Несуществующий таргет зафиксирован в warnings без падения резолвера
        #expect(outcome.warnings.contains { warning in
            if case let .nonexistentTarget(token) = warning {
                return token.contains("missing/nonexistent.swift")
            }
            return false
        })

        // 4. Секретные данные НЕ утекли в XML
        let xml = outcome.renderedMentionedContextXML ?? ""
        #expect(!xml.contains(Tokens.externalSecretContent))
        #expect(!xml.contains("DATABASE_PASSWORD"))

        // 5. Валидный файл успешно разрешён и включён в XML
        #expect(xml.contains("path=\"Valid.swift\""))
        #expect(xml.contains("struct ValidModel"))
        #expect(outcome.resolvedAttachments.contains { $0.insertionToken == "Valid.swift" })
    }
}
