//
//  AppRelativeTimeFormatter.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый компонент форматирования относительного времени и длительности процессов (AC-2, AC-5 / Clean Architecture / Sendable / Zero Magic)
//

import Foundation

/// Форматирует дату последнего обновления сессии в компактную метку (`now`, `11m`, `4h`, `4d`, `2w`),
/// а также длительность выполнения процессов в миллисекундах (`150ms`, `1.4s`, `15s`, `1m 15s`).
public enum AppRelativeTimeFormatter: Sendable {
    /// Компактная метка относительного времени для сессий и сообщений (`AC-2`, `AC-6`).
    @MainActor
    public static func format(from date: Date, relativeTo referenceDate: Date = Date()) -> String {
        let elapsedSeconds = max(0, Int(referenceDate.timeIntervalSince(date)))
        if elapsedSeconds < SandboxTokens.secondsPerMinute {
            return AppStrings.sidebarTimeJustNow
        }

        let elapsedMinutes = elapsedSeconds / SandboxTokens.secondsPerMinute
        if elapsedMinutes < SandboxTokens.minutesPerHour {
            return "\(elapsedMinutes)\(AppStrings.sidebarTimeMinutesSuffix)"
        }

        let elapsedHours = elapsedMinutes / SandboxTokens.minutesPerHour
        if elapsedHours < SandboxTokens.hoursPerDay {
            return "\(elapsedHours)\(AppStrings.sidebarTimeHoursSuffix)"
        }

        let elapsedDays = elapsedHours / SandboxTokens.hoursPerDay
        if elapsedDays < SandboxTokens.daysPerWeek {
            return "\(elapsedDays)\(AppStrings.sidebarTimeDaysSuffix)"
        }

        let elapsedWeeks = max(1, elapsedDays / SandboxTokens.daysPerWeek)
        return "\(elapsedWeeks)\(AppStrings.sidebarTimeWeeksSuffix)"
    }

    /// Форматирует время выполнения шага/процесса в миллисекундах в компактную читаемую строку (`AC-5`).
    nonisolated public static func formatDuration(milliseconds: Int) -> String {
        if milliseconds < 1000 {
            return "\(max(1, milliseconds))\(AppStrings.durationMillisecondsSuffix)"
        }

        if milliseconds < 60_000 {
            let seconds = milliseconds / 1000
            let remainderTenths = (milliseconds % 1000) / 100
            if milliseconds < 10_000 && remainderTenths > 0 {
                return "\(seconds).\(remainderTenths)\(AppStrings.durationSecondsSuffix)"
            }
            return "\(seconds)\(AppStrings.durationSecondsSuffix)"
        }

        let totalSeconds = milliseconds / 1000
        let minutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60
        if remainingSeconds == 0 {
            return "\(minutes)\(AppStrings.durationMinutesSuffix)"
        } else {
            return "\(minutes)\(AppStrings.durationMinutesSuffix) \(remainingSeconds)\(AppStrings.durationSecondsSuffix)"
        }
    }
}
