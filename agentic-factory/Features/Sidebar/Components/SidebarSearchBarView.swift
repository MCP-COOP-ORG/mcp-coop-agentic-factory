//
//  SidebarSearchBarView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Постоянно открытая стеклянная капсула поиска над группой секций (Projects / Conversations)
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Постоянно открытый инпут поиска (фильтр-сито) в сайдбаре.
/// Выровнен по левому и правому краям с кнопкой `New Conversation` и секциями `Projects` / `Conversations`.
struct SidebarSearchBarView: View {
    @Bindable var viewModel: SidebarViewModel
    @Environment(\.theme) private var theme
    @FocusState private var isFieldFocused: Bool
    @State private var isReadyForUserFocus: Bool = false

    var body: some View {
        searchCapsule
            .onAppear {
                Task { @MainActor in
                    if viewModel.isSearchFocused {
                        isFieldFocused = true
                    } else {
                        clearWindowFieldFocus()
                    }
                    isReadyForUserFocus = true
                }
            }
            .onChange(of: viewModel.isSearchFocused) { _, focused in
                if focused {
                    if !isFieldFocused {
                        isFieldFocused = true
                    }
                } else {
                    clearWindowFieldFocus()
                }
            }
            .onChange(of: isFieldFocused) { _, focused in
                // Игнорируем автоматический системный захват initialFirstResponder при старте окна macOS
                guard isReadyForUserFocus else {
                    if focused && !viewModel.isSearchFocused {
                        clearWindowFieldFocus()
                    }
                    return
                }
                if viewModel.isSearchFocused != focused {
                    viewModel.isSearchFocused = focused
                }
            }
    }

    /// Принудительно снимает фокус с текстового поля, включая сброс `firstResponder` у `NSWindow`.
    private func clearWindowFieldFocus() {
        isFieldFocused = false
        #if os(macOS)
        NSApp.keyWindow?.makeFirstResponder(nil)
        #endif
    }

    @ViewBuilder
    private var searchCapsule: some View {
        let content = HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
            Image(systemName: AppSymbols.search)
                .imageScale(.medium)
                .foregroundStyle(isFieldFocused ? theme.textPrimary : theme.textSecondary)

            TextField(AppStrings.searchPlaceholder, text: $viewModel.searchQuery)
                .textFieldStyle(.plain)
                .font(theme.typography.body)
                .foregroundStyle(theme.textPrimary)
                .focused($isFieldFocused)
                .accessibilityIdentifier(AppAccessibilityIDs.searchField)
                .onExitCommand {
                    viewModel.unfocusSearch()
                }
                .onSubmit {
                    viewModel.unfocusSearch()
                }

            // Маленький крестик внутри инпута: появляется когда есть текст и стирает его
            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.clearSearchQuery()
                } label: {
                    Image(systemName: AppSymbols.clearText)
                        .imageScale(.medium)
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .help(AppStrings.clearSearchTooltip)
                .accessibilityIdentifier(AppAccessibilityIDs.clearSearchButton)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
        .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
        .frame(maxWidth: .infinity)

        if #available(macOS 26.0, iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content
                .background(
                    Capsule()
                        .fill(theme.surfaceHover)
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isFieldFocused ? theme.textSecondary : theme.borderSubtle,
                                    lineWidth: theme.dimensions.dividerThickness
                                )
                        )
                )
        }
    }
}

#Preview {
    let theme = WarmGraphiteTheme()
    return VStack {
        SidebarSearchBarView(viewModel: SidebarViewModel())
    }
    .padding()
    .frame(width: theme.dimensions.sidebarIdealWidth)
    .background(theme.surfaceSidebar)
    .appTheme(theme)
}
