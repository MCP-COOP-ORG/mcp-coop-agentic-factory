// ABOUTME: EngineContext/TechStack/WorkspaceTechStackScanner.swift
// ROLE: Высокосигнальный детектор технологического стека рабочей области по каталогу сигнатур с фильтрацией шума.
// BOUNDARIES: nonisolated; запрещены обращения к Bundle.main, EngineSandbox, UI-фреймворкам и AppStrings.
// CONTEXT: Сопоставляет файлы проекта и манифесты из TechStackManifestDependencyExtractor с правилами BundledTechStackCatalogLoader.

package import Domain
package import Foundation

/// Сопоставляет структуру файлов, импорты и прямые манифесты проекта с каталогом `TechStackSignatureRule`, отсекая
/// скрытые папки и скрипты `< 2%`.
package struct WorkspaceTechStackScanner: Sendable {
    private let signatures: [TechStackSignatureRule]

    package init(signatures: [TechStackSignatureRule] = BundledTechStackCatalogLoader.defaultSignatures) {
        self.signatures = signatures
    }

    /// Выполняет анализ рабочей области по основным категориям технологий.
    package func scanTechStack(
        projectRootURL: URL,
        importCountsByModule: [String: Int],
        fileManager: FileManager = .default
    ) -> [TechStackItemDescriptor] {
        let inventory = collectWorkspaceInventory(in: projectRootURL, fileManager: fileManager)
        let totalLanguageFiles = computeTotalLanguageFiles(inventory: inventory)
        var detected: [TechStackItemDescriptor] = []

        for rule in signatures {
            guard rule.category.isPrimaryStackCategory,
                  !TechStackTokens.lowLevelGraphicsRuleIDs.contains(rule.id) else {
                continue
            }
            if let evidence = matchRule(
                rule,
                inventory: inventory,
                importCounts: importCountsByModule,
                totalLanguageFiles: totalLanguageFiles
            ) {
                detected.append(
                    TechStackItemDescriptor(
                        id: rule.id,
                        name: rule.name,
                        category: rule.category,
                        evidenceSummary: evidence
                    )
                )
            }
        }

        return detected.sorted { ($0.category.sortOrder, $0.name) < ($1.category.sortOrder, $1.name) }
    }

    // MARK: - Сбор инвентаря и сопоставление сигнатур

    private struct WorkspaceInventory {
        var extensionCounts: [String: Int] = [:]
        var filenames: Set<String> = []
        var relativePaths: Set<String> = []
        var directManifestContents: [String: String] = [:]
    }

    private func collectWorkspaceInventory(in rootURL: URL, fileManager: FileManager) -> WorkspaceInventory {
        var inv = WorkspaceInventory()
        let stdRoot = rootURL.standardizedFileURL.path
        let prefix = stdRoot.hasSuffix(ContextGraphScannerTokens.pathSeparator)
            ? stdRoot
            : stdRoot + ContextGraphScannerTokens.pathSeparator

        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return inv
        }

        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if AgentToolTokens.ignoredSearchDirectories.contains(name) {
                enumerator.skipDescendants()
                continue
            }
            let relPath = url.standardizedFileURL.path.replacingOccurrences(of: prefix, with: "")
            inv.relativePaths.insert(relPath)
            inv.filenames.insert(name)

            let ext = url.pathExtension.lowercased()
            if !ext.isEmpty {
                inv.extensionCounts[ext, default: 0] += 1
            }
            if TechStackTokens.directManifestFileNames.contains(name),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                inv.directManifestContents[relPath] = text
            }
        }
        return inv
    }

    private func computeTotalLanguageFiles(inventory: WorkspaceInventory) -> Int {
        var total = 0
        for rule in signatures where rule.category == .language {
            let extCount = rule.extensions.reduce(0) { $0 + (inventory.extensionCounts[$1.lowercased()] ?? 0) }
            let fileCount = rule.filenames.filter { inventory.filenames.contains($0) }.count
            total += extCount + fileCount
        }
        return max(1, total)
    }

    private func matchRule(
        _ rule: TechStackSignatureRule,
        inventory: WorkspaceInventory,
        importCounts: [String: Int],
        totalLanguageFiles: Int
    ) -> String? {
        for imp in rule.imports {
            if let count = importCounts[imp], count > 0 {
                let suffix = count == 1 ? TechStackTokens.singleFileEvidenceSuffix : TechStackTokens.filesEvidenceSuffix
                return "\(TechStackTokens.importsEvidencePrefix)\(imp) (\(count)\(suffix))"
            }
        }
        for keyword in rule.packageKeywords {
            if inventory.directManifestContents.values
                .contains(where: { $0.localizedCaseInsensitiveContains(keyword) }) {
                return "\(TechStackTokens.manifestEvidencePrefix)\(keyword)"
            }
        }
        let extCount = rule.extensions.reduce(0) { $0 + (inventory.extensionCounts[$1.lowercased()] ?? 0) }
        if extCount > 0 {
            if rule.category == .language, extCount * TechStackTokens.minLanguageShareReciprocal < totalLanguageFiles {
                return nil
            }
            let suffix = extCount == 1 ? TechStackTokens.singleFileEvidenceSuffix : TechStackTokens.filesEvidenceSuffix
            return "\(extCount)\(suffix)"
        }
        if let matchedFile = rule.filenames.first(where: { inventory.filenames.contains($0) }) {
            if rule.category == .language, TechStackTokens.minLanguageShareReciprocal < totalLanguageFiles {
                return nil
            }
            return matchedFile
        }
        if let matchedSuffix = rule.pathSuffixes.first(where: { suffix in
            inventory.relativePaths.contains(where: { $0.hasSuffix(suffix) || $0.contains(suffix) })
        }) {
            return matchedSuffix
        }
        return nil
    }
}
