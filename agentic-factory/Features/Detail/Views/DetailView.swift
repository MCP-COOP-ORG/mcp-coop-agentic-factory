//
//  DetailView.swift
//  MCP Coop: Agentic Factory
//  Features/Detail
//  Unified Theme Detail Content Area
//

import SwiftUI

struct DetailView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.surfaceContent
                .ignoresSafeArea()

            Text("Select an item")
                .font(theme.typography.body)
                .foregroundColor(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    DetailView()
        .appTheme(WarmGraphiteTheme())
}
