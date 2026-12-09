// ABOUTME: SystemHarness/Loader/BundledSystemHarnessDatasetLoader.swift
// ROLE: Загрузчик встроенного датасета системного харнеса из Bundle.module или каталога файловой системы.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, обращения к Bundle.main и AppStrings.
// CONTEXT: Декодирует JSON-каталог и Markdown-шаблоны в SystemHarnessDatasetSnapshot для DefaultSystemHarnessProvider.

package import Domain
package import Foundation

/// Сервис загрузки и валидации неизменяемого снимка системного харнеса из бандла модуля.
package enum BundledSystemHarnessDatasetLoader: Sendable {
    /// Загружает снимок датасета системного харнеса из указанной директории.
    package static func loadSnapshot(fromDirectory directoryURL: URL) throws(SystemHarnessDatasetLoaderError)
        -> SystemHarnessDatasetSnapshot {
        let mdExt = SystemHarnessTokens.markdownExtension
        let prompts = try readPromptTemplates(in: directoryURL, markdownExtension: mdExt)
        let catalog = try loadCatalogDTO(in: directoryURL)
        let (squadSpecs, rolePromptsByTemplateName) = try decodeAgentSquad(
            from: catalog.agentSquad,
            directoryURL: directoryURL,
            markdownExtension: mdExt
        )
        let (toolsByKind, cognitiveToolsByKind, summariesByKind) = buildToolsAndCommands(from: catalog)
        let (builtInSlashCommands, slashCommandTemplatesByKind) = buildBuiltInSlashCommands(
            from: catalog.slashCommands,
            directoryURL: directoryURL,
            markdownExtension: mdExt
        )

        return SystemHarnessDatasetSnapshot(
            sessionPreset: catalog.sessionPreset,
            orchestratorSystemPrompt: SystemHarnessTemplateRenderer.render(prompts.orchestrator),
            loopWorkflowPrompt: SystemHarnessTemplateRenderer.render(prompts.loopWorkflow),
            graphWorkflowPrompt: SystemHarnessTemplateRenderer.render(prompts.graphWorkflow),
            subagentPromptTemplate: SystemHarnessTemplateRenderer.render(prompts.subagentTemplate),
            orchestratorDescription: SystemHarnessTemplateRenderer.render(catalog.roles.coordinatorDescription),
            subagentDescription: SystemHarnessTemplateRenderer.render(catalog.roles.subagentDescription),
            squadSpecs: squadSpecs,
            rolePromptsByTemplateName: rolePromptsByTemplateName,
            toolUseGuidelines: SystemHarnessTemplateRenderer.render(prompts.toolGuidelines),
            graphThinkingToolUseGuidelines: SystemHarnessTemplateRenderer.render(prompts.graphToolGuidelines),
            skillsIntroInstruction: SystemHarnessTemplateRenderer.render(prompts.skillsIntro),
            maxReActIterationsReachedNotice: SystemHarnessTemplateRenderer
                .render(catalog.notices.maxReActIterationsReached),
            toolDefinitionsByKind: toolsByKind,
            commandSummariesByKind: summariesByKind,
            decisionSystemPrompt: SystemHarnessTemplateRenderer.render(prompts.decision),
            executionSystemPrompt: SystemHarnessTemplateRenderer.render(prompts.execution),
            cognitiveToolDefinitionsByKind: cognitiveToolsByKind,
            builtInSlashCommands: builtInSlashCommands,
            slashCommandTemplatesByKind: slashCommandTemplatesByKind
        )
    }

    private struct PromptTemplates {
        let orchestrator: String
        let loopWorkflow: String
        let graphWorkflow: String
        let subagentTemplate: String
        let decision: String
        let execution: String
        let toolGuidelines: String
        let graphToolGuidelines: String
        let skillsIntro: String
    }

    private static func readPromptTemplates(
        in directoryURL: URL,
        markdownExtension mdExt: String
    ) throws(SystemHarnessDatasetLoaderError) -> PromptTemplates {
        let toolGuidelines = try readText(
            named: SystemHarnessTokens.toolGuidelinesResourceName,
            ext: mdExt,
            in: directoryURL
        )
        return try PromptTemplates(
            orchestrator: readText(
                named: SystemHarnessTokens.coordinatorPromptResourceName,
                ext: mdExt,
                in: directoryURL
            ),
            loopWorkflow: readOptionalText(
                named: SystemHarnessTokens.loopWorkflowResourceName,
                ext: mdExt,
                in: directoryURL
            ) ?? SystemHarnessTokens.emptyString,
            graphWorkflow: readOptionalText(
                named: SystemHarnessTokens.graphWorkflowResourceName,
                ext: mdExt,
                in: directoryURL
            ) ?? SystemHarnessTokens.emptyString,
            subagentTemplate: readText(
                named: SystemHarnessTokens.subagentPromptResourceName,
                ext: mdExt,
                in: directoryURL
            ),
            decision: readText(
                named: SystemHarnessTokens.decisionPromptResourceName,
                ext: mdExt,
                in: directoryURL
            ),
            execution: readText(
                named: SystemHarnessTokens.executionPromptResourceName,
                ext: mdExt,
                in: directoryURL
            ),
            toolGuidelines: toolGuidelines,
            graphToolGuidelines: readOptionalText(
                named: SystemHarnessTokens.graphToolGuidelinesResourceName,
                ext: mdExt,
                in: directoryURL
            ) ?? toolGuidelines,
            skillsIntro: readText(
                named: SystemHarnessTokens.skillsIntroResourceName,
                ext: mdExt,
                in: directoryURL
            )
        )
    }

    private static func readOptionalText(named name: String, ext: String, in directoryURL: URL) -> String? {
        try? readText(named: name, ext: ext, in: directoryURL)
    }

    private static func loadCatalogDTO(in directoryURL: URL) throws(SystemHarnessDatasetLoaderError)
        -> SystemHarnessCatalogDTO {
        let catalogURL = directoryURL
            .appendingPathComponent(SystemHarnessTokens.catalogJSONResourceName)
            .appendingPathExtension(SystemHarnessTokens.jsonExtension)
        guard let catalogData = try? Data(contentsOf: catalogURL) else {
            throw .missingResource(catalogURL.lastPathComponent)
        }
        do {
            return try JSONDecoder().decode(SystemHarnessCatalogDTO.self, from: catalogData)
        } catch {
            throw .invalidJSON(error.localizedDescription)
        }
    }

    private static func buildToolsAndCommands(
        from catalog: SystemHarnessCatalogDTO
    ) -> (
        tools: [AgentToolKind: AgentToolDefinition],
        cognitiveTools: [AgentCognitiveToolKind: AgentToolDefinition],
        summaries: [AgentHarnessCommandKind: String]
    ) {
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
        return (toolsByKind, cognitiveToolsByKind, summariesByKind)
    }

    private static func buildBuiltInSlashCommands(
        from entries: [SystemHarnessCatalogDTO.SlashCommandEntryDTO],
        directoryURL: URL,
        markdownExtension: String
    ) -> (
        commands: [SlashCommandDescriptor],
        templates: [BuiltInSlashCommandKind: String]
    ) {
        var builtInSlashCommands: [SlashCommandDescriptor] = []
        var slashCommandTemplatesByKind: [BuiltInSlashCommandKind: String] = [:]
        for entry in entries {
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

            if let templateText = readOptionalText(
                named: entry.templateFileName,
                ext: markdownExtension,
                in: directoryURL
            ) {
                slashCommandTemplatesByKind[kind] = SystemHarnessTemplateRenderer.render(templateText)
            }
        }
        return (builtInSlashCommands, slashCommandTemplatesByKind)
    }

    /// Загружает дефолтный снимок харнеса из `Bundle.module` с поддержкой инъекции бандла для тестов.
    package static func loadDefaultSnapshot(
        from bundle: Bundle = .module,
        // swiftlint:disable:next discouraged_optional_boolean
        allowSourceFallback: Bool? = nil
    ) throws(SystemHarnessDatasetLoaderError) -> SystemHarnessDatasetSnapshot {
        var candidateURLs: [URL] = []
        if let catalogURL = bundle.url(
            forResource: SystemHarnessTokens.catalogJSONResourceName,
            withExtension: SystemHarnessTokens.jsonExtension
        ) {
            candidateURLs.append(catalogURL.deletingLastPathComponent())
        }
        if let bundleDataset = bundle
            .url(forResource: SystemHarnessTokens.datasetSubdirectoryName, withExtension: nil) {
            candidateURLs.append(bundleDataset)
        }
        if let resourceURL = bundle.resourceURL {
            candidateURLs.append(resourceURL.appendingPathComponent(
                SystemHarnessTokens.datasetSubdirectoryName,
                isDirectory: true
            ))
            candidateURLs.append(resourceURL)
        }

        let shouldUseSourceFallback = allowSourceFallback ?? (bundle == .module)
        if shouldUseSourceFallback {
            let sourceFallback = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources", isDirectory: true)
                .appendingPathComponent(SystemHarnessTokens.datasetSubdirectoryName, isDirectory: true)
            candidateURLs.append(sourceFallback)
        }

        var lastError: SystemHarnessDatasetLoaderError?
        for directoryURL in candidateURLs {
            do {
                return try loadSnapshot(fromDirectory: directoryURL)
            } catch {
                lastError = error
            }
        }

        throw lastError ?? .missingResource(SystemHarnessTokens.datasetSubdirectoryName)
    }

    /// Декодирует декларативный массив `agentSquad` и загружает промпт каждой роли.
    private static func decodeAgentSquad(
        from entries: [SystemHarnessSquadMemberDTO],
        directoryURL: URL,
        markdownExtension: String
    ) throws(SystemHarnessDatasetLoaderError) -> ([SystemHarnessAgentRoleSpec], [String: String]) {
        var specs: [SystemHarnessAgentRoleSpec] = []
        var promptsByTemplate: [String: String] = [:]

        for entry in entries {
            guard let department = AgentDepartmentKind(rawValue: entry.department) else {
                throw .invalidJSON(entry.department)
            }
            let allowedTools = entry.allowedTools.compactMap(AgentToolKind.init(rawValue:))
            let enabledCommands: [AgentHarnessCommandKind] = if let rawCommands = entry.enabledCommands {
                rawCommands.compactMap(AgentHarnessCommandKind.init(rawValue:))
            } else {
                entry.allowedTools.compactMap(AgentHarnessCommandKind.init(rawValue:))
            }
            let mcpPolicy = SubagentMCPAccessPolicy(rawValue: entry.mcpAccessPolicy) ?? .readOnly
            let renderedSummary = SystemHarnessTemplateRenderer.render(entry.summary)
            let resolvedID = entry.id?.trimmedNonEmpty
                ?? "\(SubagentOrchestrationTokens.roleIDPrefix)\(entry.roleSlug)"
            let resolvedWorkflowID = entry.workflowID?.trimmedNonEmpty
                .flatMap(AgentWorkflowID.init(rawValue:))

            let spec = SystemHarnessAgentRoleSpec(
                id: resolvedID,
                roleSlug: entry.roleSlug,
                displayName: entry.displayName,
                department: department,
                summary: renderedSummary,
                promptTemplateName: entry.promptTemplateName,
                allowedToolKinds: allowedTools,
                enabledCommandKinds: enabledCommands,
                mcpAccessPolicy: mcpPolicy,
                filesystemWriteAllowed: entry.filesystemWriteAllowed,
                includesContextGraphIndex: entry.includesContextGraphIndex,
                maxContextGraphDepth: entry.maxContextGraphDepth,
                maxReActIterations: entry.maxReActIterations,
                parentRoleSlug: entry.parentRoleSlug?.trimmedNonEmpty,
                workflowID: resolvedWorkflowID
            )
            specs.append(spec)

            if promptsByTemplate[entry.promptTemplateName] == nil {
                let rawTemplate = try readText(
                    named: entry.promptTemplateName,
                    ext: markdownExtension,
                    in: directoryURL
                )
                promptsByTemplate[entry.promptTemplateName] = SystemHarnessTemplateRenderer.render(rawTemplate)
            }
        }

        return (specs, promptsByTemplate)
    }

    private static func readText(
        named: String,
        ext: String,
        in directoryURL: URL
    ) throws(SystemHarnessDatasetLoaderError) -> String {
        let fileURL = directoryURL
            .appendingPathComponent(named)
            .appendingPathExtension(ext)
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else {
            throw .missingResource(fileURL.lastPathComponent)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
