//
//  BundledSystemHarnessDatasetLoader.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/DatasetLoader
//  Загрузчик встроенного датасета системного харнеса из бандла или репозитория проекта (SDD AC-1, AC-6, AC-7 / DRY / Sendable)
//

import Foundation

// MARK: - Ошибки загрузки датасета системного харнеса

/// Ошибки чтения и декодирования встроенного датасета системного харнеса (`AC-1`).
nonisolated public enum SystemHarnessDatasetLoaderError: Error, Sendable, Equatable {
    case missingResource(String)
    case invalidJSON(String)
}

// MARK: - Загрузчик встроенного датасета системного харнеса

/// Сервис загрузки и валидации неизменяемого снимка системного харнеса из файлового бандла (`AC-1`, `AC-6`, `AC-7`).
nonisolated public enum BundledSystemHarnessDatasetLoader: Sendable {
    /// Загружает снимок датасета системного харнеса из указанной директории.
    public static func loadSnapshot(fromDirectory directoryURL: URL) throws -> SystemHarnessDatasetSnapshot {
        let mdExt = SystemHarnessTokens.markdownExtension
        let orchestratorPrompt = try readText(named: SystemHarnessTokens.orchestratorPromptResourceName, ext: mdExt, in: directoryURL)
        let loopWorkflow = (try? readText(named: SystemHarnessTokens.loopWorkflowResourceName, ext: mdExt, in: directoryURL)) ?? SystemHarnessTokens.emptyString
        let graphWorkflow = (try? readText(named: SystemHarnessTokens.graphWorkflowResourceName, ext: mdExt, in: directoryURL)) ?? SystemHarnessTokens.emptyString
        let subagentPromptTemplate = try readText(named: SystemHarnessTokens.subagentPromptResourceName, ext: mdExt, in: directoryURL)
        let decisionPrompt = try readText(named: SystemHarnessTokens.decisionPromptResourceName, ext: mdExt, in: directoryURL)
        let executionPrompt = try readText(named: SystemHarnessTokens.executionPromptResourceName, ext: mdExt, in: directoryURL)
        let toolGuidelines = try readText(named: SystemHarnessTokens.toolGuidelinesResourceName, ext: mdExt, in: directoryURL)
        let graphToolGuidelines = (try? readText(named: SystemHarnessTokens.graphToolGuidelinesResourceName, ext: mdExt, in: directoryURL)) ?? toolGuidelines
        let skillsIntro = try readText(named: SystemHarnessTokens.skillsIntroResourceName, ext: mdExt, in: directoryURL)

        let catalogURL = directoryURL
            .appendingPathComponent(SystemHarnessTokens.catalogJSONResourceName)
            .appendingPathExtension(SystemHarnessTokens.jsonExtension)
        guard let catalogData = try? Data(contentsOf: catalogURL) else {
            throw SystemHarnessDatasetLoaderError.missingResource(catalogURL.lastPathComponent)
        }
        let catalog: SystemHarnessCatalogDTO
        do {
            catalog = try JSONDecoder().decode(SystemHarnessCatalogDTO.self, from: catalogData)
        } catch {
            throw SystemHarnessDatasetLoaderError.invalidJSON(error.localizedDescription)
        }

        var toolsByKind: [AgentToolKind: AgentToolDefinition] = [:]
        var cognitiveToolsByKind: [AgentCognitiveToolKind: AgentToolDefinition] = [:]
        for tool in catalog.tools {
            if let kind = AgentToolKind(rawValue: tool.name) {
                toolsByKind[kind] = SystemHarnessTemplateRenderer.renderToolDefinition(tool)
            }
            if let cognitiveKind = AgentCognitiveToolKind(rawValue: tool.name) {
                cognitiveToolsByKind[cognitiveKind] = SystemHarnessTemplateRenderer.renderToolDefinition(tool)
            }
        }

        var summariesByKind: [AgentHarnessCommandKind: String] = [:]
        for commandKind in AgentHarnessCommandKind.allCases {
            if let toolKind = AgentToolKind(rawValue: commandKind.rawValue), let toolDef = toolsByKind[toolKind] {
                summariesByKind[commandKind] = toolDef.description
            } else if let rawSummary = catalog.commands[commandKind.rawValue] {
                summariesByKind[commandKind] = SystemHarnessTemplateRenderer.render(rawSummary)
            }
        }

        var builtInSlashCommands: [SlashCommandDescriptor] = []
        var slashCommandTemplatesByKind: [BuiltInSlashCommandKind: String] = [:]
        for entry in catalog.slashCommands {
            guard let kind = BuiltInSlashCommandKind(rawValue: entry.kind) else { continue }
            let descriptor = SlashCommandDescriptor(
                id: "\(SlashCommandTokens.systemIDPrefix)\(kind.rawValue)",
                slug: kind.rawValue,
                title: entry.title,
                source: .systemHarness(kind),
                symbolName: entry.symbolName,
                summary: entry.summary,
                argumentHint: entry.argumentHint,
                executionStyle: SlashCommandExecutionStyle(rawValue: entry.executionStyle) ?? .workflowDirective,
                lifecycleMode: SlashCommandLifecycleMode(rawValue: entry.lifecycleMode) ?? .oneShot,
                blocksMutatingTools: entry.blocksMutatingTools,
                iterationMultiplier: entry.iterationMultiplier
            )
            builtInSlashCommands.append(descriptor)

            if let templateText = try? readText(named: entry.templateFileName, ext: mdExt, in: directoryURL) {
                slashCommandTemplatesByKind[kind] = SystemHarnessTemplateRenderer.render(templateText)
            }
        }

        return SystemHarnessDatasetSnapshot(
            orchestratorSystemPrompt: SystemHarnessTemplateRenderer.render(orchestratorPrompt),
            loopWorkflowPrompt: SystemHarnessTemplateRenderer.render(loopWorkflow),
            graphWorkflowPrompt: SystemHarnessTemplateRenderer.render(graphWorkflow),
            subagentPromptTemplate: SystemHarnessTemplateRenderer.render(subagentPromptTemplate),
            orchestratorDescription: SystemHarnessTemplateRenderer.render(catalog.roles.orchestratorDescription),
            subagentDescription: SystemHarnessTemplateRenderer.render(catalog.roles.subagentDescription),
            toolUseGuidelines: SystemHarnessTemplateRenderer.render(toolGuidelines),
            graphThinkingToolUseGuidelines: SystemHarnessTemplateRenderer.render(graphToolGuidelines),
            skillsIntroInstruction: SystemHarnessTemplateRenderer.render(skillsIntro),
            maxReActIterationsReachedNotice: SystemHarnessTemplateRenderer.render(catalog.notices.maxReActIterationsReached),
            toolDefinitionsByKind: toolsByKind,
            commandSummariesByKind: summariesByKind,
            decisionSystemPrompt: SystemHarnessTemplateRenderer.render(decisionPrompt),
            executionSystemPrompt: SystemHarnessTemplateRenderer.render(executionPrompt),
            cognitiveToolDefinitionsByKind: cognitiveToolsByKind,
            builtInSlashCommands: builtInSlashCommands,
            slashCommandTemplatesByKind: slashCommandTemplatesByKind
        )
    }

    /// Загружает дефолтный снимок харнеса: сначала ищет в бандле, затем переходит на fallback относительно `#filePath`.
    public static func loadDefaultSnapshot(from bundle: Bundle = .main) -> SystemHarnessDatasetSnapshot {
        var candidateURLs: [URL] = []
        if let bundleDataset = bundle.url(forResource: SystemHarnessTokens.datasetSubdirectoryName, withExtension: nil) {
            candidateURLs.append(bundleDataset)
        }
        if let resourceURL = bundle.resourceURL {
            candidateURLs.append(resourceURL.appendingPathComponent(SystemHarnessTokens.datasetSubdirectoryName, isDirectory: true))
            candidateURLs.append(resourceURL)
        }

        let sourceFallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(SystemHarnessTokens.datasetSubdirectoryName, isDirectory: true)
        candidateURLs.append(sourceFallback)

        for directoryURL in candidateURLs {
            if let snapshot = try? loadSnapshot(fromDirectory: directoryURL) {
                return snapshot
            }
        }

        fatalError("\(SystemHarnessTokens.fatalBundleLoadPrefix)\(candidateURLs.map(\.path))")
    }

    private static func readText(named: String, ext: String, in directoryURL: URL) throws -> String {
        let fileURL = directoryURL
            .appendingPathComponent(named)
            .appendingPathExtension(ext)
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else {
            throw SystemHarnessDatasetLoaderError.missingResource(fileURL.lastPathComponent)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
