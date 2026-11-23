// ABOUTME: DesignSystemTests/DesignSystemVisualKitTests.swift
// ROLE: Модульные тесты Swift Testing для палитр ThemePalette, тонов DSTone, шкал, локализации и ID DesignSystem.
// BOUNDARIES: Тестирует исключительно публичные и package-контракты модулей DesignSystem и Domain без UI-хоста.
// CONTEXT: Верификация полноты токенов, мапперов, двуязычных строк и моделей плиток DesignSystem.

import AppKit
import DesignSystem
import Domain
import Foundation
import SwiftUI
import Testing

@Suite("DesignSystem Visual Kit")
struct DesignSystemVisualKitTests {
    @Test
    func `LightTheme and WarmGraphiteTheme expose distinct palettes and valid contrast pairs`() {
        let light = ThemePalette.light
        let dark = ThemePalette.warmGraphite

        #expect(light.id == "light")
        #expect(dark.id == "warmGraphite")
        #expect(light.colorScheme == .light)
        #expect(dark.colorScheme == .dark)
        #expect(light != dark)
        #expect(light.surfaceWindow != dark.surfaceWindow)
        #expect(light.surfaceContent != dark.surfaceContent)
        #expect(light.accentPrimary != light.textOnAccent)
        #expect(dark.accentPrimary != dark.textOnAccent)
        #expect(light.borderStrong != light.surfaceContent)
        #expect(dark.borderStrong != dark.surfaceContent)
    }

    @Test
    func `ThemePalette resolves DSTone foreground, fill, and border colors`() {
        let palette = ThemePalette.warmGraphite

        #expect(palette.toneColor(for: .neutral) == palette.textSecondary)
        #expect(palette.toneColor(for: .accent) == palette.accentPrimary)
        #expect(palette.toneColor(for: .success) == palette.statusSuccess)
        #expect(palette.toneColor(for: .info) == palette.statusInfo)
        #expect(palette.toneColor(for: .warning) == palette.statusWarning)
        #expect(palette.toneColor(for: .danger) == palette.statusError)
        #expect(palette.toneColor(for: .violet) == palette.accentViolet)
        #expect(palette.toneColor(for: .teal) == palette.accentTeal)

        #expect(palette.subtleFillColor(for: .neutral) == palette.surfaceElevated)
        #expect(palette.subtleBorderColor(for: .neutral) == palette.borderSubtle)
        #expect(palette.subtleFillColor(for: .success) != palette.surfaceElevated)
        #expect(palette.subtleBorderColor(for: .danger) != palette.borderSubtle)
    }

    @Test
    func `ThemePalette maps Domain statuses, log levels, and @mention kinds to DSTone`() {
        let palette = ThemePalette.light

        #expect(palette
            .tone(for: MCPServerRuntimeStatus.connected(toolsCount: 1, resourcesCount: 0, promptsCount: 0)) == .success)
        #expect(palette.tone(for: MCPServerRuntimeStatus.authRequired(reason: "OAuth")) == .warning)
        #expect(palette.tone(for: MCPServerRuntimeStatus.error(message: "Timeout")) == .danger)
        #expect(palette.tone(for: MCPServerRuntimeStatus.connecting) == .info)
        #expect(palette.tone(for: MCPServerRuntimeStatus.disconnected) == .neutral)

        #expect(palette.tone(for: AgentLogLevel.success) == .success)
        #expect(palette.tone(for: AgentLogLevel.info) == .info)
        #expect(palette.tone(for: AgentLogLevel.warning) == .warning)
        #expect(palette.tone(for: AgentLogLevel.error) == .danger)

        #expect(palette.tone(for: AtMentionBadgeKind.file) == .info)
        #expect(palette.tone(for: AtMentionBadgeKind.directory) == .info)
        #expect(palette.tone(for: AtMentionBadgeKind.symbol) == .violet)
        #expect(palette.tone(for: AtMentionBadgeKind.contextNode) == .teal)
        #expect(palette.tone(for: AtMentionBadgeKind.mcpResource) == .teal)
        #expect(palette.tone(for: AtMentionBadgeKind.git) == .warning)
        #expect(palette.tone(for: AtMentionBadgeKind.subagent) == .accent)
        #expect(palette.tone(for: AtMentionBadgeKind.artifact) == .success)

