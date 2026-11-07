//
//  TechStackManifestDependencyExtractor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph/TechStack
//  Open-World парсер прямых зависимостей и версий из Package.resolved и package.json без белого списка (OCP / SRP / Sendable / Zero Magic)
//

import Foundation

/// Дескриптор пакета, извлечённого напрямую из lock/manifest файла (`Package.resolved`, `package.json`).
nonisolated public struct DiscoveredManifestPackage: Sendable, Equatable, Hashable {
    public let id: String
    public let displayName: String
    public let version: String?
    public let sourceFileName: String

    public var formattedEvidence: String {
        if let version, !version.isEmpty {
            return "\(sourceFileName) \(TechStackTokens.versionPrefix)\(version)"
        }
        return sourceFileName
    }
}

/// Извлекает полный список установленных пакетов напрямую из `Package.resolved` (v1/v2/v3) и `package.json`.
nonisolated public enum TechStackManifestDependencyExtractor: Sendable {
    public static func extractPackages(from manifestContentsByPath: [String: String]) -> [DiscoveredManifestPackage] {
        var byLowerID: [String: DiscoveredManifestPackage] = [:]

        for (relPath, content) in manifestContentsByPath {
            let fileName = URL(fileURLWithPath: relPath).lastPathComponent
            guard let data = content.data(using: .utf8),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }

            if fileName == TechStackTokens.packageResolvedName {
                for pkg in parseSwiftPackageResolved(json: json) {
                    byLowerID[pkg.id] = pkg
                }
            } else if fileName == TechStackTokens.packageJSONName {
                for pkg in parseNodePackageJSON(json: json) {
                    if byLowerID[pkg.id] == nil { byLowerID[pkg.id] = pkg }
                }
            }
        }
        return byLowerID.values.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private static func parseSwiftPackageResolved(json: [String: Any]) -> [DiscoveredManifestPackage] {
        let rawPins: [[String: Any]]
        if let directPins = json[TechStackTokens.pinsKey] as? [[String: Any]] {
            rawPins = directPins
        } else if let objectDict = json[TechStackTokens.objectKey] as? [String: Any],
                  let v1Pins = objectDict[TechStackTokens.pinsKey] as? [[String: Any]] {
            rawPins = v1Pins
        } else {
            return []
        }

        return rawPins.compactMap { pin in
            let identity = (pin[TechStackTokens.identityKey] as? String) ?? ""
            let location = (pin[TechStackTokens.locationKey] as? String) ?? ""
            let repoName = extractRepoDisplayName(from: location, fallbackIdentity: identity)
            guard !repoName.isEmpty else { return nil }
            let cleanID = (identity.isEmpty ? repoName : identity).lowercased()
            let state = pin[TechStackTokens.stateKey] as? [String: Any]
            let version = (state?[TechStackTokens.versionKey] as? String) ?? (state?[TechStackTokens.branchKey] as? String)
            return DiscoveredManifestPackage(
                id: cleanID,
                displayName: repoName,
                version: version,
                sourceFileName: TechStackTokens.packageResolvedName
            )
        }
    }

    private static func parseNodePackageJSON(json: [String: Any]) -> [DiscoveredManifestPackage] {
        var results: [DiscoveredManifestPackage] = []
        let sections = [TechStackTokens.dependenciesKey, TechStackTokens.devDependenciesKey]
        for key in sections {
            guard let deps = json[key] as? [String: String] else { continue }
            for (name, rawVersion) in deps {
                let cleanID = name.lowercased()
                results.append(
                    DiscoveredManifestPackage(
                        id: cleanID,
                        displayName: name,
                        version: rawVersion,
                        sourceFileName: TechStackTokens.packageJSONName
                    )
                )
            }
        }
        return results
    }

    private static func extractRepoDisplayName(from location: String, fallbackIdentity: String) -> String {
        guard let lastComponent = location.split(separator: Character(SandboxTokens.pathSeparator)).last.map(String.init),
              !lastComponent.isEmpty else {
            return fallbackIdentity
        }
        if lastComponent.lowercased().hasSuffix(TechStackTokens.gitSuffix) {
            return String(lastComponent.dropLast(TechStackTokens.gitSuffix.count))
        }
        return lastComponent
    }
}
