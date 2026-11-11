//
//  WorkspaceHarnessScanner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness
//  Безопасный детерминированный сканер и мульти-форматный парсер глобального (`~/.mcp-coop/`) и локального (папка проекта) харнеса: Rules (`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `rules/*.md`), Skills (`SKILL.md` по `agentskills.io`), Hooks (`hooks.json` только активные события с командами) и MCP (`mcp_config.json`, `.mcp.json`) с поддержкой плагинов (`plugin.json`) и дедупликацией канонических путей (SDD AC-1..AC-5 / Clean Architecture / SOLID / DRY / Zero Magic)
//

import Foundation

/// Реализация сканера глобального и локального харнеса рабочей области (`AC-1 .. AC-5`).
nonisolated public struct WorkspaceHarnessScanner: WorkspaceHarnessScanning, Sendable {
    public init() {}

    /// Сканирует глобальный контур `~/.mcp-coop/` и локальную папку проекта (если сессия привязана к `.projectFolder`),
    /// возвращая детерминированный слепок `HarnessCatalogSnapshot`.
    public func scanHarness(
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> HarnessCatalogSnapshot {
        let fileManager = FileManager.default
        var seenRuleCanonicalPaths = Set<String>()
        var seenSkillCanonicalPaths = Set<String>()
        var seenHookCanonicalPaths = Set<String>()
        var seenMCPCanonicalPaths = Set<String>()
        var collectedItems: [HarnessEntityDescriptor] = []

        if let localRootURL = resolveLocalProjectRootURL(from: workspaceAuthority) {
            let localItems = scanScopeRoot(
                rootURL: localRootURL,
                scope: .local,
                displayBaseURL: localRootURL,
                displayPrefix: ParserTokens.emptyString,
                fileManager: fileManager,
                seenRuleCanonicalPaths: &seenRuleCanonicalPaths,
                seenSkillCanonicalPaths: &seenSkillCanonicalPaths,
                seenHookCanonicalPaths: &seenHookCanonicalPaths,
                seenMCPCanonicalPaths: &seenMCPCanonicalPaths
            )
            collectedItems.append(contentsOf: localItems)
        }

        let globalProfileRootURL = SandboxTokens.userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
        let globalItems = scanGlobalProfileRoot(
            globalProfileRootURL: globalProfileRootURL,
            homeDirectoryURL: homeDirectoryURL,
            fileManager: fileManager,
            seenRuleCanonicalPaths: &seenRuleCanonicalPaths,
            seenSkillCanonicalPaths: &seenSkillCanonicalPaths,
            seenHookCanonicalPaths: &seenHookCanonicalPaths,
            seenMCPCanonicalPaths: &seenMCPCanonicalPaths
        )
        collectedItems.append(contentsOf: globalItems)

        let sortedItems = sortDescriptorsDeterministically(collectedItems)
        return HarnessCatalogSnapshot(items: sortedItems)
    }

    // MARK: - Определение локального корня проекта с проверкой Workspace Trust Gate (AC-1, AC-13)

    /// Возвращает канонический `URL` локальной папки проекта только для доверенных рабочих областей (`isWorkspaceTrusted == true`).
    ///
    /// **Why & How:**
    /// Для непроверенных репозиториев (`isWorkspaceTrusted == false` — `OWASP ASI01` / `AC-13`) возвращает `nil`,
    /// блокируя загрузку локальных `AGENTS.md`/`CLAUDE.md`/`GEMINI.md`, `SKILL.md`, `hooks.json`, `.mcp.json` и `.claude-plugin`
    /// и оставляя только доверенный глобальный контур `~/.mcp-coop/`.
    func resolveLocalProjectRootURL(from authority: WorkspaceAuthority?) -> URL? {
        guard let authority,
              !authority.mode.isScratch,
              authority.isWorkspaceTrusted else {
            return nil
        }
        let projectRootURL = authority.projectRootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: projectRootURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return nil
        }
        return projectRootURL
    }

    // MARK: - Сканирование глобального контура ~/.mcp-coop/ (AC-1)

    func scanGlobalProfileRoot(
        globalProfileRootURL: URL,
        homeDirectoryURL: URL,
        fileManager: FileManager,
        seenRuleCanonicalPaths: inout Set<String>,
        seenSkillCanonicalPaths: inout Set<String>,
        seenHookCanonicalPaths: inout Set<String>,
        seenMCPCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        let canonicalGlobalRootURL = globalProfileRootURL.resolvingSymlinksInPath().standardizedFileURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: canonicalGlobalRootURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return []
        }

        let displayPrefix = "\(ParserTokens.tildeSlashPrefix)\(SandboxTokens.userProfileRootFolderName)"
        var items: [HarnessEntityDescriptor] = []

        // 1. Standalone Global Rules (~/.mcp-coop/AGENTS.md + ~/.mcp-coop/config/rules/*.md)
        let rootAgentsRuleURL = canonicalGlobalRootURL.appendingPathComponent(
            SandboxTokens.agentsMarkdownFileName,
            isDirectory: false
        )
        if let descriptor = parseRuleFileIfValid(
            at: rootAgentsRuleURL,
            scope: .global,
            pluginName: nil,
            displayBaseURL: canonicalGlobalRootURL,
            displayPrefix: displayPrefix,
            fileManager: fileManager,
            seenCanonicalPaths: &seenRuleCanonicalPaths
        ) {
            items.append(descriptor)
        }

        let globalRulesDirURL = SandboxTokens.rulesConfigRootURL(homeDirectoryURL: homeDirectoryURL)
        items.append(
            contentsOf: scanRulesDirectory(
                at: globalRulesDirURL,
                scope: .global,
                pluginName: nil,
                displayBaseURL: canonicalGlobalRootURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenRuleCanonicalPaths
            )
        )

        // 2. Standalone Global Skills (~/.mcp-coop/config/skills/*/SKILL.md)
        let globalSkillsDirURL = SandboxTokens.skillsConfigRootURL(homeDirectoryURL: homeDirectoryURL)
        items.append(
            contentsOf: scanSkillsDirectory(
                at: globalSkillsDirURL,
                scope: .global,
                pluginName: nil,
                displayBaseURL: canonicalGlobalRootURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenSkillCanonicalPaths
            )
        )

        // 3. Standalone Global Hooks (~/.mcp-coop/config/hooks.json)
        let globalHooksFileURL = SandboxTokens.hooksConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        items.append(
            contentsOf: parseHooksFileIfValid(
                at: globalHooksFileURL,
                scope: .global,
                pluginName: nil,
                displayBaseURL: canonicalGlobalRootURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenHookCanonicalPaths
            )
        )

        // 4. Standalone Global MCP (~/.mcp-coop/config/mcp_config.json)
        let globalMCPFileURL = SandboxTokens.mcpConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        items.append(
            contentsOf: parseMCPFileIfValid(
                at: globalMCPFileURL,
                scope: .global,
                pluginName: nil,
                displayBaseURL: canonicalGlobalRootURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenMCPCanonicalPaths
            )
        )

        // 5. Global Plugins (~/.mcp-coop/config/plugins/*/)
        let globalPluginsDirURL = SandboxTokens.pluginsConfigRootURL(homeDirectoryURL: homeDirectoryURL)
        for pluginDirURL in listChildDirectories(in: globalPluginsDirURL, fileManager: fileManager) {
            items.append(
                contentsOf: scanPluginDirectory(
                    at: pluginDirURL,
                    scope: .global,
                    displayBaseURL: canonicalGlobalRootURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenRuleCanonicalPaths: &seenRuleCanonicalPaths,
                    seenSkillCanonicalPaths: &seenSkillCanonicalPaths,
                    seenHookCanonicalPaths: &seenHookCanonicalPaths,
                    seenMCPCanonicalPaths: &seenMCPCanonicalPaths
                )
            )
        }

        return items
    }

    // MARK: - Сканирование локальной папки проекта (AC-1)

    func scanScopeRoot(
        rootURL: URL,
        scope: HarnessScope,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenRuleCanonicalPaths: inout Set<String>,
        seenSkillCanonicalPaths: inout Set<String>,
        seenHookCanonicalPaths: inout Set<String>,
        seenMCPCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        var items: [HarnessEntityDescriptor] = []

        // 1. Standalone Root Rules (AGENTS.md, CLAUDE.md, GEMINI.md)
        let rootRuleFileNames = [
            SandboxTokens.agentsMarkdownFileName,
            SandboxTokens.claudeMarkdownFileName,
            SandboxTokens.geminiMarkdownFileName
        ]
        for fileName in rootRuleFileNames {
            let fileURL = rootURL.appendingPathComponent(fileName, isDirectory: false)
            if let descriptor = parseRuleFileIfValid(
                at: fileURL,
                scope: scope,
                pluginName: nil,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenRuleCanonicalPaths
            ) {
                items.append(descriptor)
            }
        }

        // 2. Hidden Harness Folders (.agents, .agent, .claude)
        let hiddenFolders = [
            SandboxTokens.agentsHiddenFolderName,
            SandboxTokens.agentSingularHiddenFolderName,
            SandboxTokens.claudeHiddenFolderName
        ]
        for hiddenFolder in hiddenFolders {
            let containerURL = rootURL.appendingPathComponent(hiddenFolder, isDirectory: true)
            let rulesDirURL = containerURL.appendingPathComponent(SandboxTokens.rulesFolderName, isDirectory: true)
            items.append(
                contentsOf: scanRulesDirectory(
                    at: rulesDirURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenRuleCanonicalPaths
                )
            )

            let skillsDirURL = containerURL.appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
            items.append(
                contentsOf: scanSkillsDirectory(
                    at: skillsDirURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenSkillCanonicalPaths
                )
            )

            let directHooksURL = containerURL.appendingPathComponent(
                SandboxTokens.hooksConfigFileName,
                isDirectory: false
            )
            items.append(
                contentsOf: parseHooksFileIfValid(
                    at: directHooksURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenHookCanonicalPaths
                )
            )

            let nestedHooksURL = containerURL
                .appendingPathComponent(SandboxTokens.hooksFolderName, isDirectory: true)
                .appendingPathComponent(SandboxTokens.hooksConfigFileName, isDirectory: false)
            items.append(
                contentsOf: parseHooksFileIfValid(
                    at: nestedHooksURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenHookCanonicalPaths
                )
            )

            let containerMCPURL = containerURL.appendingPathComponent(
                SandboxTokens.mcpConfigFileName,
                isDirectory: false
            )
            items.append(
                contentsOf: parseMCPFileIfValid(
                    at: containerMCPURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenMCPCanonicalPaths
                )
            )

            let containerDotMCPURL = containerURL.appendingPathComponent(
                SandboxTokens.dotMCPConfigFileName,
                isDirectory: false
            )
            items.append(
                contentsOf: parseMCPFileIfValid(
                    at: containerDotMCPURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenMCPCanonicalPaths
                )
            )

            let pluginsDirURL = containerURL.appendingPathComponent(
                SandboxTokens.pluginsFolderName,
                isDirectory: true
            )
            for pluginDirURL in listChildDirectories(in: pluginsDirURL, fileManager: fileManager) {
                items.append(
                    contentsOf: scanPluginDirectory(
                        at: pluginDirURL,
                        scope: scope,
                        displayBaseURL: displayBaseURL,
                        displayPrefix: displayPrefix,
                        fileManager: fileManager,
                        seenRuleCanonicalPaths: &seenRuleCanonicalPaths,
                        seenSkillCanonicalPaths: &seenSkillCanonicalPaths,
                        seenHookCanonicalPaths: &seenHookCanonicalPaths,
                        seenMCPCanonicalPaths: &seenMCPCanonicalPaths
                    )
                )
            }
        }

        // 3. Standalone Root MCP (.mcp.json, mcp_config.json)
        let rootMCPFiles = [
            SandboxTokens.dotMCPConfigFileName,
            SandboxTokens.mcpConfigFileName
        ]
        for fileName in rootMCPFiles {
            let mcpFileURL = rootURL.appendingPathComponent(fileName, isDirectory: false)
            items.append(
                contentsOf: parseMCPFileIfValid(
                    at: mcpFileURL,
                    scope: scope,
                    pluginName: nil,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenMCPCanonicalPaths
                )
            )
        }

        // 4. Local .claude-plugin bundle or container
        let claudePluginRootURL = rootURL.appendingPathComponent(
            SandboxTokens.claudePluginFolderName,
            isDirectory: true
        )
        var isClaudePluginDir: ObjCBool = false
        if fileManager.fileExists(atPath: claudePluginRootURL.path, isDirectory: &isClaudePluginDir),
           isClaudePluginDir.boolValue {
            items.append(
                contentsOf: scanPluginDirectory(
                    at: claudePluginRootURL,
                    scope: scope,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenRuleCanonicalPaths: &seenRuleCanonicalPaths,
                    seenSkillCanonicalPaths: &seenSkillCanonicalPaths,
                    seenHookCanonicalPaths: &seenHookCanonicalPaths,
                    seenMCPCanonicalPaths: &seenMCPCanonicalPaths
                )
            )
            for childDirURL in listChildDirectories(in: claudePluginRootURL, fileManager: fileManager) {
                let childName = childDirURL.lastPathComponent
                if childName != SandboxTokens.rulesFolderName,
                   childName != SandboxTokens.skillsFolderName,
                   childName != SandboxTokens.hooksFolderName {
                    items.append(
                        contentsOf: scanPluginDirectory(
                            at: childDirURL,
                            scope: scope,
                            displayBaseURL: displayBaseURL,
                            displayPrefix: displayPrefix,
                            fileManager: fileManager,
                            seenRuleCanonicalPaths: &seenRuleCanonicalPaths,
                            seenSkillCanonicalPaths: &seenSkillCanonicalPaths,
                            seenHookCanonicalPaths: &seenHookCanonicalPaths,
                            seenMCPCanonicalPaths: &seenMCPCanonicalPaths
                        )
                    )
                }
            }
        }

        return items
    }

    // MARK: - Сканирование директории плагина и парсинг plugin.json (AC-1)

    func scanPluginDirectory(
        at pluginDirURL: URL,
        scope: HarnessScope,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenRuleCanonicalPaths: inout Set<String>,
        seenSkillCanonicalPaths: inout Set<String>,
        seenHookCanonicalPaths: inout Set<String>,
        seenMCPCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        guard let pluginName = resolveActivePluginName(at: pluginDirURL, fileManager: fileManager) else {
            return []
        }

        var items: [HarnessEntityDescriptor] = []

        let pluginAgentsRuleURL = pluginDirURL.appendingPathComponent(
            SandboxTokens.agentsMarkdownFileName,
            isDirectory: false
        )
        if let descriptor = parseRuleFileIfValid(
            at: pluginAgentsRuleURL,
            scope: scope,
            pluginName: pluginName,
            displayBaseURL: displayBaseURL,
            displayPrefix: displayPrefix,
            fileManager: fileManager,
            seenCanonicalPaths: &seenRuleCanonicalPaths
        ) {
            items.append(descriptor)
        }

        let pluginRulesDirURL = pluginDirURL.appendingPathComponent(
            SandboxTokens.rulesFolderName,
            isDirectory: true
        )
        items.append(
            contentsOf: scanRulesDirectory(
                at: pluginRulesDirURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenRuleCanonicalPaths
            )
        )

        let pluginSkillsDirURL = pluginDirURL.appendingPathComponent(
            SandboxTokens.skillsFolderName,
            isDirectory: true
        )
        items.append(
            contentsOf: scanSkillsDirectory(
                at: pluginSkillsDirURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenSkillCanonicalPaths
            )
        )

        let pluginDirectHooksURL = pluginDirURL.appendingPathComponent(
            SandboxTokens.hooksConfigFileName,
            isDirectory: false
        )
        items.append(
            contentsOf: parseHooksFileIfValid(
                at: pluginDirectHooksURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenHookCanonicalPaths
            )
        )

        let pluginNestedHooksURL = pluginDirURL
            .appendingPathComponent(SandboxTokens.hooksFolderName, isDirectory: true)
            .appendingPathComponent(SandboxTokens.hooksConfigFileName, isDirectory: false)
        items.append(
            contentsOf: parseHooksFileIfValid(
                at: pluginNestedHooksURL,
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager,
                seenCanonicalPaths: &seenHookCanonicalPaths
            )
        )

        let pluginMCPFiles = [
            SandboxTokens.mcpConfigFileName,
            SandboxTokens.dotMCPConfigFileName
        ]
        for fileName in pluginMCPFiles {
            let mcpURL = pluginDirURL.appendingPathComponent(fileName, isDirectory: false)
            items.append(
                contentsOf: parseMCPFileIfValid(
                    at: mcpURL,
                    scope: scope,
                    pluginName: pluginName,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    seenCanonicalPaths: &seenMCPCanonicalPaths
                )
            )
        }

        return items
    }

    func resolveActivePluginName(at pluginDirURL: URL, fileManager: FileManager) -> String? {
        let candidateManifestURLs = [
            pluginDirURL.appendingPathComponent(SandboxTokens.pluginManifestFileName, isDirectory: false),
            pluginDirURL
                .appendingPathComponent(SandboxTokens.claudePluginFolderName, isDirectory: true)
                .appendingPathComponent(SandboxTokens.pluginManifestFileName, isDirectory: false)
        ]

        var resolvedManifestName: String?
        for manifestURL in candidateManifestURLs where fileManager.fileExists(atPath: manifestURL.path) {
            guard let data = try? Data(contentsOf: manifestURL),
                  let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }
            if isJSONEntryDisabled(jsonObject) {
                return nil
            }
            if let name = (jsonObject[ParserTokens.jsonKeyName] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !name.isEmpty {
                resolvedManifestName = name
            }
        }

        if let resolvedManifestName {
            return resolvedManifestName
        }

        let fallbackName = pluginDirURL.lastPathComponent
        if fallbackName == SandboxTokens.claudePluginFolderName {
            return pluginDirURL.deletingLastPathComponent().lastPathComponent
        }
        return fallbackName
    }


    // MARK: - Детерминированная сортировка и файловые утилиты (100% DRY)

    func sortDescriptorsDeterministically(
        _ items: [HarnessEntityDescriptor]
    ) -> [HarnessEntityDescriptor] {
        items.sorted { lhs, rhs in
            if lhs.scope.sortPriority != rhs.scope.sortPriority {
                return lhs.scope.sortPriority < rhs.scope.sortPriority
            }
            if lhs.kind.sortPriority != rhs.kind.sortPriority {
                return lhs.kind.sortPriority < rhs.kind.sortPriority
            }
            if case let (.hookEvent(lhsEvent, _, _, _, _), .hookEvent(rhsEvent, _, _, _, _)) = (lhs.payload, rhs.payload),
               lhsEvent.lifecycleSortOrder != rhsEvent.lifecycleSortOrder {
                return lhsEvent.lifecycleSortOrder < rhsEvent.lifecycleSortOrder
            }
            let titleComparison = lhs.title.localizedStandardCompare(rhs.title)
            if titleComparison != .orderedSame {
                return titleComparison == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    func isRegularReadableFile(at fileURL: URL, fileManager: FileManager) -> Bool {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            return false
        }
        return fileManager.isReadableFile(atPath: fileURL.path)
    }

    func listChildDirectories(in directoryURL: URL, fileManager: FileManager) -> [URL] {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue,
              let contents = try? fileManager.contentsOfDirectory(
                  at: directoryURL,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return contents
            .filter { url in
                var childIsDir: ObjCBool = false
                return fileManager.fileExists(atPath: url.path, isDirectory: &childIsDir) && childIsDir.boolValue
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    func listChildFiles(
        in directoryURL: URL,
        matchingExtension fileExtension: String?,
        fileManager: FileManager
    ) -> [URL] {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue,
              let contents = try? fileManager.contentsOfDirectory(
                  at: directoryURL,
                  includingPropertiesForKeys: [.isRegularFileKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        return contents
            .filter { url in
                guard isRegularReadableFile(at: url, fileManager: fileManager) else {
                    return false
                }
                if let fileExtension {
                    return url.pathExtension.lowercased() == fileExtension.lowercased()
                }
                return true
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    func formatSourceDisplayPath(
        for fileURL: URL,
        baseURL: URL,
        prefix: String
    ) -> String {
        let standardizedFile = fileURL.standardizedFileURL.path
        let standardizedBase = baseURL.standardizedFileURL.path
        let basePrefix = standardizedBase.hasSuffix(SandboxTokens.pathSeparator)
            ? standardizedBase
            : "\(standardizedBase)\(SandboxTokens.pathSeparator)"

        let relativePart: String
        if standardizedFile.hasPrefix(basePrefix) {
            relativePart = String(standardizedFile.dropFirst(basePrefix.count))
        } else {
            let resolvedFile = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
            let resolvedBase = baseURL.resolvingSymlinksInPath().standardizedFileURL.path
            let resolvedBasePrefix = resolvedBase.hasSuffix(SandboxTokens.pathSeparator)
                ? resolvedBase
                : "\(resolvedBase)\(SandboxTokens.pathSeparator)"
            if resolvedFile.hasPrefix(resolvedBasePrefix) {
                relativePart = String(resolvedFile.dropFirst(resolvedBasePrefix.count))
            } else {
                relativePart = fileURL.lastPathComponent
            }
        }

        if prefix.isEmpty {
            return relativePart
        }
        return "\(prefix)\(SandboxTokens.pathSeparator)\(relativePart)"
    }

    func isJSONEntryDisabled(_ dictionary: [String: Any]) -> Bool {
        if let disabled = dictionary[ParserTokens.jsonKeyDisabled] as? Bool, disabled {
            return true
        }
        if let enabled = dictionary[ParserTokens.jsonKeyEnabled] as? Bool, !enabled {
            return true
        }
        return false
    }

    func parseIntegerValue(_ rawValue: Any?) -> Int? {
        if let intValue = rawValue as? Int {
            return intValue
        }
        if let numberValue = rawValue as? NSNumber {
            return numberValue.intValue
        }
        if let stringValue = rawValue as? String,
           let parsed = Int(stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return nil
    }

    func stripSurroundingQuotes(from text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= ParserTokens.minimumQuotedLength else {
            return trimmed
        }
        if (trimmed.hasPrefix(ParserTokens.doubleQuote) && trimmed.hasSuffix(ParserTokens.doubleQuote))
            || (trimmed.hasPrefix(ParserTokens.singleQuote) && trimmed.hasSuffix(ParserTokens.singleQuote)) {
            return String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    // MARK: - Приватные синтаксические константы парсера (Zero Magic Numbers & Strings)

    enum ParserTokens {
        static let emptyString = ""
        static let tildeSlashPrefix = "~/"
        static let markdownCodeFence = "```"
        static let markdownH1Prefix = "# "
        static let markdownH2Prefix = "## "
        static let markdownHeadingChar = "#"
        static let minimumSectionCount: Int = 1
        static let minimumQuotedLength: Int = 2

        static let yamlFrontmatterDelimiter = "---"
        static let yamlCommentPrefix = "#"
        static let yamlKeyValueSeparator = ":"
        static let yamlListItemPrefix = "- "
        static let yamlKeyName = "name"
        static let yamlKeyDescription = "description"
        static let yamlKeyCompatibility = "compatibility"
        static let yamlKeyAllowedTools = "allowed-tools"
        static let yamlKeyAllowedToolsSnake = "allowed_tools"
        static let yamlKeyUserInvocable = "user-invocable"
        static let yamlKeyUserInvocableSnake = "user_invocable"
        static let yamlKeyDisableModelInvocation = "disable-model-invocation"
        static let yamlKeyDisableModelInvocationSnake = "disable_model_invocation"
        static let yamlKeyArgumentHint = "argument-hint"
        static let yamlKeyArgumentHintSnake = "argument_hint"

        static let yamlTrueLiteral = "true"
        static let yamlYesLiteral = "yes"
        static let yamlFalseLiteral = "false"
        static let yamlNoLiteral = "no"
        static let yamlBlockScalarIndicators: Set<String> = [">", ">-", "|", "|-"]
        static let yamlBracketChars = "[]"
        static let spaceIndentation = "  "
        static let tabIndentation = "\t"
        static let doubleQuote = "\""
        static let singleQuote = "'"
        static let commaChar: Character = ","
        static let spaceChar: Character = " "

        static let jsonKeyName = "name"
        static let jsonKeyTitle = "title"
        static let jsonKeyID = "id"
        static let jsonKeyEnabled = "enabled"
        static let jsonKeyDisabled = "disabled"
        static let jsonKeyHooks = "hooks"
        static let jsonKeyMatcher = "matcher"
        static let jsonKeyCommand = "command"
        static let jsonKeyTimeout = "timeout"
        static let jsonKeyMCPServers = "mcpServers"
        static let jsonKeyServers = "servers"
        static let jsonKeyURL = "url"
        static let jsonKeyServerURL = "serverUrl"
        static let jsonKeyArgs = "args"
        static let jsonKeyEnv = "env"
    }
}
