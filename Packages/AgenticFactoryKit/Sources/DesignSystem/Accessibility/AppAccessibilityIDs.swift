// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs.swift
// ROLE: Корневое пространство имён стабильных accessibility-идентификаторов, нормализатор слагов и ID Smoke-стенда.
// BOUNDARIES: Запрещены нетипизированные строковые литералы в UI-компонентах в обход scopedID; pure nonisolated enum.
// CONTEXT: Единый корень иерархии доступности DesignSystem, используемый во всех функциональных фичах и UI-тестах.

import Foundation

/// Единый реестр детерминированных `accessibilityIdentifier` для UI-автотестов и диагностических экранов.
package enum AppAccessibilityIDs {
    private enum Tokens {
        static let rootPrefix = "af"
        static let dotSeparator = "."
        static let slugHyphen: Character = "-"
        static let fallbackComponent = "item"
        static let asciiLowerA: UInt32 = 0x61
        static let asciiLowerZ: UInt32 = 0x7A
        static let asciiZero: UInt32 = 0x30
        static let asciiNine: UInt32 = 0x39
    }

    /// Преобразует произвольную строку в детерминированный ASCII-слаг (`a-z0-9-`) для параметризованных
    /// идентификаторов.
    package static func sanitizedComponent(_ raw: String) -> String {
        var result = String()
        result.reserveCapacity(raw.utf8.count)
        var previousWasHyphen = false

        for scalar in raw.lowercased().unicodeScalars {
            let isASCIIAlphaNumeric =
                (scalar.value >= Tokens.asciiLowerA && scalar.value <= Tokens.asciiLowerZ) ||
                (scalar.value >= Tokens.asciiZero && scalar.value <= Tokens.asciiNine)
            if isASCIIAlphaNumeric {
                result.unicodeScalars.append(scalar)
                previousWasHyphen = false
            } else if !result.isEmpty, !previousWasHyphen {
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
}
