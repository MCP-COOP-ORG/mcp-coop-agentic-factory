//
//  HarnessSystemPromptBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Prompt
//  Чистый фасад формирования системного промпта агента через SystemHarnessPromptCompiler и SystemHarnessProviding (SDD AC-2, AC-4 / Facade / DIP / Sendable)
//

import Foundation

/// Результат сборки системного промпта и разрешённых read-only директорий активных навыков (`AC-2`).
nonisolated public struct HarnessSystemPromptOutput: Sendable, Equatable {
    public let systemPrompt: String
    public let allowedReadOnlySkillDirectoryPaths: [String]

    public init(
        systemPrompt: String,
        allowedReadOnlySkillDirectoryPaths: [String] = []
    ) {
        self.systemPrompt = systemPrompt
        self.allowedReadOnlySkillDirectoryPaths = allowedReadOnlySkillDirectoryPaths
    }
}

/// Чистый фасад формирования системного промпта агента на основе активных привязок `Harness` и декларативного графа топологии (`AC-2`, `AC-4`).
nonisolated public struct HarnessSystemPromptBuilder: Sendable {
    private let systemHarnessProvider: any SystemHarnessProviding
    private let compiler: SystemHarnessPromptCompiler

    public init(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        compiler: SystemHarnessPromptCompiler = SystemHarnessPromptCompiler()
    ) {
        self.systemHarnessProvider = systemHarnessProvider
        self.compiler = compiler
    }

    /// Собирает полный `systemPrompt` и список read-only папок активных скиллов на основе декларативного графа топологии (`AC-2`, `AC-4`).
    public func build(
        manifest: AgentManifestDescriptor,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        includeToolGuidelines: Bool = false,
        blueprintOverride: (any SystemHarnessBlueprintProtocol)? = nil,
        contextGraph: ContextGraphSnapshot = .empty,
        contextGraphMode: AgentContextGraphMode = .enabled,
        moduleKind: AgentModelModuleKind = .thinking,
        engineeringMode: AgentEngineeringMode = .graph,
        mcpLazyToolsXMLSection: String? = nil
    ) -> HarnessSystemPromptOutput {
        let blueprint = blueprintOverride ?? systemHarnessProvider.blueprint(for: manifest.actorTag)
        return compiler.compile(
            manifest: manifest,
            blueprint: blueprint,
            harnessProvider: systemHarnessProvider,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs,
            includeToolGuidelines: includeToolGuidelines,
            contextGraph: contextGraph,
            contextGraphMode: contextGraphMode,
            moduleKind: moduleKind,
            engineeringMode: engineeringMode,
            mcpLazyToolsXMLSection: mcpLazyToolsXMLSection
        )
    }
}
