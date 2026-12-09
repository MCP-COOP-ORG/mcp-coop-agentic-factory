// ABOUTME: DomainTests/SystemHarnessTests.swift
// ROLE: Модульные тесты встроенного системного харнеса, 11 ролей, пресета сессии, компилятора промптов и графа воркфлоу.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой ввод-вывод.
// CONTEXT: Проверяет загрузчик датасета SystemHarness, поиск чертежей ролей и компиляцию промптов.

import Domain
import Foundation
import SystemHarness
import Testing

// MARK: - Тесты загрузчика системного харнеса

@Suite("BundledSystemHarnessDatasetLoader & Resources")
struct BundledSystemHarnessDatasetLoaderTests {
    private let snapshot: SystemHarnessDatasetSnapshot

    init() throws {
        self.snapshot = try BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()
    }

    @Test
    func `Выбрасывает SystemHarnessDatasetLoaderError при пустом или повреждённом бандле`() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-empty-bundle-\(UUID().uuidString).bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let emptyBundle = try #require(Bundle(url: tempDir))
        #expect(throws: SystemHarnessDatasetLoaderError.self) {
            _ = try BundledSystemHarnessDatasetLoader.loadDefaultSnapshot(
                from: emptyBundle,
                allowSourceFallback: false
            )
        }
    }

    @Test
    func `Загружает встроенный снимок с валидными базовыми промптами и пресетом сессии`() {
        #expect(!snapshot.orchestratorSystemPrompt.isEmpty)
        #expect(!snapshot.subagentPromptTemplate.isEmpty)
        #expect(!snapshot.toolUseGuidelines.isEmpty)
        #expect(!snapshot.skillsIntroInstruction.isEmpty)
        #expect(!snapshot.decisionSystemPrompt.isEmpty)
        #expect(!snapshot.executionSystemPrompt.isEmpty)
        #expect(snapshot.sessionPreset.rootRoleSlug == "coordinator")
        #expect(snapshot.sessionPreset.maxDelegationDepth == 1)
        #expect(snapshot.sessionPreset.availableRoleSlugs.count == 11)
    }

    @Test
    func `Содержит все 11 ролей по 4 департаментам без аббревиатур`() {
        let squad = snapshot.squadSpecs
        #expect(squad.count == 11)

        let slugs = Set(squad.map(\.roleSlug))
        let expectedSlugs: Set = [
            "coordinator",
            "explorer", "browser", "architect", "docs",
            "implementer", "debugger",
            "reviewer", "qa", "security", "perf"
        ]
        #expect(slugs == expectedSlugs)

        let coordinatorSpec = squad.first { $0.roleSlug == "coordinator" }
        #expect(coordinatorSpec?.displayName == "Coordinator")
        #expect(coordinatorSpec?.department == .coordination)
        #expect(coordinatorSpec?.filesystemWriteAllowed == true)
        #expect(coordinatorSpec?.includesContextGraphIndex == true)
    }

    @Test
    func `Содержит схемы встроенных кодинг-инструментов включая search_role_blueprints и complete_handoff`() throws {
        let tools = snapshot.toolDefinitionsByKind
        #expect(tools[.readFile] != nil)
        #expect(tools[.writeFile] != nil)
        #expect(tools[.editFile] != nil)
        #expect(tools[.runCommand] != nil)
        #expect(tools[.queryContext] != nil)
        #expect(tools[.searchRoleBlueprints] != nil)
        #expect(tools[.completeHandoff] != nil)
        #expect(tools[.advancePhase] != nil)

        let readFileTool = try #require(tools[.readFile])
        #expect(readFileTool.name == AgentToolKind.readFile.rawValue)
        #expect(!readFileTool.properties.isEmpty)
    }

    @Test
    func `Загружает встроенные slash-команды системы`() {
        let commands = snapshot.builtInSlashCommands
        #expect(!commands.isEmpty)

        let slugs = Set(commands.map(\.slug))
        #expect(slugs.contains("plan"))
        #expect(slugs.contains("goal"))
        #expect(slugs.contains("learn"))
    }
}

// MARK: - Тесты шаблонизатора системного харнеса

@Suite("SystemHarnessTemplateRenderer Tests")
struct SystemHarnessTemplateRendererTests {
    @Test
    func `Заменяет переменные шаблона и оставляет неизменным текст без плейсхолдеров`() {
        let template = "Project: {{PROJECT_NAME}}, Date: {{DATE}}"
        let rendered = SystemHarnessTemplateRenderer.render(
            template,
            additionalVariables: [
                "{{PROJECT_NAME}}": "AgenticFactoryKit",
                "{{DATE}}": "2026-11-14"
            ]
        )

        #expect(rendered == "Project: AgenticFactoryKit, Date: 2026-11-14")
    }

