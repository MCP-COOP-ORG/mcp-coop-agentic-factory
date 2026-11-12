# App / Entry

Contains the `@main` SwiftUI `App` declaration, root window and settings scenes, global macOS menu bar `Commands`, and `AppRootView`. `AppRootView` composes independent feature widgets into the slot-based `WorkbenchShell` and attaches `AppModalHostModifier` without manual callback wiring. Keep this directory under ~60 lines per view and free of direct service orchestration.