        for category in AtMentionCategoryKind.allCases {
            #expect(palette.tone(for: category) == palette.tone(for: category.defaultBadge))
        }
    }

    @Test
    func `Scale tokens, symbols, and tooltip delay configuration are consistent`() throws {
        #expect(DSSpacing.xxs < DSSpacing.xs)
        #expect(DSSpacing.xs < DSSpacing.sm)
        #expect(DSSpacing.sm < DSSpacing.md)
        #expect(DSSpacing.md < DSSpacing.lg)
        #expect(DSSpacing.lg < DSSpacing.xl)

        #expect(DSRadius.card == 12)
        #expect(DSStroke.subtle == 1)
        #expect(DSStroke.strong == 2)
        #expect(DSControlMetrics.tileHeight == 58)
        #expect(!AppSymbols.search.isEmpty)
        #expect(!AppSymbols.securityShield.isEmpty)

        let suiteName = "DesignSystemVisualKitTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        AppSystemDefaults.configureToolTipDelay(in: defaults)
        #expect(defaults.integer(forKey: AppSystemDefaults.initialToolTipDelayKey) == AppSystemDefaults
            .initialToolTipDelayMilliseconds)
    }

    @Test
    func `Bilingual EN/RU strings and accessibility IDs are deterministic`() {
        let enManager = LanguageManager(defaultLanguage: .english)
        let ruManager = LanguageManager(defaultLanguage: .russian)

        let enTitle = AppStrings.DesignSystem.title(manager: enManager)
        let ruTitle = AppStrings.DesignSystem.title(manager: ruManager)
        #expect(!enTitle.isEmpty)
        #expect(!ruTitle.isEmpty)
        #expect(enTitle != ruTitle)

        let enQueue = AppStrings.Modal.escalationQueue(2, manager: enManager)
        let ruQueue = AppStrings.Modal.escalationQueue(2, manager: ruManager)
        #expect(enQueue.contains("2"))
        #expect(ruQueue.contains("2"))
        #expect(enQueue != ruQueue)

        #expect(AppStrings.Modal.escalationAllowOnce(manager: enManager) != AppStrings.Modal
            .escalationAllowOnce(manager: ruManager))

        #expect(AppAccessibilityIDs.DesignSystem.modeSwitcher == "af.ds.modeSwitcher")
        #expect(AppAccessibilityIDs.DesignSystem.galleryRoot == "af.ds.galleryRoot")
        #expect(AppAccessibilityIDs.Modal.bannerContainer == "af.modal.bannerContainer")
        #expect(AppAccessibilityIDs.Modal.escalationAllowOnceButton == "af.modal.escalationAllowOnceButton")
    }

    @Test
    @MainActor
    func `DSInfoTileModel and DesignSystemGalleryView initialize cleanly`() {
        let tag = DSInfoTileTag(id: "t1", label: "3 skills", systemImage: AppSymbols.cpu, tone: .violet)
        let model = DSInfoTileModel(
            id: "agent-1",
            codeBadge: "EXEC",
            title: "Builder",
            tone: .accent,
            isPinned: true,
            isActive: true,
            activeCount: 2,
            tags: [tag]
        )

        #expect(model.id == "agent-1")
        #expect(model.tags.count == 1)
        #expect(model.isPinned)

        let gallery = DesignSystemGalleryView()
        _ = gallery.body
    }

    @Test
    func `All registered AppSymbols resolve to valid SF Symbols via NSImage`() {
        #expect(!AppSymbols.allRegisteredSymbols.isEmpty)
        for symbolName in AppSymbols.allRegisteredSymbols {
            #expect(
                NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) != nil,
                "Invalid SF Symbol name in AppSymbols: \(symbolName)"
            )
        }
        #expect(ThemePalette.light.modalBackdrop != .clear)
        #expect(ThemePalette.warmGraphite.modalBackdrop != .clear)
    }

    @Test
    func `DSModalConfiguration defaults and custom close tone presets are consistent`() {
        let defaultConfig = DSModalConfiguration()
        #expect(defaultConfig.size == .adaptive)
        #expect(defaultConfig.placement == .center)
        #expect(defaultConfig.scrollsContent)
        #expect(defaultConfig.closeButtonTone == .neutral)

        let escalationConfig = DSModalConfiguration(
            size: .extraLarge,
            placement: .top,
            scrollsContent: false,
            closeButtonTone: .danger
        )
        #expect(escalationConfig.size == .extraLarge)
        #expect(escalationConfig.placement == .top)
        #expect(!escalationConfig.scrollsContent)
        #expect(escalationConfig.closeButtonTone == .danger)
    }
}
