//
//  SidebarSearchBarView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Постоянно открытая стеклянная капсула поиска над группой секций (Projects / Conversations)
//

import SwiftUI

/// Постоянно открытый инпут поиска (фильтр-сито) в сайдбаре.
/// Выровнен по левому и правому краям с кнопкой `New Conversation` и секциями `Projects` / `Conversations`.
struct SidebarSearchBarView: View {
    @Bindable var viewModel: SidebarViewModel
    @Environment(\.theme) private var theme
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        searchCapsule
            .onAppear {
                if viewModel.isSearchFocused {
                    Task { @MainActor in
                        isFieldFocused = true
                    }
                }
            }
            .onChange(of: viewModel.isSearchFocused) { _, focused in
                if isFieldFocused != focused {
                    isFieldFocused = focused
                }
            }
            .onChange(of: isFieldFocused) { _, focused in
                if viewModel.isSearchFocused != focused {
                    viewModel.isSearchFocused = focused
                }
            }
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
