// ABOUTME: CommonFoundation/Formatting/MetricFormatters.swift
// ROLE: Чистые платформо-независимые форматтеры размеров данных, счётчиков токенов, длительностей и дат ISO-8601.
// BOUNDARIES: Запрещены зависимости от UI, AppStrings, Bundle.main и системных языковых бандлов.
// CONTEXT: Базовые форматтеры и канонические константы единиц измерения для всех модулей AgenticFactoryKit.

package import Foundation

/// Общие межмодульные константы времени, масштабов процентов, байтовых кратностей и текстовых разделителей.
package enum SharedUnitTokens: Sendable {
    package static let millisecondsPerSecondInt = 1000
    package static let millisecondsPerSecondInt64: Int64 = 1000
    package static let millisecondsPerSecond: Double = 1000.0
    package static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000

    package static let secondsPerMinute = 60
    package static let secondsPerMinuteDouble: Double = 60.0
    package static let secondsPerHour = 3600
    package static let secondsPerHourDouble: Double = 3600.0
    package static let secondsPerDay = 86400

    package static let percentageScale: Double = 100.0
    package static let maxPercentage = 100
    package static let byteUnitKibiInt = 1024
    package static let byteUnitKibi: Int64 = 1024

    package static let millisecondsSuffix = "ms"
    package static let secondsFormat = "%.1fs"
    package static let percentSuffix = "%"
    package static let posixLocaleIdentifier = "en_US_POSIX"
}

/// Числовые пороги и канонические суффиксы для форматирования метрик.
enum MetricFormattersTokens: Sendable {
    static let thousandThreshold = 1000
    static let millionThreshold = 1_000_000

    static let byteUnitKibi: Int64 = SharedUnitTokens.byteUnitKibi
    static let byteUnitMebi: Int64 = byteUnitKibi * byteUnitKibi
    static let byteUnitGibi: Int64 = byteUnitMebi * byteUnitKibi

    static let millisecondsPerSecond = SharedUnitTokens.millisecondsPerSecond
    static let subSecondThresholdMilliseconds = SharedUnitTokens.millisecondsPerSecondInt
    static let decimalScaleFactor = 10.0
    static let percentageScaleFactor = SharedUnitTokens.percentageScale
    static let maxPercentage = SharedUnitTokens.maxPercentage

    static let millionsFormat = "%.1fM"
    static let thousandsFormat = "%.1fK"
    static let zeroSecondsLabel = "0s"
    static let millisecondsSuffix = SharedUnitTokens.millisecondsSuffix
    static let secondsFormat = SharedUnitTokens.secondsFormat
    static let zeroTokensPerSecondLabel = "0 tok/s"
    static let tokensPerSecondFormat = "%.1f tok/s"
    static let percentSuffix = SharedUnitTokens.percentSuffix

    static let byteUnitB = "B"
    static let byteUnitKB = "KB"
    static let byteUnitMB = "MB"
    static let byteUnitGB = "GB"
    static let byteDecimalFormat = "%.1f %@"
    static let posixLocaleIdentifier = SharedUnitTokens.posixLocaleIdentifier
}

