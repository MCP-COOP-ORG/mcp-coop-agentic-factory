//
//  ThemeType.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//

import Foundation

public enum ThemeType: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case warmGraphite = "warmGraphite"
    case light = "light"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system:
            return "System Auto"
        case .warmGraphite:
            return "Warm Graphite (Dark)"
        case .light:
            return "Light Minimal"
        }
    }
}
