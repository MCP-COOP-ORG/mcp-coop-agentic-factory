// ABOUTME: CommonFoundation/Formatting/MetricFormatters.swift
// ROLE: Чистые платформо-независимые форматтеры размеров данных, счётчиков токенов, длительностей и дат ISO-8601.
// BOUNDARIES: Запрещены зависимости от UI, AppStrings, Bundle.main и системных языковых бандлов.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Числовые пороги и канонические суффиксы для форматирования метрик.
package enum MetricFormattersTokens: Sendable {
    package static let thousandThreshold = 1000
    package static let millionThreshold = 1_000_000
    package static let billionThreshold = 1_000_000_000

    package static let byteUnitKibi: Int64 = 1024
    package static let byteUnitMebi: Int64 = 1024 * 1024
    package static let byteUnitGibi: Int64 = 1024 * 1024 * 1024

    package static let millisecondsPerSecond = 1000.0
    package static let subSecondThresholdMilliseconds = 1000
    package static let decimalScaleFactor = 10.0
    package static let percentageScaleFactor = 100.0
    package static let maxPercentage = 100

    package static let millionsFormat = "%.1fM"
    package static let thousandsFormat = "%.1fK"
    package static let zeroSecondsLabel = "0s"
    package static let millisecondsSuffix = "ms"
    package static let secondsFormat = "%.1fs"
    package static let zeroTokensPerSecondLabel = "0 tok/s"
    package static let tokensPerSecondFormat = "%.1f tok/s"
    package static let percentSuffix = "%"

    package static let byteUnitB = "B"
    package static let byteUnitKB = "KB"
    package static let byteUnitMB = "MB"
    package static let byteUnitGB = "GB"
    package static let byteDecimalFormat = "%.1f %@"
    package static let byteIntegerFormat = "%lld %@"
    package static let posixLocaleIdentifier = "en_US_POSIX"
}

/// Платформо-независимые чистые форматтеры телеметрии и технических метрик.
package enum MetricFormatters: Sendable {
    private static let posixLocale = Locale(identifier: MetricFormattersTokens.posixLocaleIdentifier)

    /// Форматирует размер в байтах в человекочитаемую строку (B, KB, MB, GB).
    package static func formatByteCount(_ bytes: Int64) -> String {
        let safeBytes = max(0, bytes)
        if safeBytes < MetricFormattersTokens.byteUnitKibi {
            return String(
                format: MetricFormattersTokens.byteIntegerFormat,
                locale: posixLocale,
                safeBytes,
                MetricFormattersTokens.byteUnitB
            )
        }
        if safeBytes < MetricFormattersTokens.byteUnitMebi {
            let kb = Double(safeBytes) / Double(MetricFormattersTokens.byteUnitKibi)
            return String(
                format: MetricFormattersTokens.byteDecimalFormat,
                locale: posixLocale,
                kb,
                MetricFormattersTokens.byteUnitKB
            )
        }
        if safeBytes < MetricFormattersTokens.byteUnitGibi {
            let mb = Double(safeBytes) / Double(MetricFormattersTokens.byteUnitMebi)
            return String(
                format: MetricFormattersTokens.byteDecimalFormat,
                locale: posixLocale,
                mb,
                MetricFormattersTokens.byteUnitMB
            )
        }
        let gb = Double(safeBytes) / Double(MetricFormattersTokens.byteUnitGibi)
        return String(
            format: MetricFormattersTokens.byteDecimalFormat,
            locale: posixLocale,
            gb,
            MetricFormattersTokens.byteUnitGB
        )
    }

    /// Компактно форматирует количество токенов (например: `420`, `1.4K`, `24K`, `1.2M`).
    package static func formatCompactTokens(_ count: Int) -> String {
        let safeCount = max(0, count)
        if safeCount >= MetricFormattersTokens.millionThreshold {
            let millions =
                (Double(safeCount) /
                    (Double(MetricFormattersTokens.millionThreshold) / MetricFormattersTokens.decimalScaleFactor))
                .rounded() / MetricFormattersTokens.decimalScaleFactor
            return String(format: MetricFormattersTokens.millionsFormat, locale: posixLocale, millions)
        }
        if safeCount >= MetricFormattersTokens.thousandThreshold {
            let thousands =
                (Double(safeCount) /
                    (Double(MetricFormattersTokens.thousandThreshold) / MetricFormattersTokens.decimalScaleFactor))
                .rounded() / MetricFormattersTokens.decimalScaleFactor
            return String(format: MetricFormattersTokens.thousandsFormat, locale: posixLocale, thousands)
        }
        return "\(safeCount)"
    }

    /// Форматирует счётчик кэшированных токенов с процентом попадания: `"10.8K (76%)"` или `"0 (0%)"`.
    package static func formatCachedTokens(cached: Int, totalInput: Int) -> String {
        let safeCached = max(0, cached)
        let safeTotal = max(0, totalInput)
        let hitPercent = if safeTotal > 0 {
            Int(((Double(safeCached) / Double(safeTotal)) * MetricFormattersTokens.percentageScaleFactor).rounded())
        } else {
            0
        }
        let clampedPercent = min(MetricFormattersTokens.maxPercentage, max(0, hitPercent))
        return "\(formatCompactTokens(safeCached)) (\(clampedPercent)\(MetricFormattersTokens.percentSuffix))"
    }

    /// Форматирует длительность в миллисекундах (`"420ms"`, `"1.8s"`, `"12.4s"`).
    package static func formatDuration(milliseconds: Int) -> String {
        let safeMs = max(0, milliseconds)
        if safeMs == 0 {
            return MetricFormattersTokens.zeroSecondsLabel
        }
        if safeMs < MetricFormattersTokens.subSecondThresholdMilliseconds {
            return "\(safeMs)\(MetricFormattersTokens.millisecondsSuffix)"
        }
        let seconds = Double(safeMs) / MetricFormattersTokens.millisecondsPerSecond
        return String(format: MetricFormattersTokens.secondsFormat, locale: posixLocale, seconds)
    }

    /// Вычисляет и форматирует скорость генерации токенов (`"48.2 tok/s"`).
    package static func formatTokensPerSecond(outputTokens: Int, durationMilliseconds: Int) -> String {
        guard outputTokens > 0, durationMilliseconds > 0 else {
            return MetricFormattersTokens.zeroTokensPerSecondLabel
        }
        let seconds = Double(durationMilliseconds) / MetricFormattersTokens.millisecondsPerSecond
        guard seconds > 0 else { return MetricFormattersTokens.zeroTokensPerSecondLabel }
        let rate = Double(outputTokens) / seconds
        return String(format: MetricFormattersTokens.tokensPerSecondFormat, locale: posixLocale, rate)
    }

    /// Форматирует дату в стандартную строку ISO-8601 (UTC).
    package static func formatISO8601Date(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    /// Разбирает дату из строки ISO-8601.
    package static func parseISO8601Date(_ string: String) -> Date? {
        ISO8601DateFormatter().date(from: string)
    }
}
