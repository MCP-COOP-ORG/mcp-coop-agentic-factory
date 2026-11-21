// ABOUTME: SystemHarness/Loader/BundledSystemHarnessDatasetLoader.swift
// ROLE: Загрузчик встроенного датасета системного харнеса из Bundle.module или файловой системы.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, обращения к Bundle.main и AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

package import Domain
package import Foundation

/// Сервис загрузки и валидации неизменяемого снимка системного харнеса из бандла модуля.
package enum BundledSystemHarnessDatasetLoader: Sendable {
    /// Загружает снимок датасета системного харнеса из указанной директории.
    package static func loadSnapshot(fromDirectory directoryURL: URL) throws(SystemHarnessDatasetLoaderError)
        -> SystemHarnessDatasetSnapshot {
        let mdExt = SystemHarnessTokens.markdownExtension
        let orchestratorPrompt = try readText(
            named: SystemHarnessTokens.orchestratorPromptResourceName,
            ext: mdExt,
            in: directoryURL
        )
        let loopWorkflow = (try? readText(
            named: SystemHarnessTokens.loopWorkflowResourceName,
            ext: mdExt,
            in: directoryURL
        )) ?? SystemHarnessTokens.emptyString
        let graphWorkflow = (try? readText(
            named: SystemHarnessTokens.graphWorkflowResourceName,
            ext: mdExt,
            in: directoryURL
        )) ?? SystemHarnessTokens.emptyString
        let subagentPromptTemplate = try readText(
            named: SystemHarnessTokens.subagentPromptResourceName,
            ext: mdExt,
            in: directoryURL
        )
        let decisionPrompt = try readText(
            named: SystemHarnessTokens.decisionPromptResourceName,
            ext: mdExt,
            in: directoryURL
        )
        let executionPrompt = try readText(
            named: SystemHarnessTokens.executionPromptResourceName,
            ext: mdExt,
            in: directoryURL
        )
        let toolGuidelines = try readText(
            named: SystemHarnessTokens.toolGuidelinesResourceName,
            ext: mdExt,
            in: directoryURL
        )
        let graphToolGuidelines = (try? readText(
            named: SystemHarnessTokens.graphToolGuidelinesResourceName,
            ext: mdExt,
            in: directoryURL
        )) ?? toolGuidelines
        let skillsIntro = try readText(named: SystemHarnessTokens.skillsIntroResourceName, ext: mdExt, in: directoryURL)

        let catalogURL = directoryURL
            .appendingPathComponent(SystemHarnessTokens.catalogJSONResourceName)
            .appendingPathExtension(SystemHarnessTokens.jsonExtension)
        guard let catalogData = try? Data(contentsOf: catalogURL) else {
            throw .missingResource(catalogURL.lastPathComponent)
        }
        let catalog: SystemHarnessCatalogDTO
        do {
            catalog = try JSONDecoder().decode(SystemHarnessCatalogDTO.self, from: catalogData)
        } catch {
            throw .invalidJSON(error.localizedDescription)
        }

        let (squadSpecs, rolePromptsByTemplateName) = try decodeAgentSquad(
            from: catalog.agentSquad,
            directoryURL: directoryURL,
            markdownExtension: mdExt
        )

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
            squadSpecs: squadSpecs,
            rolePromptsByTemplateName: rolePromptsByTemplateName,
            toolUseGuidelines: SystemHarnessTemplateRenderer.render(toolGuidelines),
            graphThinkingToolUseGuidelines: SystemHarnessTemplateRenderer.render(graphToolGuidelines),
            skillsIntroInstruction: SystemHarnessTemplateRenderer.render(skillsIntro),
            maxReActIterationsReachedNotice: SystemHarnessTemplateRenderer
                .render(catalog.notices.maxReActIterationsReached),
            toolDefinitionsByKind: toolsByKind,
            commandSummariesByKind: summariesByKind,
            decisionSystemPrompt: SystemHarnessTemplateRenderer.render(decisionPrompt),
            executionSystemPrompt: SystemHarnessTemplateRenderer.render(executionPrompt),
            cognitiveToolDefinitionsByKind: cognitiveToolsByKind,
            builtInSlashCommands: builtInSlashCommands,
            slashCommandTemplatesByKind: slashCommandTemplatesByKind
        )
    }

    /// Загружает дефолтный снимок харнеса из `Bundle.module` с поддержкой инъекции бандла для тестов.
    package static func loadDefaultSnapshot(
        from bundle: Bundle = .module,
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
            guard let actorTag = AgentActorTag.parse(code: entry.actorCode) else {
                throw .invalidJSON(entry.actorCode)
            }
            let allowedTools = entry.allowedTools.compactMap(AgentToolKind.init(rawValue:))
            let enabledCommands: [AgentHarnessCommandKind] = if let rawCommands = entry.enabledCommands {
                rawCommands.compactMap(AgentHarnessCommandKind.init(rawValue:))
            } else {
                entry.allowedTools.compactMap(AgentHarnessCommandKind.init(rawValue:))
            }
            let mcpPolicy = SubagentMCPAccessPolicy(rawValue: entry.mcpAccessPolicy) ?? .readOnly
            let renderedDescription = SystemHarnessTemplateRenderer.render(entry.description)
            let resolvedID = entry.id?.trimmedNonEmpty
                ?? "\(SubagentOrchestrationTokens.roleIDPrefix)\(entry.roleSlug)"

            let spec = SystemHarnessAgentRoleSpec(
                id: resolvedID,
                actorTag: actorTag,
                roleSlug: entry.roleSlug,
                displayName: entry.displayName,
                indentationLevel: entry.indentationLevel,
                description: renderedDescription,
                promptTemplateName: entry.promptTemplateName,
                allowedToolKinds: allowedTools,
                enabledCommandKinds: enabledCommands,
                mcpAccessPolicy: mcpPolicy,
                filesystemWriteAllowed: entry.filesystemWriteAllowed,
                includesContextGraphIndex: entry.includesContextGraphIndex,
                maxContextGraphDepth: entry.maxContextGraphDepth,
                maxReActIterations: entry.maxReActIterations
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
