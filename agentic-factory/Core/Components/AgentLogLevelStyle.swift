//
//  AgentLogLevelStyle.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единые SF Symbol и семантический цвет уровня лога (`AgentLogLevel`) для переиспользования в инспекторе логов и в статус-индикаторе плитки (`InfoTileStatus`) (Single Source of Truth / DRY)
//

import SwiftUI

extension AgentLogLevel {
    /// SF Symbol уровня лога.
    public var systemImage: String {
        switch self {
        case .success: AppSymbols.logSuccess
        case .info: AppSymbols.logInfo
        case .warning: AppSymbols.logWarning
        case .error: AppSymbols.logError
        }
    }

    /// Семантический цвет уровня лога из текущей темы (`WarmGraphiteTheme` / `LightTheme`).
    public func statusColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .success: theme.statusSuccess
        case .info: theme.statusInfo
        case .warning: theme.statusWarning
        case .error: theme.statusError
        }
    }
}

extension InfoTileStatus {
    /// Соответствие статуса плитки уровню лога: иконки и цвета берутся из единого источника `AgentLogLevel`.
    private var logLevel: AgentLogLevel {
        switch self {
        case .warning: .warning
        case .error: .error
        }
    }

    var systemImage: String { logLevel.systemImage }

    func statusColor(in theme: any ThemePalette) -> Color {
        logLevel.statusColor(in: theme)
    }
}
