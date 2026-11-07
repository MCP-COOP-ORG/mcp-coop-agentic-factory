//
//  WorkspaceTechStackScanner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph/TechStack
//  Гибридный детектор тех-стека: каталог 575+ сигнатур (@specfy + linguist + Apple SDK) + Open-World авто-дискавери пакетов и import (OCP / SRP / Sendable / Zero Magic)
//

import Foundation

/// Сканер технологического стека рабочей области: объединяет каталог `TechStackSignatureRule` и прямое Open-World извлечение из манифестов и AST `import`.
nonisolated public struct WorkspaceTechStackScanner: Sendable {
    private let signatures: [TechStackSignatureRule]

    public init(signatures: [TechStackSignatureRule] = BundledTechStackCatalogLoader.defaultSignatures) {
        self.signatures = signatures
    }

    public func scanTechStack(
        projectRootURL: URL,
        importCountsByModule: [String: Int],
        fileManager: FileManager = .default
    ) -> [TechStackItemDescriptor] {
        let inventory = collectWorkspaceInventory(in: projectRootURL, fileManager: fileManager)
        let manifestPackages = TechStackManifestDependencyExtractor.extractPackages(from: inventory.manifestContents)
        let packagesByID = Dictionary(uniqueKeysWithValues: manifestPackages.map { ($0.id, $0) })

        var detected: [TechStackItemDescriptor] = []
        var consumedImports: Set<String> = []
        var consumedPkgIDs: Set<String> = []

        for rule in signatures {
            if let match = matchRule(rule, inventory: inventory, importCounts: importCountsByModule, packagesByID: packagesByID) {
                detected.append(TechStackItemDescriptor(id: rule.id, name: rule.name, category: rule.category, evidenceSummary: match.evidence))
                consumedImports.formUnion(match.matchedImports)
                consumedPkgIDs.formUnion(match.matchedPackageIDs)
            }
        }

        for pkg in manifestPackages where !consumedPkgIDs.contains(pkg.id) {
            detected.append(
                TechStackItemDescriptor(
                    id: "\(TechStackTokens.packageIDPrefix)\(pkg.id)",
                    name: pkg.displayName,
                    category: .dependency,
                    evidenceSummary: pkg.formattedEvidence
                )
            )
        }

        for (moduleName, count) in importCountsByModule where count > 0 && !consumedImports.contains(moduleName) {
            guard !moduleName.contains(TechStackTokens.underscoreMarker) else { continue }
            let suffix = count == 1 ? TechStackTokens.singleFileEvidenceSuffix : TechStackTokens.filesEvidenceSuffix
            detected.append(
                TechStackItemDescriptor(
                    id: "\(TechStackTokens.importIDPrefix)\(moduleName.lowercased())",
                    name: moduleName,
                    category: .systemFramework,
                    evidenceSummary: "\(TechStackTokens.importsEvidencePrefix)\(moduleName) (\(count)\(suffix))"
                )
            )
        }

        return detected.sorted { ($0.category.sortOrder, $0.name) < ($1.category.sortOrder, $1.name) }
    }

    private struct WorkspaceInventory {
        var extensionCounts: [String: Int] = [:]
        var filenames: Set<String> = []
        var relativePaths: Set<String> = []
        var manifestContents: [String: String] = [:]
    }

    private struct RuleMatchResult {
        let evidence: String
        let matchedImports: [String]
        let matchedPackageIDs: [String]
    }

    private func collectWorkspaceInventory(in rootURL: URL, fileManager: FileManager) -> WorkspaceInventory {
        var inv = WorkspaceInventory()
        let stdRoot = rootURL.standardizedFileURL.path
        let prefix = stdRoot.hasSuffix(SandboxTokens.pathSeparator) ? stdRoot : stdRoot + SandboxTokens.pathSeparator
        guard let enumerator = fileManager.enumerator(
            at: rootURL, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey], options: []
        ) else { return inv }

        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if AgentToolTokens.ignoredSearchDirectories.contains(name) { enumerator.skipDescendants(); continue }
            let relPath = url.standardizedFileURL.path.replacingOccurrences(of: prefix, with: "")
            inv.relativePaths.insert(relPath)
            inv.filenames.insert(name)
            let ext = url.pathExtension.lowercased()
            if !ext.isEmpty { inv.extensionCounts[ext, default: 0] += 1 }
            if TechStackTokens.manifestFileNames.contains(name), let text = try? String(contentsOf: url, encoding: .utf8) {
                inv.manifestContents[relPath] = text
            }
        }
        return inv
    }

    private func matchRule(
        _ rule: TechStackSignatureRule,
        inventory: WorkspaceInventory,
        importCounts: [String: Int],
        packagesByID: [String: DiscoveredManifestPackage]
    ) -> RuleMatchResult? {
        let matchedImports = rule.imports.filter { (importCounts[$0] ?? 0) > 0 }
        let matchedPkgIDs = rule.packageKeywords.map { $0.lowercased() }.filter { packagesByID[$0] != nil }

        if let firstImport = matchedImports.first, let count = importCounts[firstImport] {
            let suffix = count == 1 ? TechStackTokens.singleFileEvidenceSuffix : TechStackTokens.filesEvidenceSuffix
            if let pkgID = matchedPkgIDs.first ?? (packagesByID[rule.id] != nil ? rule.id : nil), let pkg = packagesByID[pkgID] {
                return RuleMatchResult(
                    evidence: "\(pkg.formattedEvidence)\(TechStackTokens.bulletSeparator)\(TechStackTokens.importsEvidencePrefix)\(firstImport)",
                    matchedImports: matchedImports, matchedPackageIDs: [pkgID]
                )
            }
            return RuleMatchResult(
                evidence: "\(TechStackTokens.importsEvidencePrefix)\(firstImport) (\(count)\(suffix))",
                matchedImports: matchedImports, matchedPackageIDs: matchedPkgIDs
            )
        }
        for keyword in rule.packageKeywords {
            if let pkg = packagesByID[keyword.lowercased()] {
                return RuleMatchResult(evidence: pkg.formattedEvidence, matchedImports: [], matchedPackageIDs: [pkg.id])
            }
            if inventory.manifestContents.values.contains(where: { $0.localizedCaseInsensitiveContains(keyword) }) {
                return RuleMatchResult(evidence: "\(TechStackTokens.manifestEvidencePrefix)\(keyword)", matchedImports: [], matchedPackageIDs: [])
            }
        }
        let extCount = rule.extensions.reduce(0) { $0 + (inventory.extensionCounts[$1.lowercased()] ?? 0) }
        if extCount > 0 {
            let suffix = extCount == 1 ? TechStackTokens.singleFileEvidenceSuffix : TechStackTokens.filesEvidenceSuffix
            return RuleMatchResult(evidence: "\(extCount)\(suffix)", matchedImports: [], matchedPackageIDs: [])
        }
        if let matchedFile = rule.filenames.first(where: { inventory.filenames.contains($0) }) {
            return RuleMatchResult(evidence: matchedFile, matchedImports: [], matchedPackageIDs: [])
        }
        if let matchedSuffix = rule.pathSuffixes.first(where: { suffix in
            inventory.relativePaths.contains(where: { $0.hasSuffix(suffix) || $0.contains(suffix) })
        }) {
            return RuleMatchResult(evidence: matchedSuffix, matchedImports: [], matchedPackageIDs: [])
        }
        return nil
    }
}
