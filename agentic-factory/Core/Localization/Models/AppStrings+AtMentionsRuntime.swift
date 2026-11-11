//
//  AppStrings+AtMentionsRuntime.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Типизированные локализованные предупреждения рантайма для At-Mentions (`AtMentionSecurityWarningKind`) (SDD AC-7 / Zero Magic Strings / Clean Architecture / SRP)
//

import Foundation

@MainActor
public extension AppStrings {
    // MARK: - Предупреждения безопасности и валидации At-Mentions в Inspector -> Logs (AC-7)

    /// Предупреждение об отклонении символической ссылки при обращении через `@path`.
    static func runtimeAtMentionSymlinkBlockedWarning(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.atMention.symlinkBlocked",
            defaultValue: "Mention blocked: path '%@' is a symbolic link and was rejected to prevent symlink escape.",
            comment: "Warning logged when an @-mention target path is a symbolic link"
        )
        return String(format: format, path)
    }

    /// Предупреждение о блокировке обращения к защищённому или секретному пути через `@path`.
    static func runtimeAtMentionProtectedBlockedWarning(path: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.atMention.protectedBlocked",
            defaultValue: "Mention blocked: path '%@' is protected by security policy and cannot be accessed.",
            comment: "Warning logged when an @-mention target is inside protected or secret paths"
        )
        return String(format: format, path)
    }

    /// Предупреждение о ненайденной цели для упомянутого `@токена`.
    static func runtimeAtMentionNotFoundWarning(token: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.atMention.notFound",
            defaultValue: "Mention warning: target '%@' was not found in the active workspace or session contours.",
            comment: "Warning logged when an explicit or inline @-mention token cannot be resolved"
        )
        return String(format: format, token)
    }

    /// Предупреждение о сбое чтения целевого файла или ресурса меншена.
    static func runtimeAtMentionReadFailedWarning(path: String, reason: String) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.atMention.readFailed",
            defaultValue: "Mention error: failed to read content of '%@' (%@).",
            comment: "Warning logged when reading an @-mention payload fails"
        )
        return String(format: format, path, reason)
    }

    /// Предупреждение о превышении бюджета токенов на полезную нагрузку меншена.
    static func runtimeAtMentionBudgetExceededWarning(token: String, tokens: Int) -> String {
        let format = LanguageManager.shared.localized(
            "runtime.atMention.budgetExceeded",
            defaultValue: "Mention notice: target '%@' exceeds progressive disclosure limit (%d tokens), structural passport injected.",
            comment: "Notice logged when an oversized file or git diff is truncated to a structural passport"
        )
        return String(format: format, token, tokens)
    }
}
