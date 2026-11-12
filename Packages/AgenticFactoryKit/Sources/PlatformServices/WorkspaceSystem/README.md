# PlatformServices / WorkspaceSystem

Provides `MacOSWorkspaceSystemService` adapting `NSWorkspace`, `NSPasteboard`, `NSOpenPanel`, and external IDE launching (`Xcode`, `Cursor`, `VS Code`, `Zed`, `Obsidian`). Wrapping these AppKit desktop calls behind `WorkspaceSystemIntegrating` keeps view models and stores free of direct `AppKit` dependencies. No window layout or SwiftUI rendering belongs here.
