// ABOUTME: FeatureSettings/Sections/GeneralAppearanceSectionView.swift
// ROLE: Разделы Appearance (компактная тема, язык, поповер External IDE) и Conversations (очистка scratch-сессий).
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без прямого доступа к AppKit или UserDefaults.
// CONTEXT: Предоставляет секции конфигурации темы, локализации и диалогов для правой панели SettingsModalWidget.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Компактный раздел настроек внешнего вида: тема, язык и выбор внешней IDE через поповер.
struct GeneralAppearanceSectionView: View {
    private enum LayoutTokens {
        static let maxVisibleIDERows: Int = 6
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var isIDEPopoverPresented = false

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var themeBinding: Binding<AppThemeMode> {
        Binding(
            get: { settingsStore.themeMode },
            set: { mode in
                Task { await settingsStore.setThemeMode(mode) }
            }
        )
    }

    private var languageBinding: Binding<AppLanguageCode> {
        Binding(
            get: { settingsStore.languageCode },
            set: { code in
                Task { await settingsStore.setLanguageCode(code) }
            }
        )
    }

    private var themeItems: [DSSegmentItem<AppThemeMode>] {
        AppThemeMode.pickerOrder.map { mode in
            let symbol: String = switch mode {
            case .system:
                AppSymbols.themeSystem
            case .light:
                AppSymbols.themeLight
            case .dark:
                AppSymbols.themeDark
            }
            return DSSegmentItem(
                id: mode,
                systemImage: symbol,
                tooltip: AppStrings.themeTitle(mode, manager: languageManager)
            )
        }
    }

    private var languageItems: [DSSegmentItem<AppLanguageCode>] {
        AppLanguageCode.allCases.map { code in
            DSSegmentItem(
                id: code,
                title: AppStrings.languageTitle(code, manager: languageManager)
            )
        }
    }

    private var displayedIDEs: [ExternalIDESelection] {
        var result = settingsStore.installedIDEs
        if let current = settingsStore.externalIDE,
           !result.contains(where: { $0.id == current.id }) {
            result.append(current)
        }
        return result
    }

    private var currentIDETitle: String {
        settingsStore.externalIDE?.displayName
            ?? AppStrings.Settings.externalIDENone(manager: languageManager)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.appearanceTitle(manager: languageManager),
                subtitle: AppStrings.Settings.appearanceSubtitle(manager: languageManager)
            )

            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.sm) {
                    SettingsCompactRow(title: AppStrings.Settings.themeLabel(manager: languageManager)) {
                        DSSegmentedControl(
                            items: themeItems,
                            selection: themeBinding,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.themeControl
                        )
                    }

                    if showsLightPalettePicker {
                        lightPalettePickerRow
                    }

                    if showsDarkPalettePicker {
                        darkPalettePickerRow
                    }

                    DSDivider()

                    SettingsCompactRow(title: AppStrings.Settings.languageLabel(manager: languageManager)) {
                        DSSegmentedControl(
                            items: languageItems,
                            selection: languageBinding,
                            size: .compact,
                            accessibilityID: AppAccessibilityIDs.Settings.languageControl
                        )
                    }

                    DSDivider()

                    SettingsCompactRow(title: AppStrings.Settings.externalIDELabel(manager: languageManager)) {
                        externalIDESelectorButton
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            AppUpdatesSettingsCardView()
        }
    }

    private var showsLightPalettePicker: Bool {
        settingsStore.themeMode == .light || settingsStore.themeMode == .system
    }

    private var showsDarkPalettePicker: Bool {
        settingsStore.themeMode == .dark || settingsStore.themeMode == .system
    }

