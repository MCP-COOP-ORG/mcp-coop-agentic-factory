// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs.swift
// ROLE: Корневое пространство имён стабильных accessibility-идентификаторов, нормализатор слагов и ID Smoke-стенда.
// BOUNDARIES: Запрещены идентификаторы старого трёхоконного монолита до утверждения экранов редизайна Фазы 3B/4B.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Слайс 3A.1)

import Foundation

/// Единый реестр детерминированных `accessibilityIdentifier` для UI-автотестов и диагностических экранов.
package enum AppAccessibilityIDs {
    private enum Tokens {
        static let rootPrefix = "af"
        static let dotSeparator = "."
        static let slugHyphen: Character = "-"
        static let fallbackComponent = "item"
        static let smokeScope = "smoke"
        static let rootContainerComponent = "rootContainer"
        static let languageSegmentEnglishComponent = "languageSegment.en"
        static let languageSegmentRussianComponent = "languageSegment.ru"
        static let languageSegmentSystemComponent = "languageSegment.system"
        static let createScratchButtonComponent = "createScratchButton"
        static let metricsSummaryLabelComponent = "metricsSummaryLabel"
        static let activeLocaleLabelComponent = "activeLocaleLabel"
        static let sessionRowComponent = "sessionRow"
    }

    /// Преобразует произвольную строку в детерминированный ASCII-слаг (`a-z0-9-`) для параметризованных идентификаторов.
    package static func sanitizedComponent(_ raw: String) -> String {
        var result = String()
        result.reserveCapacity(raw.utf8.count)
        var previousWasHyphen = false

        for scalar in raw.lowercased().unicodeScalars {
            let isASCIIAlphaNumeric =
                (scalar.value >= 0x61 && scalar.value <= 0x7A) ||
                (scalar.value >= 0x30 && scalar.value <= 0x39)
            if isASCIIAlphaNumeric {
                result.unicodeScalars.append(scalar)
                previousWasHyphen = false
            } else if !result.isEmpty && !previousWasHyphen {
                result.append(Tokens.slugHyphen)
                previousWasHyphen = true
            }
        }

        if result.last == Tokens.slugHyphen {
            result.removeLast()
        }
        return result.isEmpty ? Tokens.fallbackComponent : result
    }

    /// Собирает составной идентификатор вида `af.<scope>.<component>[.<sanitizedItem>]`.
    package static func scopedID(_ scope: String, _ component: String, item: String? = nil) -> String {
        let base = [Tokens.rootPrefix, scope, component].joined(separator: Tokens.dotSeparator)
        guard let item else { return base }
        return base + Tokens.dotSeparator + sanitizedComponent(item)
    }

    /// Стабильные идентификаторы технического Smoke-экрана Фазы 3A.
    package enum Smoke {
        package static let rootContainer = scopedID(Tokens.smokeScope, Tokens.rootContainerComponent)
        package static let languageSegmentEnglish = scopedID(Tokens.smokeScope, Tokens.languageSegmentEnglishComponent)
        package static let languageSegmentRussian = scopedID(Tokens.smokeScope, Tokens.languageSegmentRussianComponent)
        package static let languageSegmentSystem = scopedID(Tokens.smokeScope, Tokens.languageSegmentSystemComponent)
        package static let createScratchButton = scopedID(Tokens.smokeScope, Tokens.createScratchButtonComponent)
        package static let metricsSummaryLabel = scopedID(Tokens.smokeScope, Tokens.metricsSummaryLabelComponent)
        package static let activeLocaleLabel = scopedID(Tokens.smokeScope, Tokens.activeLocaleLabelComponent)

        package static func sessionRow(_ sessionID: String) -> String {
            scopedID(Tokens.smokeScope, Tokens.sessionRowComponent, item: sessionID)
        }
    }
}
