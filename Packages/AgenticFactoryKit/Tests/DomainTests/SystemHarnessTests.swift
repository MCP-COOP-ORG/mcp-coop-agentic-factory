// ABOUTME: DomainTests/SystemHarnessTests.swift
// ROLE: Модульные тесты встроенного системного харнеса, компилятора промптов, рендерера шаблонов и бриджей.
// BOUNDARIES: Запрещены платформенные зависимости AppKit/SwiftUI, XCTest и сетевой ввод-вывод.
// CONTEXT: .context/entities/modules/mod-system-harness.md

import Foundation
import Testing
import Domain
import SystemHarness

// MARK: - Тесты загрузчика системного харнеса

@Suite("BundledSystemHarnessDatasetLoader & Resources")
struct BundledSystemHarnessDatasetLoaderTests {
    private let snapshot: SystemHarnessDatasetSnapshot

    init() throws {
        self.snapshot = try BundledSystemHarnessDatasetLoader.loadDefaultSnapshot()
    }

    @Test("Выбрасывает SystemHarnessDatasetLoaderError при пустом или повреждённом бандле")
    func throwsTypedErrorForEmptyBundle() throws {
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

    @Test("Загружает встроенный снимок с валидными базовыми промптами и инструкциями")
    func loadsValidSnapshotPrompts() {
        #expect(!snapshot.orchestratorSystemPrompt.isEmpty)
        #expect(!snapshot.subagentPromptTemplate.isEmpty)
        #expect(!snapshot.toolUseGuidelines.isEmpty)
        #expect(!snapshot.skillsIntroInstruction.isEmpty)
        #expect(!snapshot.decisionSystemPrompt.isEmpty)
        #expect(!snapshot.executionSystemPrompt.isEmpty)
    }

    @Test("Содержит декларативный отряд ролей и покрывает ключевые агенты")
    func containsDeclaredAgentSquad() {
        let squad = snapshot.squadSpecs
        #expect(!squad.isEmpty)

        let actorTags = squad.map(\.actorTag)
        #expect(actorTags.contains(.mainAgent))
        #expect(actorTags.contains(.subAgent(index: 1)))

        let mainSpec = squad.first { $0.actorTag == .mainAgent }
        #expect(mainSpec != nil)
        #expect(mainSpec?.filesystemWriteAllowed == true)
        #expect(mainSpec?.includesContextGraphIndex == true)
    }

    @Test("Содержит схемы встроенных кодинг-инструментов")
    func containsToolDefinitions() {
        let tools = snapshot.toolDefinitionsByKind
        #expect(tools[.readFile] != nil)
        #expect(tools[.writeFile] != nil)
        #expect(tools[.editFile] != nil)
        #expect(tools[.runCommand] != nil)
        #expect(tools[.queryContext] != nil)

        let readFileTool = tools[.readFile]
        #expect(readFileTool?.name == AgentToolKind.readFile.rawValue)
        #expect(!readFileTool!.properties.isEmpty)
    }

    @Test("Загружает встроенные slash-команды системы")
    func loadsBuiltInSlashCommands() {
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
    @Test("Заменяет переменные шаблона и оставляет неизменным текст без плейсхолдеров")
    func rendersCustomPlaceholders() {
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

    @Test("Рендерит плейсхолдеры внутри дескриптора инструмента и его свойств")
    func rendersToolDefinitionPlaceholders() {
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

// MARK: - Тесты провайдера и графа топологии

@Suite("DefaultSystemHarnessProvider & Graph Topology")
struct DefaultSystemHarnessProviderTests {
    private let provider = DefaultSystemHarnessProvider.shared

    @Test("Предоставляет корректный blueprint для оркестратора и саб-агента")
    func providesBlueprintForActors() {
        let mainBlueprint = provider.blueprint(for: .mainAgent)
        #expect(!mainBlueprint.promptNodes.isEmpty)
        #expect(mainBlueprint.allowedToolKinds.contains(.readFile))
        #expect(mainBlueprint.allowedToolKinds.contains(.runCommand))

        let subBlueprint = provider.blueprint(for: .subAgent(index: 1))
        #expect(!subBlueprint.promptNodes.isEmpty)
    }

    @Test("Возвращает когнитивные системные промпты для узлов [DEC] и [EXC]")
    func cognitiveNodePrompts() {
        let decPrompt = provider.cognitiveNodeSystemPrompt(for: .decision, actorTag: .mainAgent)
        let excPrompt = provider.cognitiveNodeSystemPrompt(for: .execution, actorTag: .mainAgent)

        #expect(!decPrompt.isEmpty)
        #expect(!excPrompt.isEmpty)
        #expect(decPrompt != excPrompt)
    }
}

// MARK: - Тесты компилятора системного промпта

@Suite("SystemHarnessPromptCompiler Tests")
struct SystemHarnessPromptCompilerTests {
    private let compiler = SystemHarnessPromptCompiler()
    private let provider = DefaultSystemHarnessProvider.shared

    @Test("Компилирует системный промпт оркестратора в режиме thinking")
    func compilesOrchestratorThinkingPrompt() {
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .mainAgent,
            using: provider
        )
        let blueprint = provider.blueprint(for: .mainAgent)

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

    @Test("Санитизирует инструкции контекстного графа при режиме disabled")
    func sanitizesContextGraphWhenDisabled() {
        let manifest = AgentManifestDescriptor.defaultManifest(
            for: .mainAgent,
            using: provider
        )
        let blueprint = provider.blueprint(for: .mainAgent)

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
}

// MARK: - Тесты мостов SystemHarnessDomainBridges

@Suite("SystemHarnessDomainBridges Tests")
struct SystemHarnessDomainBridgesTests {
    @Test("Создаёт дефолтный манифест через расширение AgentManifestDescriptor")
    func defaultManifestFactory() {
        let mainManifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        #expect(mainManifest.actorTag == .mainAgent)
        #expect(!mainManifest.name.isEmpty)
        #expect(!mainManifest.description.isEmpty)
        #expect(!mainManifest.systemPrompt.isEmpty)
        #expect(!mainManifest.harnessCommands.isEmpty)

        let subManifest = AgentManifestDescriptor.defaultManifest(for: .subAgent(index: 1))
        #expect(subManifest.actorTag == .subAgent(index: 1))
    }

    @Test("Предоставляет дефолтную схему инструмента через AgentToolKind.defaultDefinition")
    func toolKindDefaultDefinition() {
        let readDef = AgentToolKind.readFile.defaultDefinition
        #expect(readDef.name == AgentToolKind.readFile.rawValue)
        #expect(!readDef.description.isEmpty)

        let writeDef = AgentToolKind.writeFile.defaultDefinition
        #expect(writeDef.name == AgentToolKind.writeFile.rawValue)
        #expect(!writeDef.description.isEmpty)
    }

    @Test("Форматирует тултип кнопки i манифеста агента")
    func formatsInfoTooltip() {
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let tooltip = manifest.formattedInfoTooltip()

        #expect(!tooltip.isEmpty)
        #expect(tooltip.contains(manifest.name))
        #expect(tooltip.contains(AgentManifestDescriptor.defaultCommandsTooltipHeader))
    }
}
