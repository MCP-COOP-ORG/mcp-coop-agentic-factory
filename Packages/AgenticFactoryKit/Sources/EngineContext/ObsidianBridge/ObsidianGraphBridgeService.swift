// ABOUTME: EngineContext/ObsidianBridge/ObsidianGraphBridgeService.swift
// ROLE: Синхронизация конфигурации визуализатора Obsidian (.obsidian/graph.json) и генерация Deep Links.
// BOUNDARIES: Запрещены импорты AppKit/NSWorkspace, обращения к UI-слою и AppStrings.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

import Domain
package import Foundation

private enum ObsidianGraphTokens: Sendable {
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

/// Сервис синхронизации настроек графа и формирования Deep Link для приложения Obsidian.
package struct ObsidianGraphBridgeService: Sendable {
    package init() {}

    /// Формирует канонический Deep Link `obsidian://open?path=...` для открытия Markdown-узла.
    package static func obsidianOpenURL(forCanonicalFilePath path: String) -> URL? {
        ContextGraphTokens.obsidianOpenURL(forCanonicalFilePath: path)
    }

    /// При наличии директории `.obsidian/` обновляет `graph.json` цветовыми группами слоёв онтологии.
    package func synchronizeObsidianGraphConfigIfNeeded(
        in contextDirectoryURL: URL,
        fileManager: FileManager = .default
    ) {
        let obsidianDirURL = contextDirectoryURL.appendingPathComponent(
            ContextGraphTokens.obsidianFolderName,
            isDirectory: true
        )
        guard fileManager.fileExists(atPath: obsidianDirURL.path) else { return }

        let configFileURL = obsidianDirURL.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName)
        var config: [String: Any] = [:]
        if let data = try? Data(contentsOf: configFileURL),
           let existing = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            config = existing
        }

        config[ObsidianGraphTokens.showArrowKey] = true
        config[ObsidianGraphTokens.colorGroupsKey] = makeDefaultColorGroups()

        guard let outputData = try? JSONSerialization.data(
            withJSONObject: config,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            return
        }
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
