// ABOUTME: Domain/Contracts/ProfilePreferencesContracts.swift
// ROLE: Протокольный контракт потокобезопасного хранилища пользовательского профиля и настроек приложения.
// BOUNDARIES: Запрещены импорты AppKit/SwiftUI, обращения к AppStrings и привязка AppProfileStoring к @MainActor.
// CONTEXT: Определяет контракт персистентности профиля пользователя, тем оформления и системных настроек.

package import Foundation

/// Потокобезопасный контракт хранилища пользовательского профиля без привязки к `@MainActor` (позволяет фоновым хукам
/// проверять `isHookDigestTrusted(_:)` напрямую).
package protocol AppProfileStoring: AnyObject, Sendable {
    var themeMode: AppThemeMode { get set }
    var lightThemeVariant: AppLightThemeVariant { get set }
    var darkThemeVariant: AppDarkThemeVariant { get set }
    var languageCode: AppLanguageCode { get set }
    var engineeringMode: AgentEngineeringMode { get set }
    var contextGraphMode: AgentContextGraphMode { get set }
    var apiRateLimitMode: AgentAPIRateLimitMode { get set }
    var sandboxRoutingPolicy: SandboxRoutingPolicy { get set }
    var sandboxResourceQuota: SandboxResourceQuota { get set }
    var projectSecurityPolicy: ProjectSecurityPolicy { get set }
    var lastActiveSessionID: UUID? { get set }
    var autoCleanEmptyScratchSessions: Bool { get set }
    var autoCaptureEvalCases: Bool { get set }
    var externalIDE: ExternalIDESelection? { get set }
    var keyboardShortcuts: KeyboardShortcutConfiguration { get set }
}

package extension AppProfileStoring {
    var themeType: AppThemeMode {
        get { themeMode }
        set { themeMode = newValue }
    }

    var lightThemeVariant: AppLightThemeVariant {
        get { .defaultValue }
        set { _ = newValue }
    }

    var darkThemeVariant: AppDarkThemeVariant {
        get { .defaultValue }
        set { _ = newValue }
    }

    var language: AppLanguageCode {
        get { languageCode }
        set { languageCode = newValue }
    }

    var externalIDE: ExternalIDESelection? {
        get { nil }
        set { _ = newValue }
    }

    var engineeringMode: AgentEngineeringMode {
        get { .graph }
        set { _ = newValue }
    }

    var contextGraphMode: AgentContextGraphMode {
        get { .enabled }
        set { _ = newValue }
    }

    var apiRateLimitMode: AgentAPIRateLimitMode {
        get { .unlimited }
        set { _ = newValue }
    }

    var sandboxRoutingPolicy: SandboxRoutingPolicy {
        get { .autoHybrid }
        set { _ = newValue }
    }

    var sandboxResourceQuota: SandboxResourceQuota {
        get { .defaultValue }
        set { _ = newValue }
    }

    var projectSecurityPolicy: ProjectSecurityPolicy {
        get { .defaultValue }
        set { _ = newValue }
    }

    var autoCaptureEvalCases: Bool {
        get { true }
        set { _ = newValue }
    }

    var keyboardShortcuts: KeyboardShortcutConfiguration {
        get { .defaultValue }
        set { _ = newValue }
    }
}
