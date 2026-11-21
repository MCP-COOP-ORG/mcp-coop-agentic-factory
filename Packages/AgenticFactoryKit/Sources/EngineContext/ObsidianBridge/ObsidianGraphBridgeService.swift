// ABOUTME: EngineContext/ObsidianBridge/ObsidianGraphBridgeService.swift
// ROLE: Опциональная синхронизация конфигурации визуализатора Obsidian (.obsidian/graph.json) по SCHEMA.md v3.0 и Deep Links.
// BOUNDARIES: Запрещены импорты AppKit/NSWorkspace, создание папки .obsidian с нуля и обращения к UI-слою.
// CONTEXT: .context/entities/modules/mod-engine-context.md

package import Foundation
import Domain

/// Канонические константы схемы `.obsidian/graph.json` (`SCHEMA.md v3.0`, разделяется между мостом и валидатором).
enum ObsidianGraphConfigSpec: Sendable {
    static let showArrowKey = "showArrow"
    static let showTagsKey = "showTags"
    static let showOrphansKey = "showOrphans"
    static let colorGroupsKey = "colorGroups"
    static let queryKey = "query"
    static let colorKey = "color"
    static let alphaKey = "a"
    static let rgbKey = "rgb"
    static let repelStrengthKey = "repelStrength"
    static let linkDistanceKey = "linkDistance"
    static let linkStrengthKey = "linkStrength"
    static let centerStrengthKey = "centerStrength"
    static let textFadeMultiplierKey = "textFadeMultiplier"
    static let defaultAlpha = 1
    static let defaultRepelStrength = 10
    static let defaultLinkDistance = 250
    static let defaultLinkStrength = 1
    static let defaultCenterStrength = 0.52
    static let defaultTextFadeMultiplier = -2

    private enum ColorGroupRGB {
        static let index = 16_726_832
        static let systems = 10_181_046
        static let modules = 5_814_783
        static let contracts = 4_057_802
        static let workflows = 2_201_331
        static let decisions = 16_753_920
    }

    static let expectedColorGroups: [(query: String, rgb: Int)] = [
        ("path:index.md", ColorGroupRGB.index),
        ("path:entities/systems", ColorGroupRGB.systems),
        ("path:entities/modules", ColorGroupRGB.modules),
        ("path:entities/contracts", ColorGroupRGB.contracts),
        ("path:entities/workflows", ColorGroupRGB.workflows),
        ("path:entities/decisions", ColorGroupRGB.decisions)
    ]

    /// Проверяет соответствие существующего `graph.json` инвариантам `SCHEMA.md v3.0`.
    static func isCompliantGraphConfig(at configFileURL: URL, fileManager: FileManager) -> Bool {
        guard fileManager.fileExists(atPath: configFileURL.path),
              let data = try? Data(contentsOf: configFileURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              json[showArrowKey] as? Bool == true,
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
    // periphery:ignore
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
        // Указатель на локальный ObjCBool валиден только на время синхронного вызова FileManager.
        guard unsafe fileManager.fileExists(atPath: obsidianDirURL.path, isDirectory: &isDirectory),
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
