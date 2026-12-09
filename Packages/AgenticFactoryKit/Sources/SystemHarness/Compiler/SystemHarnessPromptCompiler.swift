// ABOUTME: SystemHarness/Compiler/SystemHarnessPromptCompiler.swift
// ROLE: Декларативный компилятор системного промпта агента по узлам графа топологии и разрешённым директориям навыков.
// BOUNDARIES: nonisolated; запрещены платформенные UI-фреймворки, файловый I/O и обращение к AppStrings.
// CONTEXT: Собирает финальный HarnessSystemPromptOutput из DeclarativeAgentHarnessGraph и SystemHarnessTemplateRenderer для EngineRuntime.

package import Domain
import Foundation

// MARK: - Результат сборки системного промпта

/// Результат сборки системного промпта и разрешённых read-only директорий активных навыков.
package struct HarnessSystemPromptOutput: Sendable, Equatable {
    package let systemPrompt: String
    package let allowedReadOnlySkillDirectoryPaths: [String]

    package init(
        systemPrompt: String,
        allowedReadOnlySkillDirectoryPaths: [String] = []
    ) {
        self.systemPrompt = systemPrompt
        self.allowedReadOnlySkillDirectoryPaths = allowedReadOnlySkillDirectoryPaths
    }
}

// MARK: - Компилятор системного промпта