    @Test
    func `Рендерит плейсхолдеры внутри дескриптора инструмента и его свойств`() {
        let prop = AgentToolParameterProperty(
            name: "param",
            type: "string",
            description: "Property for {{TOOL_TARGET}}"
        )
        let def = AgentToolDefinition(
            name: "test_tool",
            description: "Tool targeting {{TOOL_TARGET}}",
            properties: [prop]
        )

        let rendered = SystemHarnessTemplateRenderer.renderToolDefinition(
            def,
            additionalVariables: ["{{TOOL_TARGET}}": "filesystem"]
        )

        #expect(rendered.description == "Tool targeting filesystem")
        #expect(rendered.properties.first?.description == "Property for filesystem")
    }
}

// MARK: - Тесты провайдера, поиска ролей и графа топологии

@Suite("DefaultSystemHarnessProvider & Graph Topology")
struct DefaultSystemHarnessProviderTests {
    private let provider = DefaultSystemHarnessProvider.shared

    @Test
    func `Предоставляет корректный blueprint для корневого координатора и дочерних ролей`() {
        let rootBlueprint = provider.blueprint(for: .defaultRoot)
        #expect(!rootBlueprint.promptNodes.isEmpty)
        #expect(rootBlueprint.allowedToolKinds.contains(.readFile))
        #expect(rootBlueprint.allowedToolKinds.contains(.runCommand))

        let explorerBlueprint = provider.blueprint(for: AgentInstanceID(roleSlug: "explorer", ordinal: 1))
        #expect(!explorerBlueprint.promptNodes.isEmpty)
    }

    @Test
    func `Возвращает когнитивные системные промпты для узлов Decide и Execute`() {
        let decPrompt = provider.cognitiveNodeSystemPrompt(for: .decision, actorTag: .defaultRoot)
        let excPrompt = provider.cognitiveNodeSystemPrompt(for: .execution, actorTag: .defaultRoot)

        #expect(!decPrompt.isEmpty)
        #expect(!excPrompt.isEmpty)
        #expect(decPrompt != excPrompt)
    }

    @Test
    func `Выполняет in-memory поиск и разрешение чертежей 11 ролей`() {
        #expect(provider.declaredRoleSlugs.count == 11)
        #expect(provider.resolveRoleBlueprint(by: "debugger")?.displayName == "Debugger")
        #expect(provider.resolveRoleBlueprint(by: "implementer-2")?.roleSlug == "implementer")
        #expect(provider.resolveRoleBlueprint(by: "Security")?.department == .qaAndAudit)

        let qaRoles = provider.searchRoleBlueprints(query: "", department: .qaAndAudit, limit: 10)
        #expect(Set(qaRoles.map(\.roleSlug)) == ["reviewer", "qa", "security", "perf"])

        let archMatches = provider.searchRoleBlueprints(query: "architect", department: nil, limit: 5)
        #expect(archMatches.contains(where: { $0.roleSlug == "architect" }))
    }

    @Test
    func `Резолвит граф наследования ролей и 7 базовых воркфлоу без циклов`() {
        #expect(SystemHarnessWorkflowCatalog.allDefinitions.count == 7)
        #expect(!SystemHarnessRoleGraphResolver.hasInheritanceCycle(in: provider.declaredSquadSpecs))
        #expect(provider.resolvedWorkflow(for: .defaultRoot) == nil)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "explorer"))?.id == .discovery)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "architect"))?.id == .plan)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "implementer"))?.id == .implement)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "debugger"))?.id == .debug)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "reviewer"))?.id == .review)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "qa"))?.id == .qa)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "browser"))?.id == .browser)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "docs"))?.id == .implement)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "security"))?.id == .review)
        #expect(provider.resolvedWorkflow(for: AgentInstanceID(roleSlug: "perf"))?.id == .review)
    }

    @Test
    func `Детектирует циклы наследования parentRoleSlug в SystemHarnessRoleGraphResolver`() {
        let cyclicSpecs = [
            SystemHarnessAgentRoleSpec(
                id: "role.a",
                roleSlug: "role_a",
                displayName: "Role A",
                summary: "A",
                promptTemplateName: "a",
                allowedToolKinds: [.readFile],
                parentRoleSlug: "role_b"
            ),
            SystemHarnessAgentRoleSpec(
                id: "role.b",
                roleSlug: "role_b",
                displayName: "Role B",
                summary: "B",
                promptTemplateName: "b",
                allowedToolKinds: [.readFile],
                parentRoleSlug: "role_a"
            )
        ]

        #expect(SystemHarnessRoleGraphResolver.hasInheritanceCycle(in: cyclicSpecs))
        #expect(SystemHarnessRoleGraphResolver.resolveWorkflow(forRoleSlug: "role_a", in: cyclicSpecs) == nil)
    }
}

