//
//  InfoTileKindStyle.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Визуальная идентичность плитки: акцентный цвет темы для каждого `InfoTileKind` и иконка для каждой `InfoTileTagCategory` (Single Source of Truth / Zero Magic)
//

import SwiftUI

extension InfoTileKind {
    /// Акцентный цвет типа сущности из активной темы (одинаково читается в тёмной и светлой теме).
    func accentColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .agent: theme.statusInfo
        case .hook: theme.accentViolet
        case .mcp: theme.statusWarning
        case .model, .telemetry: theme.accentTeal
        case .skill: theme.statusSuccess
        case .context, .generic: theme.textSecondary
        }
    }
}

extension InfoTileTagCategory {
    /// SF Symbol категории чипа-тега.
    var systemImage: String {
        switch self {
        case .scopeLocal: AppSymbols.tileTagScopeLocal
        case .scopeGlobal: AppSymbols.tileTagScopeGlobal
        case .skills: AppSymbols.tileTagSkills
        case .hooks: AppSymbols.tileTagHooks
        case .mcp: AppSymbols.tileTagMCP
        case .scripts: AppSymbols.tileTagScripts
        case .events: AppSymbols.tileTagEvents
        case .commands: AppSymbols.tileTagCommands
        case .resources: AppSymbols.tileTagResources
        case .tokens: AppSymbols.tileTagTokens
        case .inputTokens: AppSymbols.tileTagInputTokens
        case .cachedTokens: AppSymbols.tileTagCachedTokens
        case .outputTokens: AppSymbols.tileTagOutputTokens
        case .duration: AppSymbols.tileTagDuration
        case .rules: AppSymbols.tileTagRules
        case .suites: AppSymbols.tileTagSuites
        case .files: AppSymbols.tileTagFiles
        case .modules: AppSymbols.tileTagModules
        case .models: AppSymbols.tileTagModels
        case .relations: AppSymbols.tileTagRelations
        case .symbols: AppSymbols.tileTagSymbols
        }
    }
}
