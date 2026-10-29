//
//  ContentView.swift
//  MCP Coop: Agentic Factory - AI Workflows & Harness Wizard
//  Root Navigation & Coordinator (Clean Architecture)
//
//  Created by Виталий Шпаковский on 28/10/2026.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var themeManager = ThemeManager.shared
    @State private var showSettings: Bool = false

    private var activePalette: any ThemePalette {
        themeManager.palette(for: colorScheme)
    }

    var body: some View {
        GeometryReader { windowProxy in
            RootSplitView(showSettings: $showSettings)
                .sheet(isPresented: $showSettings) {
                    SettingsModalView(
                        isPresented: $showSettings,
                        parentSize: windowProxy.size
                    )
                    .appTheme(activePalette)
                    .preferredColorScheme(colorScheme)
                }
        }
        .appTheme(activePalette)
        .preferredColorScheme(themeManager.currentType == .system ? nil : activePalette.colorScheme)
    }
}

// MARK: - Root Split View
private struct RootSplitView: View {
    @Environment(\.theme) private var theme
    @Binding var showSettings: Bool

    var body: some View {
#if os(macOS)
        NavigationSplitView {
            SidebarView(onOpenSettings: { showSettings = true })
                .background(theme.surfaceSidebar)
        } detail: {
            DetailView()
                .background(theme.surfaceContent)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("MCP Coop: Agentic Factory")
                    .font(theme.typography.windowTitle)
                    .foregroundColor(theme.textPrimary)
            }
            .sharedBackgroundVisibility(.hidden)
        }
#else
        NavigationStack {
            SidebarView(onOpenSettings: { showSettings = true })
        }
#endif
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Item.self, inMemory: true)
}
