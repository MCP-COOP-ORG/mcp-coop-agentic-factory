// ABOUTME: DesignSystem/Localization/DSRelativeTimeFormatter.swift
// ROLE: Локализованный (EN/RU) форматтер относительного времени и длительности выполнения операций.
// BOUNDARIES: Запрещены хардкод строк в обход AppStrings.Chat и хранение состояния.
// CONTEXT: Единый форматтер времени для сообщений ленты чата и плашек операций (DRY).

package import Foundation
import Domain

/// Форматтер относительного времени сообщений и длительности операций (`EN`/`RU`).
package enum DSRelativeTimeFormatter {
    private nonisolated enum Constants {
        static let minutesUnit = "m"
        static let secondsUnit = "s"
        static let unitSeparator = " "
    }

    /// Возвращает локализованную строку относительного времени (`Только что`, `2 мин назад` или дату).
    package static func relativeTime(
        from date: Date,
        relativeTo referenceDate: Date = Date(),
        manager: LanguageManager? = nil
    ) -> String {
        let elapsedSeconds = max(0, Int(referenceDate.timeIntervalSince(date)))
        if elapsedSeconds < SharedUnitTokens.secondsPerMinute {
            return AppStrings.Chat.relativeJustNow(manager: manager)
        }
        if elapsedSeconds < SharedUnitTokens.secondsPerHour {
            let minutes = elapsedSeconds / SharedUnitTokens.secondsPerMinute
            return AppStrings.Chat.relativeMinutesAgo(minutes: minutes, manager: manager)
        }
        if elapsedSeconds < SharedUnitTokens.secondsPerDay {
            let hours = elapsedSeconds / SharedUnitTokens.secondsPerHour
            return AppStrings.Chat.relativeHoursAgo(hours: hours, manager: manager)
        }

        let activeManager = manager ?? .shared
        let style = Date.FormatStyle(date: .numeric, time: .shortened, locale: activeManager.activeLocale)
        return date.formatted(style)
    }

    /// Возвращает короткое локальное время формата `HH:mm` (например, `14:22`) для превью якорной навигации.
    package static func shortClockTime(from date: Date, manager: LanguageManager? = nil) -> String {
        let activeManager = manager ?? .shared
        let style = Date.FormatStyle(locale: activeManager.activeLocale)
            .hour(.twoDigits(amPM: .omitted))
            .minute(.twoDigits)
        return date.formatted(style)
    }

    /// Возвращает компактную строку длительности операции (`420ms`, `3.2s`, `1m 12s`).
    package nonisolated static func duration(milliseconds: Int) -> String {
        let clamped = max(0, milliseconds)
        if clamped < SharedUnitTokens.millisecondsPerSecondInt {
            return "\(clamped)\(SharedUnitTokens.millisecondsSuffix)"
        }
        let totalSeconds = Double(clamped) / SharedUnitTokens.millisecondsPerSecond
        if totalSeconds < SharedUnitTokens.secondsPerMinuteDouble {
            // Константный формат SharedUnitTokens.secondsFormat ("%.1fs") соответствует одному Double-аргументу.
            return unsafe String(format: SharedUnitTokens.secondsFormat, totalSeconds)
        }
        let minutes = Int(totalSeconds) / SharedUnitTokens.secondsPerMinute
        let remainingSeconds = Int(totalSeconds) % SharedUnitTokens.secondsPerMinute
        return "\(minutes)\(Constants.minutesUnit)\(Constants.unitSeparator)\(remainingSeconds)\(Constants.secondsUnit)"
    }
}