/// Платформо-независимые чистые форматтеры телеметрии и технических метрик.
package enum MetricFormatters: Sendable {
    private static let posixLocale = Locale(identifier: MetricFormattersTokens.posixLocaleIdentifier)

    private static func formatDecimal(_ value: Double, format: String) -> String {
        // Форматная строка и аргумент фиксированы внутри модуля и не зависят от пользовательского ввода.
        unsafe String(format: format, locale: posixLocale, value)
    }

    /// Форматирует размер в байтах в человекочитаемую строку (B, KB, MB, GB).
    package static func formatByteCount(_ bytes: Int64) -> String {
        let safeBytes = max(0, bytes)
        if safeBytes < MetricFormattersTokens.byteUnitKibi {
            return "\(safeBytes) \(MetricFormattersTokens.byteUnitB)"
        }
        let (value, unit): (Double, String) = if safeBytes < MetricFormattersTokens.byteUnitMebi {
            (Double(safeBytes) / Double(MetricFormattersTokens.byteUnitKibi), MetricFormattersTokens.byteUnitKB)
        } else if safeBytes < MetricFormattersTokens.byteUnitGibi {
            (Double(safeBytes) / Double(MetricFormattersTokens.byteUnitMebi), MetricFormattersTokens.byteUnitMB)
        } else {
            (Double(safeBytes) / Double(MetricFormattersTokens.byteUnitGibi), MetricFormattersTokens.byteUnitGB)
        }
        // Форматная строка и аргументы фиксированы внутри модуля и не зависят от пользовательского ввода.
        return unsafe String(format: MetricFormattersTokens.byteDecimalFormat, locale: posixLocale, value, unit)
    }

    /// Компактно форматирует количество токенов (например: `420`, `1.4K`, `24K`, `1.2M`).
    package static func formatCompactTokens(_ count: Int) -> String {
        let safeCount = max(0, count)
        if safeCount >= MetricFormattersTokens.millionThreshold {
            let millions =
                (Double(safeCount) /
                    (Double(MetricFormattersTokens.millionThreshold) / MetricFormattersTokens.decimalScaleFactor))
                .rounded() / MetricFormattersTokens.decimalScaleFactor
            return formatDecimal(millions, format: MetricFormattersTokens.millionsFormat)
        }
        if safeCount >= MetricFormattersTokens.thousandThreshold {
            let thousands =
                (Double(safeCount) /
                    (Double(MetricFormattersTokens.thousandThreshold) / MetricFormattersTokens.decimalScaleFactor))
                .rounded() / MetricFormattersTokens.decimalScaleFactor
            return formatDecimal(thousands, format: MetricFormattersTokens.thousandsFormat)
        }
        return "\(safeCount)"
    }

    /// Компактно форматирует целые квоты/размеры без лишнего суффикса `.0` (`200K`, `1K`, `1.5K`, `1M`).
    package static func formatCompactCount(_ count: Int) -> String {
        let safeCount = max(0, count)
        let decimalScaleInt = Int(MetricFormattersTokens.decimalScaleFactor)
        if safeCount >= MetricFormattersTokens.millionThreshold {
            let step = Double(MetricFormattersTokens.millionThreshold) / MetricFormattersTokens.decimalScaleFactor
            let roundedTenths = Int((Double(safeCount) / step).rounded())
            if roundedTenths % decimalScaleInt == 0 {
                return "\(roundedTenths / decimalScaleInt)M"
            }
            return formatDecimal(
                Double(roundedTenths) / MetricFormattersTokens.decimalScaleFactor,
                format: MetricFormattersTokens.millionsFormat
            )
        }
        if safeCount >= MetricFormattersTokens.thousandThreshold {
            let step = Double(MetricFormattersTokens.thousandThreshold) / MetricFormattersTokens.decimalScaleFactor
            let roundedTenths = Int((Double(safeCount) / step).rounded())
            if roundedTenths >= decimalScaleInt * MetricFormattersTokens.thousandThreshold {
                return "1M"
            }
            if roundedTenths % decimalScaleInt == 0 {
                return "\(roundedTenths / decimalScaleInt)K"
            }
            return formatDecimal(
                Double(roundedTenths) / MetricFormattersTokens.decimalScaleFactor,
                format: MetricFormattersTokens.thousandsFormat
            )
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
        return formatDecimal(seconds, format: MetricFormattersTokens.secondsFormat)
    }

    /// Вычисляет и форматирует скорость генерации токенов (`"48.2 tok/s"`).
    package static func formatTokensPerSecond(outputTokens: Int, durationMilliseconds: Int) -> String {
        guard outputTokens > 0, durationMilliseconds > 0 else {
            return MetricFormattersTokens.zeroTokensPerSecondLabel
        }
        let seconds = Double(durationMilliseconds) / MetricFormattersTokens.millisecondsPerSecond
        guard seconds > 0 else { return MetricFormattersTokens.zeroTokensPerSecondLabel }
        let rate = Double(outputTokens) / seconds
        return formatDecimal(rate, format: MetricFormattersTokens.tokensPerSecondFormat)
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
