//
//  agentic_factoryApp.swift
//  MCP Coop: Agentic Factory
//  Точка входа в приложение и конфигурация главного окна macOS
//
//  Created by Виталий Шпаковский on 28/10/2026.
//

import SwiftUI

@main
struct agentic_factoryApp: App {
    @FocusedValue(\.sidebarCommandHandler) private var sidebarCommandHandler
    @FocusedValue(\.workspaceCommandHandler) private var workspaceCommandHandler

    init() {
        AppSystemDefaults.configureToolTipDelay()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
#if os(macOS)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands {
            CommandGroup(after: .textEditing) {
                Button(AppStrings.searchTooltip) {
                    sidebarCommandHandler?.focusSearch()
                }
                .keyboardShortcut(AppShortcuts.searchKey, modifiers: .command)
                .disabled(sidebarCommandHandler == nil)

                Button(AppStrings.workspaceInputModeToggleMenuTitle) {
                    workspaceCommandHandler?.toggleBottomInputMode()
                }
                .keyboardShortcut(AppShortcuts.toggleTerminalKey, modifiers: .command)
                .disabled(workspaceCommandHandler == nil)
            }
        }
#endif
    }
}