// MARK: - Тесты компилятора системного промпта

@Suite("SystemHarnessPromptCompiler Tests")
struct SystemHarnessPromptCompilerTests {
    private let compiler = SystemHarnessPromptCompiler()
    private let provider = DefaultSystemHarnessProvider.shared

    @Test
    func `Компилирует системный промпт координатора в режиме thinking`() {
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .defaultRoot,
            using: provider
        )
        let blueprint = provider.blueprint(for: .defaultRoot)

        let output = compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: provider,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            contextGraphMode: .enabled,
            moduleKind: .thinking
        )

        #expect(!output.systemPrompt.isEmpty)
        #expect(output.systemPrompt.contains(manifest.systemPrompt))
    }

    @Test
    func `Санитизирует инструкции контекстного графа при режиме disabled`() {
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .defaultRoot,
            using: provider
        )
        let blueprint = provider.blueprint(for: .defaultRoot)

        let output = compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: provider,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: false,
            contextGraphMode: .disabled,
            moduleKind: .thinking
        )

        #expect(!output.systemPrompt.contains(AgentToolTokens.contextGraphIndexOpenTag))
    }

    @Test
    func `Инжектирует activeWorkflowPhase в скомпилированный промпт без потери структуры`() throws {
        let implementerID = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        let manifest = AgentManifestDescriptor.defaultManifest(for: implementerID, using: provider)
        let blueprint = provider.blueprint(for: implementerID)
        let workflow = try #require(provider.resolvedWorkflow(for: implementerID))
        let mutatePhase = try #require(workflow.phases.first { $0.id == .mutate })

        let output = compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: provider,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: false,
            contextGraphMode: .disabled,
            moduleKind: .thinking,
            activeWorkflowPhase: mutatePhase
        )

        #expect(output.systemPrompt.contains("<active_workflow_phase>"))
        #expect(output.systemPrompt.contains("phase_id: mutate"))
        #expect(output.systemPrompt.contains("</active_workflow_phase>"))
    }
}

// MARK: - Тесты мостов SystemHarnessDomainBridges

@Suite("SystemHarnessDomainBridges Tests")
struct SystemHarnessDomainBridgesTests {
    @Test
    func `Создаёт дефолтный манифест через расширение AgentManifestDescriptor`() {
        let rootManifest = AgentManifestDescriptor.defaultManifest(for: .defaultRoot)
        #expect(rootManifest.actorTag == .defaultRoot)
        #expect(rootManifest.name == "Coordinator")
        #expect(!rootManifest.description.isEmpty)
        #expect(!rootManifest.systemPrompt.isEmpty)
        #expect(!rootManifest.harnessCommands.isEmpty)

        let explorerID = AgentInstanceID(roleSlug: "explorer", ordinal: 1)
        let explorerManifest = AgentManifestDescriptor.defaultManifest(for: explorerID)
        #expect(explorerManifest.actorTag == explorerID)
        #expect(explorerManifest.name == "Explorer")
    }

    @Test
    func `Предоставляет дефолтную схему инструмента через AgentToolKind.defaultDefinition`() {
        let readDef = AgentToolKind.readFile.defaultDefinition
        #expect(readDef.name == AgentToolKind.readFile.rawValue)
        #expect(!readDef.description.isEmpty)

        let searchRolesDef = AgentToolKind.searchRoleBlueprints.defaultDefinition
        #expect(searchRolesDef.name == AgentToolKind.searchRoleBlueprints.rawValue)
        #expect(!searchRolesDef.description.isEmpty)

        let handoffDef = AgentToolKind.completeHandoff.defaultDefinition
        #expect(handoffDef.name == AgentToolKind.completeHandoff.rawValue)
        #expect(!handoffDef.description.isEmpty)
    }

    @Test
    func `Форматирует тултип кнопки i манифеста агента`() {
        let manifest = AgentManifestDescriptor.defaultManifest(for: .defaultRoot)
        let tooltip = manifest.formattedInfoTooltip()

        #expect(!tooltip.isEmpty)
        #expect(tooltip.contains(manifest.name))
        #expect(tooltip.contains(AgentManifestDescriptor.defaultCommandsTooltipHeader))
    }
}
