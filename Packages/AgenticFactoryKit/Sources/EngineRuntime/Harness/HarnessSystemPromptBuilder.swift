// ABOUTME: EngineRuntime/Harness/HarnessSystemPromptBuilder.swift
// ROLE: Чистый фасад формирования системного промпта агента поверх SystemHarnessPromptCompiler и SystemHarnessProviding.
// BOUNDARIES: Запрещены дублирование логики компилятора SystemHarness, прямые обращения к файловой системе и UI-зависимости.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
package import SystemHarness

/// Фасад сборки системного промпта агента на основе активных привязок харнеса и декларативного графа топологии.
package struct HarnessSystemPromptBuilder: Sendable {
    private let systemHarnessProvider: any SystemHarnessProviding
    private let compiler: SystemHarnessPromptCompiler

    package init(
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        compiler: SystemHarnessPromptCompiler = SystemHarnessPromptCompiler()
    ) {
        self.systemHarnessProvider = systemHarnessProvider
        self.compiler = compiler
    }

    /// Собирает полный `systemPrompt` и список разрешённых read-only директорий активных навыков.
    package func build(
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
