//
//  DetailView.swift
//  MCP Coop: Agentic Factory
//  Features/Detail
//  Основная рабочая область контента справа от боковой панели
//

import SwiftUI

/// Правая детальная область приложения.
struct DetailView: View {
    @Environment(\.theme) private var theme
    @FocusedValue(\.sidebarCommandHandler) private var sidebarCommandHandler

    var body: some View {
        ZStack {
            theme.surfaceContent
                .ignoresSafeArea()

            Text(AppStrings.detailEmptyPrompt)
                .font(theme.typography.body)
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            sidebarCommandHandler?.unfocusSearch()
        }
    }
}

#Preview {
    DetailView()
        .appTheme(WarmGraphiteTheme())
}
