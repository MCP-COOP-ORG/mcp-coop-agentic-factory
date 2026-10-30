//
//  ContentView.swift
//  MCP Coop: Agentic Factory - AI Workflows & Harness Wizard
//  Корневой координатор окна и адаптивного сплит-контейнера (Clean Architecture)
//
//  Created by Виталий Шпаковский on 28/10/2026.
//

import SwiftUI

/// Корневое представление приложения, связывающее тему, модальные окна и сплит-навигацию.
struct ContentView: View {
    @State private var themeManager = ThemeManager.shared
    @State private var languageManager = LanguageManager.shared
    @State private var sidebarViewModel = SidebarViewModel()
    @State private var showSettings: Bool = false

    private var activePalette: any ThemePalette {
        themeManager.activePalette
    }

    private var activeLocale: Locale {
        languageManager.activeLocale
    }

    var body: some View {
        GeometryReader { windowProxy in
            RootSplitView(
                sidebarViewModel: sidebarViewModel,
                showSettings: $showSettings
            )
            .sheet(isPresented: $showSettings) {
                SettingsModalView(
                    isPresented: $showSettings,
                    parentSize: windowProxy.size,
                    themeManager: themeManager,
                    languageManager: languageManager
                )
                .appTheme(activePalette)
                .environment(\.locale, activeLocale)
                .preferredColorScheme(activePalette.colorScheme)
            }
        }
        .appTheme(activePalette)
        .environment(\.locale, activeLocale)
        .preferredColorScheme(activePalette.colorScheme)
        .focusedSceneValue(\.sidebarCommandHandler, sidebarViewModel)
    }
}

// MARK: - Root Split View

/// Адаптивный двухколоночный контейнер, поддерживающий:
/// 1. Сворачивание сайдбара в узкую полоску 52pt (Mini-Rail) вместо полного скрытия.
/// 2. Переключение стороны размещения сайдбара (слева <-> справа) с зеркальным разворотом колонок рабочей области.
private struct RootSplitView: View {
    @Environment(\.theme) private var theme
    @Bindable var sidebarViewModel: SidebarViewModel
    @Binding var showSettings: Bool

    var body: some View {
#if os(macOS)
        HStack(spacing: 0) {
            if sidebarViewModel.placement == .leading {
                sidebarColumn
                verticalDivider
                workspaceScene
            } else {
                workspaceScene
                verticalDivider
                sidebarColumn
            }
        }
        .toolbar {
            // Две кнопки управления сайдбаром рядом друг с другом с единым интервалом theme.dimensions.iconGroupSpacing
            ToolbarItem(placement: .navigation) {
                HStack(spacing: theme.dimensions.iconGroupSpacing) {
                    AppIconButton(
                        systemImage: sidebarViewModel.placement.toggleSidebarSymbol,
                        tooltip: sidebarViewModel.mode.toggleTooltip,
                        variant: .minimal,
                        controlSize: .regular,
                        imageScale: .large,
                        action: sidebarViewModel.toggleSidebarMode
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.toggleSidebarButton)
                    .keyboardShortcut(AppShortcuts.toggleSidebarKey, modifiers: [.command, .control])

                    AppIconButton(
                        systemImage: sidebarViewModel.placement.moveSidebarSymbol,
                        tooltip: sidebarViewModel.placement.moveSidebarTooltip,
                        variant: .minimal,
                        controlSize: .regular,
                        imageScale: .large,
                        action: sidebarViewModel.toggleSidebarPlacement
                    )
                    .accessibilityIdentifier(AppAccessibilityIDs.moveSidebarButton)
                    .keyboardShortcut(AppShortcuts.toggleSidebarKey, modifiers: [.command, .shift])
                }
            }
            .sharedBackgroundVisibility(.hidden)

            // Центральный заголовок окна
            ToolbarItem(placement: .principal) {
                Text(AppStrings.appTitle)
                    .font(theme.typography.windowTitle)
                    .foregroundStyle(theme.textPrimary)
            }
            .sharedBackgroundVisibility(.hidden)
        }
#else
        NavigationStack {
            sidebarColumn
        }
#endif
    }

    /// Колонка сайдбара.
    private var sidebarColumn: some View {
        SidebarView(
            viewModel: sidebarViewModel,
            onOpenSettings: { showSettings = true }
        )
    }

    /// Основная рабочая сцена (70% `Workspace` / 30% `Inspector`), координируемая на уровне `App` без связывания фич напрямую.
    private var workspaceScene: some View {
        WorkspaceSplitView(isMirrored: sidebarViewModel.placement.isTrailing) { inspectorWidth in
            InspectorView(width: inspectorWidth)
        }
    }

    /// Вертикальный разделитель между сайдбаром и областью контента.
    private var verticalDivider: some View {
        AppDivider(.vertical)
            .ignoresSafeArea()
    }
}

#Preview {
    ContentView()
}
