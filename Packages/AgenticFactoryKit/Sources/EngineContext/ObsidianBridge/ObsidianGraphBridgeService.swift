// ABOUTME: EngineContext/ObsidianBridge/ObsidianGraphBridgeService.swift
// ROLE: Опциональная синхронизация конфигурации визуализатора Obsidian (.obsidian/graph.json) по SCHEMA.md v3.0 и Deep Links.
// BOUNDARIES: Запрещены импорты AppKit/NSWorkspace, создание папки .obsidian с нуля и обращения к UI-слою.
// CONTEXT: .context/entities/modules/mod-engine-context.md

import Domain
package import Foundation

/// Канонические константы схемы `.obsidian/graph.json` (`SCHEMA.md v3.0`, разделяется между мостом и валидатором).
package enum ObsidianGraphConfigSpec: Sendable {
    package static let showArrowKey = "showArrow"
    package static let showTagsKey = "showTags"
    package static let showOrphansKey = "showOrphans"
    package static let colorGroupsKey = "colorGroups"
    package static let queryKey = "query"
    package static let colorKey = "color"
    package static let alphaKey = "a"
    package static let rgbKey = "rgb"
    package static let repelStrengthKey = "repelStrength"
    package static let linkDistanceKey = "linkDistance"
    package static let linkStrengthKey = "linkStrength"
    package static let centerStrengthKey = "centerStrength"
    package static let textFadeMultiplierKey = "textFadeMultiplier"
    package static let defaultAlpha = 1
    package static let defaultRepelStrength = 10
    package static let defaultLinkDistance = 250
    package static let defaultLinkStrength = 1
    package static let defaultCenterStrength = 0.52
    package static let defaultTextFadeMultiplier = -2

    package static let expectedColorGroups: [(query: String, rgb: Int)] = [
        ("path:index.md", 16_726_832),
        ("path:entities/systems", 10_181_046),
        ("path:entities/modules", 5_814_783),
        ("path:entities/contracts", 4_057_802),
        ("path:entities/workflows", 2_201_331),
        ("path:entities/decisions", 16_753_920)
    ]

    /// Проверяет соответствие существующего `graph.json` инвариантам `SCHEMA.md v3.0`.
    package static func isCompliantGraphConfig(at configFileURL: URL, fileManager: FileManager) -> Bool {
        guard fileManager.fileExists(atPath: configFileURL.path),
              let data = try? Data(contentsOf: configFileURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return false
        }
        guard json[showArrowKey] as? Bool == true,
              json[showTagsKey] as? Bool == false,
              json[showOrphansKey] as? Bool == false,
              let groups = json[colorGroupsKey] as? [[String: Any]] else {
            return false
        }
        let actualQueries = groups.compactMap { $0[queryKey] as? String }
        let expectedQueries = expectedColorGroups.map(\.query)
        return actualQueries == expectedQueries
    }
}

/// Опциональный сервис синхронизации настроек графа и формирования Deep Link для приложения Obsidian.
package struct ObsidianGraphBridgeService: Sendable {
    package init() {}

    /// Формирует канонический Deep Link `obsidian://open?path=...` для открытия Markdown-узла.
    package static func obsidianOpenURL(forCanonicalFilePath path: String) -> URL? {
        ContextGraphTokens.obsidianOpenURL(forCanonicalFilePath: path)
    }

    /// Только если директория `.obsidian/` уже существует, синхронизирует `graph.json` с правилами `SCHEMA.md v3.0`.
    package func synchronizeObsidianGraphConfigIfNeeded(
        in contextDirectoryURL: URL,
        fileManager: FileManager = .default
    ) {
        let obsidianDirURL = contextDirectoryURL.appendingPathComponent(
            ContextGraphTokens.obsidianFolderName,
            isDirectory: true
        )
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: obsidianDirURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return
        }

        let configFileURL = obsidianDirURL.appendingPathComponent(ContextGraphTokens.obsidianGraphConfigFileName)
        var config: [String: Any] = [:]
        if let data = try? Data(contentsOf: configFileURL),
           let existing = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            config = existing
        }

        config[ObsidianGraphConfigSpec.showArrowKey] = true
        config[ObsidianGraphConfigSpec.showTagsKey] = false
        config[ObsidianGraphConfigSpec.showOrphansKey] = false
        config[ObsidianGraphConfigSpec.colorGroupsKey] = makeDefaultColorGroups()
        if config[ObsidianGraphConfigSpec.repelStrengthKey] == nil {
            config[ObsidianGraphConfigSpec.repelStrengthKey] = ObsidianGraphConfigSpec.defaultRepelStrength
        }
        if config[ObsidianGraphConfigSpec.linkDistanceKey] == nil {
            config[ObsidianGraphConfigSpec.linkDistanceKey] = ObsidianGraphConfigSpec.defaultLinkDistance
        }
        if config[ObsidianGraphConfigSpec.linkStrengthKey] == nil {
            config[ObsidianGraphConfigSpec.linkStrengthKey] = ObsidianGraphConfigSpec.defaultLinkStrength
        }
        if config[ObsidianGraphConfigSpec.centerStrengthKey] == nil {
            config[ObsidianGraphConfigSpec.centerStrengthKey] = ObsidianGraphConfigSpec.defaultCenterStrength
        }
        if config[ObsidianGraphConfigSpec.textFadeMultiplierKey] == nil {
            config[ObsidianGraphConfigSpec.textFadeMultiplierKey] = ObsidianGraphConfigSpec.defaultTextFadeMultiplier
        }

        guard let outputData = try? JSONSerialization.data(
            withJSONObject: config,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            return
        }
        try? outputData.write(to: configFileURL, options: .atomic)
    }

    private func makeDefaultColorGroups() -> [[String: Any]] {
        ObsidianGraphConfigSpec.expectedColorGroups.map { entry in
            [
                ObsidianGraphConfigSpec.queryKey: entry.query,
                ObsidianGraphConfigSpec.colorKey: [
                    ObsidianGraphConfigSpec.alphaKey: ObsidianGraphConfigSpec.defaultAlpha,
                    ObsidianGraphConfigSpec.rgbKey: entry.rgb
                ]
            ]
        }
    }
}
