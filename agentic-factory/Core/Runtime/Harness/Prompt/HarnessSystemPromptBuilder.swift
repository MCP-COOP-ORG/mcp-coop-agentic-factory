//
//  HarnessSystemPromptBuilder.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Prompt
//  Чистый компоновщик системного промпта агента: склейка базового манифеста, активных правил (Rules), XML-каталога навыков (<available_skills>) для Progressive Disclosure и правил работы с инструментами (SDD AC-2 / SRP / DRY / Sendable / Zero Magic)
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

/// Чистый сервис формирования системного промпта агента на основе активных привязок `Harness` (`AC-2`).
nonisolated public struct HarnessSystemPromptBuilder: Sendable {
    private enum Tokens {
        static let sectionSeparator = "\n\n"
        static let ruleBlockHeaderPrefix = "### Rule: "
        static let ruleSourcePrefix = " ("
        static let ruleSourceSuffix = ")"
        static let xmlAmpersandRaw = "&"
        static let xmlAmpersandEscaped = "&amp;"
        static let xmlLessThanRaw = "<"
        static let xmlLessThanEscaped = "&lt;"
        static let xmlGreaterThanRaw = ">"
        static let xmlGreaterThanEscaped = "&gt;"
        static let skillsIntroInstruction = "When a task matches a skill's description below, call `read_file` on its `<location>` path to load full instructions before acting:"
        static let defaultToolGuidelines = """
        You can inspect, create, edit, and test files inside the active workspace using:
        - `read_file`: Read files with 1-based line numbers (also use to load `<location>` from `<available_skills>`).
        - `write_file`: Create new files or overwrite existing files inside the workspace.
        - `edit_file`: Replace an exact contiguous `target` block with `replacement` in an existing file.
        - `search_codebase`: Search text (`mode: "grep"`) or file names (`mode: "glob"`) across the workspace.
        - `run_command`: Run build/test/git commands inside the Seatbelt sandbox.
        """
    }

    public init() {}

    /// Собирает полный `systemPrompt` и список read-only папок активных скиллов для `ReadFileToolExecutor` (`AC-2`).
    public func build(
        manifest: AgentManifestDescriptor,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>,
        includeToolGuidelines: Bool = false
    ) -> HarnessSystemPromptOutput {
        var sections: [String] = []

        if let basePrompt = manifest.systemPrompt.trimmedNonEmpty {
            sections.append(basePrompt)
        }

        if let rulesSection = buildRulesSection(
            from: harnessCatalog.rules,
            disabledHarnessIDs: disabledHarnessIDs
        ) {
            sections.append(rulesSection)
        }

        let skillsBuild = buildSkillsSection(
            from: harnessCatalog.skills,
            disabledHarnessIDs: disabledHarnessIDs
        )
        if let skillsSection = skillsBuild.xmlSection {
            sections.append(skillsSection)
        }

        if includeToolGuidelines {
            let toolSection = [
                AgentToolTokens.toolGuidelinesOpenTag,
                Tokens.defaultToolGuidelines,
                AgentToolTokens.toolGuidelinesCloseTag
            ].joined(separator: "\n")
            sections.append(toolSection)
        }

        return HarnessSystemPromptOutput(
            systemPrompt: sections.joined(separator: Tokens.sectionSeparator),
            allowedReadOnlySkillDirectoryPaths: skillsBuild.allowedDirectories
        )
    }

    // MARK: - Секция активных правил (<project_and_global_rules>)

    private func buildRulesSection(
        from rules: [HarnessEntityDescriptor],
        disabledHarnessIDs: Set<String>
    ) -> String? {
        let activeRules = rules.filter { !disabledHarnessIDs.contains($0.id) }
        guard !activeRules.isEmpty else { return nil }

        var seenCanonicalPaths: Set<String> = []
        var ruleBlocks: [String] = []

        for rule in activeRules {
            guard seenCanonicalPaths.insert(rule.canonicalFilePath).inserted else { continue }
            let fileURL = URL(fileURLWithPath: rule.canonicalFilePath)
            guard let rawText = try? String(contentsOf: fileURL, encoding: .utf8),
                  let cleanText = rawText.trimmedNonEmpty else {
                continue
            }
            let header = "\(Tokens.ruleBlockHeaderPrefix)\(rule.title)\(Tokens.ruleSourcePrefix)\(rule.sourceDisplayPath)\(Tokens.ruleSourceSuffix)"
            ruleBlocks.append("\(header)\n\(cleanText)")
        }

        guard !ruleBlocks.isEmpty else { return nil }
        return [
            AgentToolTokens.rulesSectionOpenTag,
            ruleBlocks.joined(separator: Tokens.sectionSeparator),
            AgentToolTokens.rulesSectionCloseTag
        ].joined(separator: "\n")
    }

    // MARK: - Секция каталога навыков (<available_skills> Progressive Disclosure)

    private func buildSkillsSection(
        from skills: [HarnessEntityDescriptor],
        disabledHarnessIDs: Set<String>
    ) -> (xmlSection: String?, allowedDirectories: [String]) {
        let activeSkills = skills.filter { !disabledHarnessIDs.contains($0.id) }
        guard !activeSkills.isEmpty else {
            return (nil, [])
        }

        var lines: [String] = [
            AgentToolTokens.availableSkillsOpenTag,
            Tokens.skillsIntroInstruction
        ]
        var allowedDirs: [String] = []
        var seenDirs: Set<String> = []

        for skill in activeSkills {
            let descriptionText: String
            if case let .skill(description, _, _, _, _) = skill.payload, !description.isEmpty {
                descriptionText = description
            } else {
                descriptionText = skill.title
            }

            lines.append(AgentToolTokens.skillItemOpenTag)
            lines.append("\(AgentToolTokens.skillNameOpenTag)\(escapeXML(skill.title))\(AgentToolTokens.skillNameCloseTag)")
            lines.append("\(AgentToolTokens.skillDescriptionOpenTag)\(escapeXML(descriptionText))\(AgentToolTokens.skillDescriptionCloseTag)")
            lines.append("\(AgentToolTokens.skillLocationOpenTag)\(escapeXML(skill.canonicalFilePath))\(AgentToolTokens.skillLocationCloseTag)")
            lines.append(AgentToolTokens.skillItemCloseTag)

            let skillDir = URL(fileURLWithPath: skill.canonicalFilePath)
                .deletingLastPathComponent()
                .resolvingSymlinksInPath()
                .path
            if seenDirs.insert(skillDir).inserted {
                allowedDirs.append(skillDir)
            }
        }

        lines.append(AgentToolTokens.availableSkillsCloseTag)
        return (lines.joined(separator: AgentToolTokens.newlineString), allowedDirs)
    }

    private func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: Tokens.xmlAmpersandRaw, with: Tokens.xmlAmpersandEscaped)
            .replacingOccurrences(of: Tokens.xmlLessThanRaw, with: Tokens.xmlLessThanEscaped)
            .replacingOccurrences(of: Tokens.xmlGreaterThanRaw, with: Tokens.xmlGreaterThanEscaped)
    }
}
