//
//  ObsidianGraphBridgeService.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph
//  Служба спайки графа контекста с Obsidian: Deep Links obsidian:// и синхронизация graph.json (AC-8 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Системные константы конфигурации визуализатора Obsidian Graph View (`AC-8`).
nonisolated private enum ObsidianGraphTokens: Sendable {
    static let showArrowKey = "showArrow"
    static let colorGroupsKey = "colorGroups"
    static let queryKey = "query"
    static let colorKey = "color"
    static let alphaKey = "a"
    static let rgbKey = "rgb"

    static let queryIndex = "path:index.md"
    static let queryModules = "path:entities/modules"
    static let queryContracts = "path:entities/contracts"
    static let queryDecisions = "path:entities/decisions"

    static let rgbIndex = 14_716_730
    static let rgbModules = 5_814_783
    static let rgbContracts = 4_057_802
    static let rgbDecisions = 16_753_920
    static let defaultAlpha = 1
}

/// Сервис синхронизации настроек графа и формирования Deep Link для Obsidian (`AC-8`).
nonisolated public struct ObsidianGraphBridgeService: Sendable {
    public init() {}

    /// Формирует системный Deep Link для открытия Markdown-файла в приложении Obsidian (`AC-8`).
    public static func obsidianOpenURL(forCanonicalFilePath path: String) -> URL? {
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "\(ContextGraphTokens.obsidianOpenURLPrefix)\(encoded)")
    }

    /// Проверяет наличие папки `.context/.obsidian/` и обновляет `graph.json` с подсветкой слоёв онтологии (`AC-8`).
    public func synchronizeObsidianGraphConfigIfNeeded(in contextDirectoryURL: URL, fileManager: FileManager = .default) {
        let obsidianDirURL = contextDirectoryURL.appendingPathComponent(ContextGraphTokens.obsidianFolderName, isDirectory: true)
        guard fileManager.fileExists(atPath: obsidianDirURL.path) else { return }

        let configFileURL = obsidianDirURL.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName)
        var config: [String: Any] = [:]
        if let data = try? Data(contentsOf: configFileURL),
           let existing = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            config = existing
        }

        config[ObsidianGraphTokens.showArrowKey] = true
        config[ObsidianGraphTokens.colorGroupsKey] = makeDefaultColorGroups()

        guard let outputData = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? outputData.write(to: configFileURL, options: .atomic)
    }

    private func makeDefaultColorGroups() -> [[String: Any]] {
        [
            makeGroup(query: ObsidianGraphTokens.queryIndex, rgb: ObsidianGraphTokens.rgbIndex),
            makeGroup(query: ObsidianGraphTokens.queryModules, rgb: ObsidianGraphTokens.rgbModules),
            makeGroup(query: ObsidianGraphTokens.queryContracts, rgb: ObsidianGraphTokens.rgbContracts),
            makeGroup(query: ObsidianGraphTokens.queryDecisions, rgb: ObsidianGraphTokens.rgbDecisions)
        ]
    }

    private func makeGroup(query: String, rgb: Int) -> [String: Any] {
        [
            ObsidianGraphTokens.queryKey: query,
            ObsidianGraphTokens.colorKey: [
                ObsidianGraphTokens.alphaKey: ObsidianGraphTokens.defaultAlpha,
                ObsidianGraphTokens.rgbKey: rgb
            ]
        ]
    }
}
