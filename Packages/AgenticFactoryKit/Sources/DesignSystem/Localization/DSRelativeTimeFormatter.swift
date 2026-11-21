// ABOUTME: DesignSystem/Localization/DSRelativeTimeFormatter.swift
// ROLE: Локализованный (EN/RU) форматтер относительного времени и длительности выполнения операций.
// BOUNDARIES: Запрещены хардкод строк в обход AppStrings.Chat и хранение состояния.
// CONTEXT: Единый форматтер времени для сообщений ленты чата и плашек операций (DRY).

package import Foundation

/// Форматтер относительного времени сообщений и длительности операций (`EN`/`RU`).
package enum DSRelativeTimeFormatter {
    private nonisolated enum Constants {
        static let secondsPerMinute = 60
        static let secondsPerHour = 3600
        static let secondsPerDay = 86400
        static let millisecondsPerSecond = 1000
        static let millisecondsSuffix = "ms"
        static let secondsFormat = "%.1fs"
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
        if elapsedSeconds < Constants.secondsPerMinute {
            return AppStrings.Chat.relativeJustNow(manager: manager)
        }
        if elapsedSeconds < Constants.secondsPerHour {
            let minutes = elapsedSeconds / Constants.secondsPerMinute
            return AppStrings.Chat.relativeMinutesAgo(minutes: minutes, manager: manager)
        }
        if elapsedSeconds < Constants.secondsPerDay {
            let hours = elapsedSeconds / Constants.secondsPerHour
            return AppStrings.Chat.relativeHoursAgo(hours: hours, manager: manager)
        }

        let activeManager = manager ?? .shared
        let style = Date.FormatStyle(date: .numeric, time: .shortened, locale: activeManager.activeLocale)
        return date.formatted(style)
    }

    /// Возвращает компактную строку длительности операции (`420ms`, `3.2s`, `1m 12s`).
    package nonisolated static func duration(milliseconds: Int) -> String {
        let clamped = max(0, milliseconds)
        if clamped < Constants.millisecondsPerSecond {
            return "\(clamped)\(Constants.millisecondsSuffix)"
        }
        let totalSeconds = Double(clamped) / Double(Constants.millisecondsPerSecond)
        if totalSeconds < Double(Constants.secondsPerMinute) {
            // Константный формат Constants.secondsFormat ("%1.1fs" / "%.1fs") соответствует одному Double-аргументу.
            return unsafe String(format: Constants.secondsFormat, totalSeconds)
        }
        let minutes = Int(totalSeconds) / Constants.secondsPerMinute
        let remainingSeconds = Int(totalSeconds) % Constants.secondsPerMinute
        return "\(minutes)\(Constants.minutesUnit)\(Constants.unitSeparator)\(remainingSeconds)\(Constants.secondsUnit)"
    }
}
