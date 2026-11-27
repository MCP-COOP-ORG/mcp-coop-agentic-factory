// ABOUTME: FeatureOrchestration/Telemetry/TelemetryNestedBarLayout.swift
// ROLE: Чистый расчёт вложенных слоёв столбиков графика от базовой линии 0 и hit-testing по координате Y.
// BOUNDARIES: Чистая математика поверх Domain/PresentationState без SwiftUI, Swift Charts и I/O.
// CONTEXT: Выделено из TelemetryChartThemeMapper для соблюдения SRP: отделяет геометрию слоёв графика от цветовой темы.

import Domain
import Foundation
import PresentationState

/// Тип слоя вложенного столбика графика: суммарный фон или конкретная серия.
enum TelemetryBarLayerKind: Sendable, Equatable {
    case total(totalTokens: Int)
    case segment(TelemetryBarSegment)
}

/// Слой вложенного столбика графика от базовой линии `0` до значения `value`.
struct TelemetryNestedBarLayer: Identifiable, Sendable, Equatable {
    let id: String
    let kind: TelemetryBarLayerKind
    let value: Int
}

/// Детерминированный расчёт слоёв вложенных столбиков и определение слоя под курсором.
enum TelemetryNestedBarLayout {
    private enum Tokens {
        static let totalLayerID = "__total__"
    }

    /// Строит слои вложенных подмножеств от `0` (при 2+ сегментах добавляет `Total` на задний план).
    static func layers(for segments: [TelemetryBarSegment]) -> [TelemetryNestedBarLayer] {
        let nonZero = segments.filter { $0.tokens > 0 }
        guard !nonZero.isEmpty else { return [] }
        let sorted = nonZero.sorted { lhs, rhs in
            if lhs.tokens != rhs.tokens {
                return lhs.tokens > rhs.tokens
            }
            return lhs.seriesKey < rhs.seriesKey
        }
        if sorted.count == 1, let single = sorted.first {
            return [TelemetryNestedBarLayer(
                id: single.id,
                kind: .segment(single),
                value: single.tokens
            )]
        }

        var result: [TelemetryNestedBarLayer] = []
        result.reserveCapacity(sorted.count + 1)
        let totalTokens = sorted.reduce(0) { $0 + $1.tokens }
        result.append(TelemetryNestedBarLayer(
            id: Tokens.totalLayerID,
            kind: .total(totalTokens: totalTokens),
            value: totalTokens
        ))
        for segment in sorted {
            result.append(TelemetryNestedBarLayer(
                id: segment.id,
                kind: .segment(segment),
                value: segment.tokens
            ))
        }
        return result
    }

    /// Определяет видимый слой столбика по координате Y (проверка от переднего слоя к заднему).
    static func layerAt(yValue: Double, in segments: [TelemetryBarSegment]) -> TelemetryNestedBarLayer? {
        guard yValue >= 0 else { return nil }
        let barLayers = layers(for: segments)
        for layer in barLayers.reversed() where yValue <= Double(layer.value) {
            return layer
        }
        return nil
    }
}
