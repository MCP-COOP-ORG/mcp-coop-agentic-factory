// ABOUTME: EngineRuntime/Harness/WorkspaceHarnessScanner.swift
// ROLE: Детерминированный обход глобального (~/.mcp-coop/) и локального контуров харнеса с проверкой Workspace Trust Gate.
// BOUNDARIES: Nonisolated-сканер; запрещены низкоуровневый парсинг форматов файлов, запуск процессов и UI-зависимости.
// CONTEXT: Делегирует разбор профильным парсерам (Rule/Skill/Hooks/MCP) и передаёт результаты в WorkspaceHarnessCatalogAssembler.

package import Domain
package import Foundation
import EngineSandbox

/// Сканер глобального и локального харнеса рабочей области с соблюдением приоритета `Local -> Global` и изоляции
/// недоверенных репозиториев.
package struct WorkspaceHarnessScanner: Sendable {
    package init() {}

    /// Сканирует локальную папку доверенного проекта (если сессия привязана к `.projectFolder`) и глобальный профиль
    /// `~/.mcp-coop/`,
    /// возвращая детерминированный снимок `HarnessCatalogSnapshot`.
    package func scanHarness(
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> HarnessCatalogSnapshot {
        let fileManager = FileManager.default
        var assembler = WorkspaceHarnessCatalogAssembler()

        if let localRootURL = resolveLocalProjectRootURL(from: workspaceAuthority, fileManager: fileManager) {
            scanScopeRoot(
                rootURL: localRootURL,
                scope: .local,
                displayBaseURL: localRootURL,
                displayPrefix: HarnessParserTokens.emptyString,
                fileManager: fileManager,
                into: &assembler
            )
        }

        let globalProfileRootURL = SandboxTokens.userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
        scanGlobalProfileRoot(
            globalProfileRootURL: globalProfileRootURL,
            homeDirectoryURL: homeDirectoryURL,
            fileManager: fileManager,
            into: &assembler
        )

        return assembler.buildSnapshot()
    }

    // MARK: - Проверка Workspace Trust Gate для локального корня проекта

    /// Возвращает канонический `URL` локальной папки проекта только для доверенных проектных областей (`!isScratch &&
    /// isWorkspaceTrusted`).
    /// Для непроверенных репозиториев возвращает `nil`, блокируя автозагрузку локальных правил, навыков, хуков и
    /// MCP-конфигов.
    package func resolveLocalProjectRootURL(
        from authority: WorkspaceAuthority?,
        fileManager: FileManager = .default
    ) -> URL? {
        guard let authority,
              !authority.mode.isScratch,
              authority.isWorkspaceTrusted else {
            return nil
        }
        let projectRootURL = authority.projectRootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
        var isDirectory: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe fileManager.fileExists(atPath: projectRootURL.path, isDirectory: &isDirectory)
        guard exists,
              isDirectory.boolValue else {
            return nil
        }
        return projectRootURL
    }

    // MARK: - Обход глобального контура ~/.mcp-coop/

    private func scanGlobalProfileRoot(
        globalProfileRootURL: URL,
        homeDirectoryURL: URL,
        fileManager: FileManager,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let canonicalGlobalRootURL = globalProfileRootURL.resolvingSymlinksInPath().standardizedFileURL
        var isDirectory: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe fileManager.fileExists(atPath: canonicalGlobalRootURL.path, isDirectory: &isDirectory)
        guard exists,
              isDirectory.boolValue else {
            return
        }

        let displayPrefix = "\(HarnessParserTokens.tildeSlashPrefix)\(SandboxTokens.userProfileRootFolderName)"
        let rootAgentsRuleURL = canonicalGlobalRootURL.appendingPathComponent(
            SandboxTokens.agentsMarkdownFileName,
            isDirectory: false
        )
        if let descriptor = HarnessRuleParser.parseRuleFileIfValid(
            at: rootAgentsRuleURL, scope: .global, pluginName: nil,
            displayBaseURL: canonicalGlobalRootURL, displayPrefix: displayPrefix,
            assembler: &assembler, fileManager: fileManager
        ) {
            assembler.append(descriptor)
        }

        let globalRulesDirURL = SandboxTokens.rulesConfigRootURL(homeDirectoryURL: homeDirectoryURL)
        assembler.append(contentsOf: HarnessRuleParser.scanRulesDirectory(
            at: globalRulesDirURL, scope: .global, pluginName: nil,
            displayBaseURL: canonicalGlobalRootURL, displayPrefix: displayPrefix,
            assembler: &assembler, fileManager: fileManager
        ))

        let globalSkillsDirURL = SandboxTokens.skillsConfigRootURL(homeDirectoryURL: homeDirectoryURL)
        assembler.append(contentsOf: HarnessSkillParser.scanSkillsDirectory(
            at: globalSkillsDirURL, scope: .global, pluginName: nil,
            displayBaseURL: canonicalGlobalRootURL, displayPrefix: displayPrefix,
            assembler: &assembler, fileManager: fileManager
        ))

        let globalHooksFileURL = SandboxTokens.hooksConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        assembler.append(contentsOf: HarnessHooksParser.parseHooksFileIfValid(
            at: globalHooksFileURL, scope: .global, pluginName: nil,
            displayBaseURL: canonicalGlobalRootURL, displayPrefix: displayPrefix,
            assembler: &assembler, fileManager: fileManager
        ))

        let globalMCPFileURL = SandboxTokens.mcpConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        assembler.append(contentsOf: HarnessMCPParser.parseMCPFileIfValid(
            at: globalMCPFileURL, scope: .global, pluginName: nil,
            displayBaseURL: canonicalGlobalRootURL, displayPrefix: displayPrefix,
            assembler: &assembler, fileManager: fileManager
        ))

        let globalPluginsDirURL = SandboxTokens.pluginsConfigRootURL(homeDirectoryURL: homeDirectoryURL)
        for pluginDirURL in WorkspaceHarnessCatalogAssembler.listChildDirectories(
            in: globalPluginsDirURL,
            fileManager: fileManager
        ) {
            scanPluginDirectory(
                at: pluginDirURL, scope: .global,
                displayBaseURL: canonicalGlobalRootURL, displayPrefix: displayPrefix,
                fileManager: fileManager, into: &assembler
            )
        }
    }

    // MARK: - Обход локального контура папки проекта

    private struct HarnessScanContext {
        let scope: HarnessScope
        let pluginName: String?
        let displayBaseURL: URL
        let displayPrefix: String
        let fileManager: FileManager
    }

    private func scanScopeRoot(
        rootURL: URL,
        scope: HarnessScope,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let context = HarnessScanContext(
            scope: scope,
            pluginName: nil,
            displayBaseURL: displayBaseURL,
            displayPrefix: displayPrefix,
            fileManager: fileManager
        )
        scanRootRuleFiles(in: rootURL, context: context, into: &assembler)
        scanHiddenFoldersAndPlugins(in: rootURL, context: context, into: &assembler)
        scanPluginsDirectory(
            at: rootURL.appendingPathComponent(SandboxTokens.pluginsFolderName, isDirectory: true),
            context: context,
            into: &assembler
        )
        scanRootMCPFiles(in: rootURL, context: context, into: &assembler)
        scanClaudePluginBundleIfPresent(
            in: rootURL,
            scope: scope,
            displayBaseURL: displayBaseURL,
            displayPrefix: displayPrefix,
            fileManager: fileManager,
            into: &assembler
        )
    }

    private func scanRootRuleFiles(
        in rootURL: URL,
        context: HarnessScanContext,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let rootRuleFileNames = [
            SandboxTokens.agentsMarkdownFileName,
            SandboxTokens.claudeMarkdownFileName,
            SandboxTokens.geminiMarkdownFileName
        ]
        for fileName in rootRuleFileNames {
            let fileURL = rootURL.appendingPathComponent(fileName, isDirectory: false)
            if let descriptor = HarnessRuleParser.parseRuleFileIfValid(
                at: fileURL,
                scope: context.scope,
                pluginName: nil,
                displayBaseURL: context.displayBaseURL,
                displayPrefix: context.displayPrefix,
                assembler: &assembler,
                fileManager: context.fileManager
            ) {
                assembler.append(descriptor)
            }
        }
    }

    private func scanHiddenFoldersAndPlugins(
        in rootURL: URL,
        context: HarnessScanContext,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let hiddenFolders = [
            SandboxTokens.agentsHiddenFolderName,
            SandboxTokens.agentSingularHiddenFolderName,
            SandboxTokens.claudeHiddenFolderName
        ]
        for hiddenFolder in hiddenFolders {
            let containerURL = rootURL.appendingPathComponent(hiddenFolder, isDirectory: true)
            scanHarnessContainerDirectory(
                at: containerURL,
                context: context,
                mcpFileNames: [SandboxTokens.mcpConfigFileName, SandboxTokens.dotMCPConfigFileName],
                into: &assembler
            )

            let pluginsDirURL = containerURL.appendingPathComponent(SandboxTokens.pluginsFolderName, isDirectory: true)
            scanPluginsDirectory(at: pluginsDirURL, context: context, into: &assembler)
        }
    }

    private func scanPluginsDirectory(
        at pluginsDirURL: URL,
        context: HarnessScanContext,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        for pluginDirURL in WorkspaceHarnessCatalogAssembler.listChildDirectories(
            in: pluginsDirURL,
            fileManager: context.fileManager
        ) {
            scanPluginDirectory(
                at: pluginDirURL,
                scope: context.scope,
                displayBaseURL: context.displayBaseURL,
                displayPrefix: context.displayPrefix,
                fileManager: context.fileManager,
                into: &assembler
            )
        }
    }

    private func scanRootMCPFiles(
        in rootURL: URL,
        context: HarnessScanContext,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let rootMCPFiles = [SandboxTokens.dotMCPConfigFileName, SandboxTokens.mcpConfigFileName]
        for fileName in rootMCPFiles {
            let mcpFileURL = rootURL.appendingPathComponent(fileName, isDirectory: false)
            assembler.append(
                contentsOf: HarnessMCPParser.parseMCPFileIfValid(
                    at: mcpFileURL,
                    scope: context.scope,
                    pluginName: nil,
                    displayBaseURL: context.displayBaseURL,
                    displayPrefix: context.displayPrefix,
                    assembler: &assembler,
                    fileManager: context.fileManager
                )
            )
        }
    }

    // MARK: - Обход контейнеров и директорий плагинов

    private func scanClaudePluginBundleIfPresent(
        in rootURL: URL,
        scope: HarnessScope,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let claudePluginRootURL = rootURL.appendingPathComponent(
            SandboxTokens.claudePluginFolderName,
            isDirectory: true
        )
        var isClaudePluginDir: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe fileManager.fileExists(atPath: claudePluginRootURL.path, isDirectory: &isClaudePluginDir)
        guard exists,
              isClaudePluginDir.boolValue else {
            return
        }

        scanPluginDirectory(
            at: claudePluginRootURL,
            scope: scope,
            displayBaseURL: displayBaseURL,
            displayPrefix: displayPrefix,
            fileManager: fileManager,
            into: &assembler
        )

        for childDirURL in WorkspaceHarnessCatalogAssembler.listChildDirectories(
            in: claudePluginRootURL,
            fileManager: fileManager
        ) {
            let childName = childDirURL.lastPathComponent
            if childName != SandboxTokens.rulesFolderName,
               childName != SandboxTokens.skillsFolderName,
               childName != SandboxTokens.hooksFolderName {
                scanPluginDirectory(
                    at: childDirURL,
                    scope: scope,
                    displayBaseURL: displayBaseURL,
                    displayPrefix: displayPrefix,
                    fileManager: fileManager,
                    into: &assembler
                )
            }
        }
    }

    private func scanPluginDirectory(
        at pluginDirURL: URL,
        scope: HarnessScope,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        guard let pluginName = WorkspaceHarnessCatalogAssembler.resolveActivePluginName(
            at: pluginDirURL,
            fileManager: fileManager
        ) else {
            return
        }

        let pluginAgentsRuleURL = pluginDirURL.appendingPathComponent(
            SandboxTokens.agentsMarkdownFileName,
            isDirectory: false
        )
        if let descriptor = HarnessRuleParser.parseRuleFileIfValid(
            at: pluginAgentsRuleURL,
            scope: scope,
            pluginName: pluginName,
            displayBaseURL: displayBaseURL,
            displayPrefix: displayPrefix,
            assembler: &assembler,
            fileManager: fileManager
        ) {
            assembler.append(descriptor)
        }

        scanHarnessContainerDirectory(
            at: pluginDirURL,
            context: HarnessScanContext(
                scope: scope,
                pluginName: pluginName,
                displayBaseURL: displayBaseURL,
                displayPrefix: displayPrefix,
                fileManager: fileManager
            ),
            mcpFileNames: [SandboxTokens.mcpConfigFileName, SandboxTokens.dotMCPConfigFileName],
            into: &assembler
        )
    }

    /// Единый обход стандартной структуры папок (`rules/`, `skills/`, `hooks.json`, `hooks/hooks.json`, MCP JSON)
    /// для скрытых папок (`.agents`, `.agent`, `.claude`) и директорий плагинов.
    private func scanHarnessContainerDirectory(
        at containerURL: URL,
        context: HarnessScanContext,
        mcpFileNames: [String],
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let rulesDirURL = containerURL.appendingPathComponent(SandboxTokens.rulesFolderName, isDirectory: true)
        assembler.append(
            contentsOf: HarnessRuleParser.scanRulesDirectory(
                at: rulesDirURL,
                scope: context.scope,
                pluginName: context.pluginName,
                displayBaseURL: context.displayBaseURL,
                displayPrefix: context.displayPrefix,
                assembler: &assembler,
                fileManager: context.fileManager
            )
        )

        let skillsDirURL = containerURL.appendingPathComponent(SandboxTokens.skillsFolderName, isDirectory: true)
        assembler.append(
            contentsOf: HarnessSkillParser.scanSkillsDirectory(
                at: skillsDirURL,
                scope: context.scope,
                pluginName: context.pluginName,
                displayBaseURL: context.displayBaseURL,
                displayPrefix: context.displayPrefix,
                assembler: &assembler,
                fileManager: context.fileManager
            )
        )

        scanContainerHooksAndMCP(
            at: containerURL,
            context: context,
            mcpFileNames: mcpFileNames,
            into: &assembler
        )
    }

    private func scanContainerHooksAndMCP(
        at containerURL: URL,
        context: HarnessScanContext,
        mcpFileNames: [String],
        into assembler: inout WorkspaceHarnessCatalogAssembler
    ) {
        let candidateHooksURLs = [
            containerURL.appendingPathComponent(SandboxTokens.hooksConfigFileName, isDirectory: false),
            containerURL
                .appendingPathComponent(SandboxTokens.hooksFolderName, isDirectory: true)
                .appendingPathComponent(SandboxTokens.hooksConfigFileName, isDirectory: false)
        ]
        for hooksURL in candidateHooksURLs {
            assembler.append(
                contentsOf: HarnessHooksParser.parseHooksFileIfValid(
                    at: hooksURL,
                    scope: context.scope,
                    pluginName: context.pluginName,
                    displayBaseURL: context.displayBaseURL,
                    displayPrefix: context.displayPrefix,
                    assembler: &assembler,
                    fileManager: context.fileManager
                )
            )
        }

        for mcpFileName in mcpFileNames {
            let mcpURL = containerURL.appendingPathComponent(mcpFileName, isDirectory: false)
            assembler.append(
                contentsOf: HarnessMCPParser.parseMCPFileIfValid(
                    at: mcpURL,
                    scope: context.scope,
                    pluginName: context.pluginName,
                    displayBaseURL: context.displayBaseURL,
                    displayPrefix: context.displayPrefix,
                    assembler: &assembler,
                    fileManager: context.fileManager
                )
            )
        }
    }
}
