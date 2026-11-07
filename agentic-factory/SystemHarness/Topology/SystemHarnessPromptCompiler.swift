//
//  SystemHarnessPromptCompiler.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Декларативный компилятор системного промпта агента по узлам графа топологии (SDD AC-4, AC-5 / Single Responsibility / Zero Magic)
//

import Foundation

/// Чистый компилятор системного промпта агента на основе декларативного графа топологии (`AC-4`).
/// Обходит цепочку узлов `blueprint.promptNodes`, собирая активные правила, каталог навыков и гайдлайны инструментов.
nonisolated public struct SystemHarnessPromptCompiler: Sendable {
    public init() {}

    /// Компилирует итоговый системный промпт и список разрешённых read-only директорий активных навыков.
    public func compile(
        manifest: AgentManifestDescriptor,
        blueprint: any SystemHarnessBlueprintProtocol,
        harnessProvider: any SystemHarnessProviding,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        includeToolGuidelines: Bool = false,
        contextGraph: ContextGraphSnapshot = .empty
    ) -> HarnessSystemPromptOutput {
        var sections: [String] = []
        var allowedSkillDirectories: [String] = []

        for node in blueprint.promptNodes {
            switch node {
            case .agentIdentityPrompt:
                if let basePrompt = manifest.systemPrompt.trimmedNonEmpty { sections.append(basePrompt) }

            case .projectAndGlobalRules:
                if let rulesSection = buildRulesSection(from: harnessCatalog.rules, disabledHarnessIDs: disabledHarnessIDs) {
                    sections.append(rulesSection)
                }

            case .progressiveSkillsCatalog:
                let skillsResult = buildSkillsSection(
                    from: harnessCatalog.skills,
                    disabledHarnessIDs: disabledHarnessIDs,
                    introInstruction: harnessProvider.skillsCatalogIntroInstruction
                )
                if let xmlSection = skillsResult.xmlSection { sections.append(xmlSection) }
                for dir in skillsResult.allowedDirectories where !allowedSkillDirectories.contains(dir) {
                    allowedSkillDirectories.append(dir)
                }

            case .projectContextGraphIndex:
                if let contextGraphSection = buildContextGraphSection(from: contextGraph) {
                    sections.append(contextGraphSection)
                }

            case let .toolUseGuidelines(onlyWhenToolsActive):
                if (!onlyWhenToolsActive || includeToolGuidelines),
                   let clean = harnessProvider.toolUseGuidelinesText.trimmedNonEmpty {
                    sections.append([
                        AgentToolTokens.toolGuidelinesOpenTag,
                        clean,
                        AgentToolTokens.toolGuidelinesCloseTag
                    ].joined(separator: SystemHarnessTokens.lineSeparator))
                }
            }
        }

        return HarnessSystemPromptOutput(
            systemPrompt: sections.joined(separator: SystemHarnessTokens.sectionSeparator),
            allowedReadOnlySkillDirectoryPaths: allowedSkillDirectories
        )
    }

    // MARK: - Секция активных правил (<project_and_global_rules>)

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

    // MARK: - Секция каталога навыков (<available_skills> Progressive Disclosure)

    private func buildSkillsSection(
        from skills: [HarnessEntityDescriptor],
        disabledHarnessIDs: Set<String>,
        introInstruction: String
    ) -> (xmlSection: String?, allowedDirectories: [String]) {
        let activeSkills = skills.filter { !disabledHarnessIDs.contains($0.id) }
        guard !activeSkills.isEmpty else { return (nil, []) }

        var lines: [String] = [AgentToolTokens.availableSkillsOpenTag, introInstruction]
        var allowedDirs: [String] = []
        var seenDirs: Set<String> = []

        for skill in activeSkills {
            let desc = if case let .skill(description, _, _, _, _) = skill.payload, !description.isEmpty { description } else { skill.title }
            lines.append(contentsOf: [
                AgentToolTokens.skillItemOpenTag,
                "\(AgentToolTokens.skillNameOpenTag)\(escapeXML(skill.title))\(AgentToolTokens.skillNameCloseTag)",
                "\(AgentToolTokens.skillDescriptionOpenTag)\(escapeXML(desc))\(AgentToolTokens.skillDescriptionCloseTag)",
                "\(AgentToolTokens.skillLocationOpenTag)\(escapeXML(skill.canonicalFilePath))\(AgentToolTokens.skillLocationCloseTag)",
                AgentToolTokens.skillItemCloseTag
            ])

            let dir = URL(fileURLWithPath: skill.canonicalFilePath).deletingLastPathComponent().resolvingSymlinksInPath().path
            if seenDirs.insert(dir).inserted { allowedDirs.append(dir) }
        }

        lines.append(AgentToolTokens.availableSkillsCloseTag)
        return (lines.joined(separator: AgentToolTokens.newlineString), allowedDirs)
    }

    // MARK: - Секция индекса графа контекста (<context_graph_index>)

    nonisolated private enum ContextIndexTokens: Sendable {
        static let statusError = "ERROR"
        static let statusWarning = "WARN"
        static let statusOK = "OK"
        static let nodePrefix = "  <node id=\""
        static let kindAttr = "\" kind=\""
        static let layerAttr = "\" layer=\""
        static let titleAttr = "\" title=\""
        static let filesAttr = "\" files=\""
        static let statusAttr = "\" status=\""
        static let nodeClose = "\" />"
    }

    private func buildContextGraphSection(from snapshot: ContextGraphSnapshot) -> String? {
        guard !snapshot.isEmpty else { return nil }
        var lines: [String] = [AgentToolTokens.contextGraphIndexOpenTag]
        for node in snapshot.orderedNodes {
            let status: String = switch node.worstValidationStatus {
            case .error: ContextIndexTokens.statusError
            case .warning: ContextIndexTokens.statusWarning
            case .none: ContextIndexTokens.statusOK
            }
            lines.append("\(ContextIndexTokens.nodePrefix)\(node.id)\(ContextIndexTokens.kindAttr)\(node.kind.rawValue)\(ContextIndexTokens.layerAttr)\(node.layer.rawValue)\(ContextIndexTokens.titleAttr)\(escapeXML(node.title))\(ContextIndexTokens.filesAttr)\(node.sourceFiles.count)\(ContextIndexTokens.statusAttr)\(status)\(ContextIndexTokens.nodeClose)")
        }
        lines.append(AgentToolTokens.contextGraphIndexCloseTag)
        return lines.joined(separator: SystemHarnessTokens.lineSeparator)
    }

    private func escapeXML(_ text: String) -> String {
        text.replacingOccurrences(of: SystemHarnessTokens.xmlAmpersandRaw, with: SystemHarnessTokens.xmlAmpersandEscaped)
            .replacingOccurrences(of: SystemHarnessTokens.xmlLessThanRaw, with: SystemHarnessTokens.xmlLessThanEscaped)
            .replacingOccurrences(of: SystemHarnessTokens.xmlGreaterThanRaw, with: SystemHarnessTokens.xmlGreaterThanEscaped)
    }
}
