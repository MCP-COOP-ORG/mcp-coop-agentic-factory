// ABOUTME: DesignSystem/Tokens/DSTelemetryPalette.swift
// ROLE: Откалиброванная для Light и Dark/WarmGraphite тем палитра обсерватории телеметрии (кольца, 8 серий графика, контуры).
// BOUNDARIES: Чистые цветовые токены DesignSystem без логики расчётов и зависимостей от Feature*.
// CONTEXT: Исключает хардкод цветов в FeatureOrchestration и устраняет зелёный монохром в Telemetry Observatory.

package import SwiftUI

/// Семантическая палитра обсерватории телеметрии для светлой и тёмной тем.
package struct DSTelemetryPalette: Sendable, Equatable {
    private enum DarkHex {
        static let ringOuterNormal: UInt32 = 0x0A84FF
        static let ringOuterWarning: UInt32 = 0xFF9F0A
        static let ringOuterCritical: UInt32 = 0xFF453A
        static let ringMiddleContext: UInt32 = 0x5AC8FA
        static let ringInnerCache: UInt32 = 0xBF5AF2
        static let savingsAccent: UInt32 = 0x30D158

        static let seriesBlue: UInt32 = 0x0A84FF
        static let seriesViolet: UInt32 = 0xBF5AF2
        static let seriesAmber: UInt32 = 0xFF9F0A
        static let seriesRose: UInt32 = 0xFF375F
        static let seriesCyan: UInt32 = 0x5AC8FA
        static let seriesEmerald: UInt32 = 0x30D158
        static let seriesIndigo: UInt32 = 0x7D7AFF
        static let seriesGold: UInt32 = 0xFFD60A

        static let series: [UInt32] = [
            seriesBlue,
            seriesViolet,
            seriesAmber,
            seriesRose,
            seriesCyan,
            seriesEmerald,
            seriesIndigo,
            seriesGold
        ]
    }

    private enum LightHex {
        static let ringOuterNormal: UInt32 = 0x007AFF
        static let ringOuterWarning: UInt32 = 0xD97706
        static let ringOuterCritical: UInt32 = 0xDC2626
        static let ringMiddleContext: UInt32 = 0x0891B2
        static let ringInnerCache: UInt32 = 0x9333EA
        static let savingsAccent: UInt32 = 0x16A34A

        static let seriesBlue: UInt32 = 0x007AFF
        static let seriesViolet: UInt32 = 0x9333EA
        static let seriesAmber: UInt32 = 0xD97706
        static let seriesRose: UInt32 = 0xE11D48
        static let seriesCyan: UInt32 = 0x0284C7
        static let seriesEmerald: UInt32 = 0x16A34A
        static let seriesIndigo: UInt32 = 0x4F46E5
        static let seriesGold: UInt32 = 0xCA8A04

        static let series: [UInt32] = [
            seriesBlue,
            seriesViolet,
            seriesAmber,
            seriesRose,
            seriesCyan,
            seriesEmerald,
            seriesIndigo,
            seriesGold
        ]
    }

    package let ringOuterNormal: Color
    package let ringOuterWarning: Color
    package let ringOuterCritical: Color
    package let ringMiddleContext: Color
    package let ringInnerCache: Color
    package let savingsAccent: Color
    package let seriesColors: [Color]

    package static let dark = DSTelemetryPalette(
        ringOuterNormal: Color(hex: DarkHex.ringOuterNormal),
        ringOuterWarning: Color(hex: DarkHex.ringOuterWarning),
        ringOuterCritical: Color(hex: DarkHex.ringOuterCritical),
        ringMiddleContext: Color(hex: DarkHex.ringMiddleContext),
        ringInnerCache: Color(hex: DarkHex.ringInnerCache),
        savingsAccent: Color(hex: DarkHex.savingsAccent),
        seriesColors: DarkHex.series.map { Color(hex: $0) }
    )

    package static let light = DSTelemetryPalette(
        ringOuterNormal: Color(hex: LightHex.ringOuterNormal),
        ringOuterWarning: Color(hex: LightHex.ringOuterWarning),
        ringOuterCritical: Color(hex: LightHex.ringOuterCritical),
        ringMiddleContext: Color(hex: LightHex.ringMiddleContext),
        ringInnerCache: Color(hex: LightHex.ringInnerCache),
        savingsAccent: Color(hex: LightHex.savingsAccent),
        seriesColors: LightHex.series.map { Color(hex: $0) }
    )

    /// Пять спокойных цветов для 5 контуров кэширования.
    package func contourColor(at index: Int) -> Color {
        guard !seriesColors.isEmpty else { return ringOuterNormal }
        return seriesColors[abs(index) % seriesColors.count]
    }
}

package extension ThemePalette {
    /// Откалиброванная палитра телеметрии, автоматически согласованная с текущей темой.
    var telemetryPalette: DSTelemetryPalette {
        colorScheme == .dark ? .dark : .light
    }
}