/// Чистый компилятор системного промпта агента на основе декларативного графа топологии.
package struct SystemHarnessPromptCompiler: Sendable {
    package init() {}

    package func compile(
        manifest: AgentManifestDescriptor,
        blueprint: any SystemHarnessBlueprintProtocol,
        harnessProvider: any SystemHarnessProviding,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        includeToolGuidelines: Bool = false,
        contextGraph: ContextGraphSnapshot = .empty,
        contextGraphMode: AgentContextGraphMode = .enabled,
        moduleKind: AgentModelModuleKind = .thinking,
        engineeringMode: AgentEngineeringMode = .graph,
        mcpLazyToolsXMLSection: String? = nil,
        activeWorkflowPhase: WorkflowPhaseSpec? = nil
    ) -> HarnessSystemPromptOutput {
        var sections: [String] = []
        var allowedSkillDirectories: [String] = []

        for node in blueprint.promptNodes {
            switch node {
            case .agentIdentityPrompt:
                sections.append(contentsOf: buildAgentIdentitySections(
                    manifest: manifest,
                    harnessProvider: harnessProvider,
                    contextGraphMode: contextGraphMode,
                    moduleKind: moduleKind,
                    engineeringMode: engineeringMode
                ))

            case .projectAndGlobalRules:
                if let rulesSection = buildRulesSection(
                    from: harnessCatalog.rules,
                    disabledHarnessIDs: disabledHarnessIDs
                ) {
                    sections.append(rulesSection)
                }

            case .progressiveSkillsCatalog:
                guard moduleKind != .decision else { break }
                appendProgressiveSkillsSections(
                    harnessCatalog: harnessCatalog,
                    disabledHarnessIDs: disabledHarnessIDs,
                    introInstruction: harnessProvider.skillsCatalogIntroInstruction,
                    mcpLazyToolsXMLSection: mcpLazyToolsXMLSection,
                    sections: &sections,
                    allowedSkillDirectories: &allowedSkillDirectories
                )

            case .projectContextGraphIndex:
                if contextGraphMode.isEnabled,
                   let contextGraphSection = buildContextGraphSection(from: contextGraph) {
                    sections.append(contextGraphSection)
                }

            case let .toolUseGuidelines(onlyWhenToolsActive):
                if let guidelinesSection = buildToolGuidelinesSection(
                    onlyWhenToolsActive: onlyWhenToolsActive,
                    includeToolGuidelines: includeToolGuidelines,
                    harnessProvider: harnessProvider,
                    engineeringMode: engineeringMode,
                    moduleKind: moduleKind,
                    contextGraphMode: contextGraphMode
                ) {
                    sections.append(guidelinesSection)
                }
            }
        }

        if let activeWorkflowPhase, moduleKind == .thinking {
            sections.append(buildActiveWorkflowPhaseSection(activeWorkflowPhase))
        }

        return HarnessSystemPromptOutput(
            systemPrompt: sections.joined(separator: SystemHarnessTokens.sectionSeparator),
            allowedReadOnlySkillDirectoryPaths: allowedSkillDirectories
        )
    }

    private func buildActiveWorkflowPhaseSection(_ phase: WorkflowPhaseSpec) -> String {
        let allowedTools = phase.allowedToolKinds.map(\.rawValue).joined(separator: SystemHarnessTokens.commaSeparator)
        return [
            SystemHarnessTokens.activeWorkflowPhaseOpenTag,
            "phase_id: \(phase.id.rawValue)",
            "title: \(phase.title)",
            "transition: \(phase.transition.rawValue)",
            "allowed_tools: \(allowedTools)",
            "max_steps: \(phase.maxSteps)",
            SystemHarnessTokens.activeWorkflowPhaseCloseTag
        ].joined(separator: SystemHarnessTokens.lineSeparator)
    }

    private func buildAgentIdentitySections(
        manifest: AgentManifestDescriptor,
        harnessProvider: any SystemHarnessProviding,
        contextGraphMode: AgentContextGraphMode,
        moduleKind: AgentModelModuleKind,
        engineeringMode: AgentEngineeringMode
    ) -> [String] {
        var result: [String] = []
        let rawBasePrompt: String? = if !manifest.actorTag.isDefaultRoot {
            manifest.systemPrompt.trimmedNonEmpty
        } else {
            switch moduleKind {
            case .thinking:
                manifest.systemPrompt.trimmedNonEmpty
            case .decision:
                harnessProvider.cognitiveNodeSystemPrompt(for: .decision, actorTag: manifest.actorTag)
                    .trimmedNonEmpty
            case .execution:
                harnessProvider.cognitiveNodeSystemPrompt(for: .execution, actorTag: manifest.actorTag)
                    .trimmedNonEmpty
            }
        }
        let basePrompt = rawBasePrompt.map { sanitizeContextGraphInstructions($0, mode: contextGraphMode) }?
            .trimmedNonEmpty
        if let basePrompt {
            result.append(basePrompt)
        }
        if let rawWorkflowPrompt = harnessProvider.workflowInstructions(
            for: engineeringMode,
            module: moduleKind,
            actorTag: manifest.actorTag
        ).trimmedNonEmpty {
            let workflowPrompt = sanitizeContextGraphInstructions(rawWorkflowPrompt, mode: contextGraphMode)
                .trimmedNonEmpty
            if let workflowPrompt, !(basePrompt?.contains(workflowPrompt) ?? false) {
                result.append(workflowPrompt)
            }
        }
        return result
    }

    private func appendProgressiveSkillsSections(
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        introInstruction: String,
        mcpLazyToolsXMLSection: String?,
        sections: inout [String],
        allowedSkillDirectories: inout [String]
    ) {
        let skillsResult = buildSkillsSection(
            from: harnessCatalog.skills,
            disabledHarnessIDs: disabledHarnessIDs,
            introInstruction: introInstruction
        )
        if let xmlSection = skillsResult.xmlSection {
            sections.append(xmlSection)
        }
        for dir in skillsResult.allowedDirectories where !allowedSkillDirectories.contains(dir) {
            allowedSkillDirectories.append(dir)
        }
        if let mcpXML = mcpLazyToolsXMLSection?.trimmedNonEmpty {
            sections.append(mcpXML)
        }
    }

    private func buildToolGuidelinesSection(
        onlyWhenToolsActive: Bool,
        includeToolGuidelines: Bool,
        harnessProvider: any SystemHarnessProviding,
        engineeringMode: AgentEngineeringMode,
        moduleKind: AgentModelModuleKind,
        contextGraphMode: AgentContextGraphMode
    ) -> String? {
        guard moduleKind != .decision else { return nil }
        let shouldInclude = (moduleKind == .execution) || !onlyWhenToolsActive || includeToolGuidelines
        let rawGuidelinesText = harnessProvider.toolUseGuidelines(
            for: engineeringMode,
            module: moduleKind
        )
        let guidelinesText = sanitizeContextGraphInstructions(rawGuidelinesText, mode: contextGraphMode)
        guard shouldInclude, let clean = guidelinesText.trimmedNonEmpty else {
            return nil
        }
        return [
            AgentToolTokens.toolGuidelinesOpenTag,
            clean,
            AgentToolTokens.toolGuidelinesCloseTag
        ].joined(separator: SystemHarnessTokens.lineSeparator)
    }

    private func buildRulesSection(from rules: [HarnessEntityDescriptor], disabledHarnessIDs: Set<String>) -> String? {
        let activeRules = rules.filter { !disabledHarnessIDs.contains($0.id) }
        guard !activeRules.isEmpty else { return nil }

        var seenPaths: Set<String> = []
        var ruleBlocks: [String] = []
        for rule in activeRules where seenPaths.insert(rule.canonicalFilePath).inserted {
            let fileURL = URL(fileURLWithPath: rule.canonicalFilePath)
            guard let rawText = try? String(contentsOf: fileURL, encoding: .utf8),
                  let cleanText = rawText.trimmedNonEmpty else { continue }
            let header = "\(SystemHarnessTokens.ruleBlockHeaderPrefix)\(rule.title)\(SystemHarnessTokens.ruleSourcePrefix)\(rule.sourceDisplayPath)\(SystemHarnessTokens.ruleSourceSuffix)"
            ruleBlocks.append("\(header)\(SystemHarnessTokens.lineSeparator)\(cleanText)")
        }

        guard !ruleBlocks.isEmpty else { return nil }
        return [
            AgentToolTokens.rulesSectionOpenTag,
            ruleBlocks.joined(separator: SystemHarnessTokens.sectionSeparator),
            AgentToolTokens.rulesSectionCloseTag
        ].joined(separator: SystemHarnessTokens.lineSeparator)
    }

    private func buildSkillsSection(
        from skills: [HarnessEntityDescriptor],
        disabledHarnessIDs: Set<String>,
        introInstruction: String
    ) -> (xmlSection: String?, allowedDirectories: [String]) {
        let activeSkills = skills.filter { !disabledHarnessIDs.contains($0.id) }
        guard !activeSkills.isEmpty else { return (nil, []) }

        var allowedDirs: [String] = []
        var seenDirs: Set<String> = []

        for skill in activeSkills {
            let dir = URL(fileURLWithPath: skill.canonicalFilePath).deletingLastPathComponent()
                .resolvingSymlinksInPath().path
            if seenDirs.insert(dir).inserted {
                allowedDirs.append(dir)
            }
        }

        let modelInvocableSkills = activeSkills.filter { !$0.resolvedSkillInvocationPolicy.isModelInvocationDisabled }
        guard !modelInvocableSkills.isEmpty else {
            return (nil, allowedDirs)
        }

        var lines: [String] = [AgentToolTokens.availableSkillsOpenTag, introInstruction]

        for skill in modelInvocableSkills {
            let desc = if case let .skill(description, _, _, _, _) = skill.payload,
                          !description.isEmpty {
                description
            } else {
                skill.title
            }
            lines.append(contentsOf: [
                AgentToolTokens.skillItemOpenTag,
                "\(AgentToolTokens.skillNameOpenTag)\(HarnessTokens.escapeXML(skill.title))\(AgentToolTokens.skillNameCloseTag)",
                "\(AgentToolTokens.skillDescriptionOpenTag)\(HarnessTokens.escapeXML(desc))\(AgentToolTokens.skillDescriptionCloseTag)",
                "\(AgentToolTokens.skillLocationOpenTag)\(HarnessTokens.escapeXML(skill.canonicalFilePath))\(AgentToolTokens.skillLocationCloseTag)",
                AgentToolTokens.skillItemCloseTag
            ])
        }

        lines.append(AgentToolTokens.availableSkillsCloseTag)
        return (lines.joined(separator: AgentToolTokens.newlineString), allowedDirs)
    }

    private func buildContextGraphSection(from snapshot: ContextGraphSnapshot) -> String? {
        guard !snapshot.isEmpty else { return nil }
        return snapshot.systemPromptIndexXMLBlock(tocInstruction: SystemHarnessTokens.contextIndexTOCInstruction)
    }

    /// Удаляет директивы вызова `query_context`, если граф контекста отключён.
    private func sanitizeContextGraphInstructions(_ text: String, mode: AgentContextGraphMode) -> String {
        guard !mode.isEnabled else { return text }
        return text
            .components(separatedBy: SystemHarnessTokens.lineSeparator)
            .filter { line in
                !line.contains(AgentToolTokens.queryContextToolName) &&
                    !line.contains(AgentToolTokens.contextGraphIndexOpenTag)
            }
            .joined(separator: SystemHarnessTokens.lineSeparator)
    }
}
