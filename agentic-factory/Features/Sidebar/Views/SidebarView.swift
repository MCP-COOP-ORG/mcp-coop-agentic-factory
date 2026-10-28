//
//  SidebarView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar
//  Unified Theme Sidebar
//

import SwiftUI
import SwiftData

struct SidebarView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.theme) private var theme
    @Query private var items: [Item]
    let onOpenSettings: () -> Void

    var body: some View {
        ZStack {
            theme.surfaceSidebar
                .ignoresSafeArea()

            VStack(spacing: 0) {
                List {
                    ForEach(items) { item in
                        NavigationLink {
                            Text("Item at \(item.timestamp, format: Date.FormatStyle(date: .numeric, time: .standard))")
                                .font(theme.typography.body)
                                .foregroundColor(theme.textPrimary)
                        } label: {
                            Text(item.timestamp, format: Date.FormatStyle(date: .numeric, time: .standard))
                                .font(theme.typography.body)
                                .foregroundColor(theme.textPrimary)
                        }
                    }
                    .onDelete(perform: deleteItems)
                }
                .scrollContentBackground(.hidden)
#if os(macOS)
                .listStyle(.sidebar)
#endif

                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)

                // Footer Toolbar with Settings Button
                HStack {
                    SettingsSidebarButton(action: onOpenSettings)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
        }
#if os(macOS)
        .navigationSplitViewColumnWidth(
            min: theme.dimensions.sidebarMinWidth,
            ideal: theme.dimensions.sidebarIdealWidth
        )
#endif
#if os(iOS)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                EditButton()
            }
        }
#endif
    }

    private func deleteItems(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(items[index])
            }
        }
    }
}

#Preview {
    SidebarView(onOpenSettings: {})
        .appTheme(WarmGraphiteTheme())
        .modelContainer(for: Item.self, inMemory: true)
}
