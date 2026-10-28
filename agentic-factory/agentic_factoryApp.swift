//
//  agentic_factoryApp.swift
//  agentic-factory
//
//  Created by Виталий Шпаковский on 28/10/2026.
//

import SwiftUI
import SwiftData

@main
struct agentic_factoryApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Item.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
#if os(macOS)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
#endif
    }
}