    private var lightPalettePickerRow: some View {
        SettingsCompactRow(title: AppStrings.Settings.lightPaletteLabel(manager: languageManager)) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(AppLightThemeVariant.allCases) { variant in
                    let palette = ThemePalette.lightPalette(for: variant)
                    ThemePaletteSwatchChip(
                        title: AppStrings.lightThemeVariantTitle(variant, manager: languageManager),
                        surfaceColor: palette.surfaceWindow,
                        accentColor: palette.accentPrimary,
                        isSelected: settingsStore.lightThemeVariant == variant,
                        accessibilityID: AppAccessibilityIDs.Settings.lightThemeVariantButton(variant)
                    ) {
                        Task { await settingsStore.setLightThemeVariant(variant) }
                    }
                }
            }
        }
    }

    private var darkPalettePickerRow: some View {
        SettingsCompactRow(title: AppStrings.Settings.darkPaletteLabel(manager: languageManager)) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(AppDarkThemeVariant.allCases) { variant in
                    let palette = ThemePalette.darkPalette(for: variant)
                    ThemePaletteSwatchChip(
                        title: AppStrings.darkThemeVariantTitle(variant, manager: languageManager),
                        surfaceColor: palette.surfaceWindow,
                        accentColor: palette.accentPrimary,
                        isSelected: settingsStore.darkThemeVariant == variant,
                        accessibilityID: AppAccessibilityIDs.Settings.darkThemeVariantButton(variant)
                    ) {
                        Task { await settingsStore.setDarkThemeVariant(variant) }
                    }
                }
            }
        }
    }

    private var externalIDESelectorButton: some View {
        Button {
            isIDEPopoverPresented.toggle()
        } label: {
            DSButtonLabel(
                currentIDETitle,
                leadingSymbol: settingsStore.externalIDE == nil ? nil : AppSymbols.externalAppPlaceholder,
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.externalIDEPopoverButton)
        .popover(isPresented: $isIDEPopoverPresented, arrowEdge: .bottom) {
            externalIDEPopoverContent
        }
    }

    private var externalIDEPopoverContent: some View {
        DSPopoverContainer(width: DSControlMetrics.popoverDefaultWidth) {
            DSScrollablePopoverList(
                itemCount: displayedIDEs.count + 1,
                maxVisibleItems: LayoutTokens.maxVisibleIDERows
            ) {
                DSPopoverOptionRow(
                    title: AppStrings.Settings.externalIDENone(manager: languageManager),
                    isSelected: settingsStore.externalIDE == nil,
                    accessibilityID: AppAccessibilityIDs.Settings.clearIDEButton
                ) {
                    isIDEPopoverPresented = false
                    Task { await settingsStore.setExternalIDE(nil) }
                }

                ForEach(displayedIDEs) { ide in
                    DSPopoverOptionRow(
                        title: ide.displayName,
                        subtitle: ide.applicationPath,
                        systemImage: AppSymbols.externalAppPlaceholder,
                        isSelected: settingsStore.externalIDE?.id == ide.id,
                        accessibilityID: AppAccessibilityIDs.Settings.ideOption(ide.id)
                    ) {
                        isIDEPopoverPresented = false
                        Task { await settingsStore.setExternalIDE(ide) }
                    }
                }
            }

            DSDivider()
            idePopoverFooter
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.externalIDEPopover)
    }

    private var idePopoverFooter: some View {
        HStack(spacing: DSSpacing.sm) {
            Button {
                Task { await settingsStore.refreshInstalledIDEs() }
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.refreshIDEsButton(manager: languageManager),
                    leadingSymbol: AppSymbols.refresh
                )
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.refreshIDEsButton)

            Spacer(minLength: 0)

            Button {
                isIDEPopoverPresented = false
                Task { await settingsStore.pickAndSelectCustomIDE() }
            } label: {
                DSButtonLabel(
                    AppStrings.Settings.externalIDEChooseApp(manager: languageManager),
                    leadingSymbol: AppSymbols.openExternalApp
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.chooseCustomIDEButton)
        }
    }
}

/// Раздел настроек standalone/scratch-диалогов (группа Not in Project -> Conversations).
struct ConversationsSettingsSectionView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var autoCleanBinding: Binding<Bool> {
        Binding(
            get: { settingsStore.autoCleanEmptyScratchSessions },
            set: { isEnabled in
                Task { await settingsStore.setAutoCleanScratch(isEnabled) }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.conversationsTabTitle(manager: languageManager),
                subtitle: AppStrings.Settings.conversationsSubtitle(manager: languageManager)
            )

            DSSurfaceCard {
                DSToggle(
                    title: AppStrings.Settings.autoCleanScratchTitle(manager: languageManager),
                    subtitle: AppStrings.Settings.conversationsSubtitle(manager: languageManager),
                    isOn: autoCleanBinding,
                    accessibilityID: AppAccessibilityIDs.Settings.autoCleanScratchToggle
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// Компактный чип выбора подтемы с двухцветным кружком-свотчем (поверхность + акцент) и подписью.
private struct ThemePaletteSwatchChip: View {
    private enum SwatchTokens {
        static let circleDiameter: CGFloat = 15
        static let horizontalPadding: CGFloat = 10
        static let verticalPadding: CGFloat = 5
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let title: String
    let surfaceColor: Color
    let accentColor: Color
    let isSelected: Bool
    let accessibilityID: String
    let action: () -> Void

    private var backgroundColor: Color {
        if isSelected {
            return theme.surfaceSelected
        }
        return isHovered ? theme.surfaceHover : theme.surfaceElevated
    }

    private var borderColor: Color {
        if isSelected {
            return theme.accentPrimary
        }
        return isHovered ? theme.borderHover : theme.borderSubtle
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: DSSpacing.xs) {
                splitSwatchCircle
                Text(title)
                    .font(DSTypography.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, SwatchTokens.horizontalPadding)
            .padding(.vertical, SwatchTokens.verticalPadding)
            .background(Capsule().fill(backgroundColor))
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: isSelected ? DSStroke.focused : DSStroke.subtle)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .pointingHandCursor()
        .onHover { isHovered = $0 }
        .accessibilityIdentifier(accessibilityID)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var splitSwatchCircle: some View {
        ZStack {
            Circle().fill(surfaceColor)
            DiagonalHalfCircleShape()
                .fill(accentColor)
                .clipShape(Circle())
            Circle()
                .strokeBorder(theme.borderStrong.opacity(DSOpacity.borderTint), lineWidth: DSStroke.subtle)
        }
        .frame(width: SwatchTokens.circleDiameter, height: SwatchTokens.circleDiameter)
    }
}

/// Нижняя правая диагональная половина для двухцветного кружка-свотча палитры.
private nonisolated struct DiagonalHalfCircleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
