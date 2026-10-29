---
name: macos
description: >-
  Provides architectural patterns and engineering guidelines for native macOS desktop applications, hybrid SwiftUI + AppKit integration, multi-window lifecycles, menu bar utilities, responder-chain keyboard focus, sandboxing, XPC helpers, and notarization. Use this skill when the user asks to build, refactor, debug, or package a macOS desktop app, menu bar extra, floating HUD/NSPanel, AppKit bridge (NSWindow, NSHostingController, NSTableView), or macOS release pipeline.
---

# macOS Native Desktop Engineering (`macos`)

Use this blueprint to build truly native, fast, keyboard-first **macOS desktop applications** and utilities. Never write "iOS-on-Mac" code: macOS has multi-window lifecycles, a global menu bar, pointer hover states, dense data tables, responder-chain focus routing, floating panels, and strict sandbox/notarization boundaries.

---

## 1. SwiftUI vs. AppKit Architecture Decision Matrix

Do not force pure SwiftUI where AppKit is structurally superior, and do not write legacy imperative AppKit layout code for standard forms or inspectors.

| Capability / Component | Recommended Choice | Why (Causal Architectural Reason) |
| :--- | :--- | :--- |
| **Settings / Inspector Forms, Sheets, Onboarding** | **Pure SwiftUI** (`Form`, `.grouped`, `Settings`) | Declarative bindings with `@Observable` eliminate target-action boilerplate and auto-adopt macOS form alignment. |
| **Primary Multi-Pane Window Shell** | **SwiftUI** (`NavigationSplitView`) or **AppKit** (`NSSplitViewController`) | Use `NavigationSplitView` for standard 2/3-pane apps; drop to `NSSplitViewController` if you need per-pane min/max holding priorities or zero-jitter programmatic collapse. |
| **High-Density Lists / Data Grids (>5,000 rows)** | **AppKit Bridge** (`NSTableView` / `NSOutlineView` via `NSViewRepresentable`) | SwiftUI `List` and `Table` struggle with 100k-row diffing, variable row heights, custom column drag-reordering, and instant type-select. `NSTableView` recycles cell views at 120Hz. |
| **Menu Bar Utility with Live/Interactive UI** | **AppKit** (`NSStatusItem` + custom `NSPanel`) | `MenuBarExtra` (`.menu` style) runs in `NSEventTrackingRunLoopMode`, freezing timers/streams, and `.window` style lacks programmatic open/close for global hotkeys. |
| **Floating HUD, Spotlight Bar, Screen Overlay** | **AppKit** (`NSPanel` with `.nonactivatingPanel`) | Standard SwiftUI `Window` steals active app focus (`keyWindow`) from the user's foreground app and cannot float over full-screen Spaces without `NSPanel` collection behaviors. |
| **Rich Text / Source Code Editor (>1MB text)** | **AppKit Bridge** (`NSTextView` + `NSTextLayoutManager` / TextKit 2) | SwiftUI `TextEditor` lacks gutter line numbers, syntax highlighting token attributes, and stalls on large documents. |
| **Global Shortcuts & Low-Level Event Interception** | **AppKit / Carbon Bridge** (`NSEvent.addLocalMonitorForEvents` / `CGEvent`) | SwiftUI `.keyboardShortcut` only fires when the view's window is key and in the responder chain. |

---

## 2. Scene, Window & Liquid Glass Hierarchy (macOS 15 Sequoia / macOS 26 Tahoe)

### A. Multi-Window & Single-Instance Scene Discipline
- **DO** choose the exact `Scene` type for the window's role:
  - `WindowGroup`: Multi-window document or workspace viewers (`Cmd+N` spawns a new instance).
  - `Window("Title", id: "id")`: Single-instance windows (About box, Activity viewer, Connection manager). Calling `openWindow(id:)` brings the existing window to the front instead of spawning duplicates.
  - `UtilityWindow("Inspector", id: "inspector")`: Floating tool palettes that hide automatically when the app resigns active status.
  - `Settings`: App preferences bound to `Cmd+,`.
- **DO** pair `.windowResizability(.contentSize)` with explicit `.frame(minWidth:maxWidth:minHeight:maxHeight:)` on the root view when constraining window bounds.
- **DON'T** hardcode fixed `.frame(width: 800, height: 600)` on a `WindowGroup` root view without `.windowResizability(...)`—users will still be able to resize the outer `NSWindow`, leaving dead gray padding around your view.

### B. Liquid Glass & Visual Material Hierarchy (macOS 26 Tahoe)
- **DO** restrict Liquid Glass (`.glassEffect()`) and translucent vibrancy (`NSVisualEffectView`) strictly to the **navigation and chrome layer**: sidebars, toolbars, floating HUD overlays, and popovers floating above scrolled content.
- **DO** keep sidebar (`NavigationSplitView` source list) icons monochrome (`primary`—black in Light Mode, white in Dark Mode) on macOS Tahoe so they remain legible over dynamically refracted background content.
- **DON'T** apply `.glassEffect()` to scrollable content areas, text editors, data tables, or stacked glass-on-glass containers.

---

## 3. Menu Bar, Responder Chain & Keyboard-First Ergonomics

A native Mac app must be operable without touching the mouse. Every primary action must live in the global macOS Menu Bar (`Commands`) and wire into the active window via Focus values.

- **DO** publish window-scoped state to the menu bar using `@Entry` in `FocusedValues` and `@FocusedValue` / `@FocusedBinding`:

```swift
import SwiftUI

// 1. Define strongly-typed focus keys via @Entry
extension FocusedValues {
    @Entry var activeDocument: DocumentViewModel?
    @Entry var isFilterSidebarVisible: Binding<Bool>?
}

// 2. Attach to the active scene/view hierarchy
struct WorkspaceView: View {
    @Bindable var viewModel: DocumentViewModel
    @State private var showFilter = true

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {\n            EditorCanvasView(viewModel: viewModel)
        }
        .focusedSceneValue(\.activeDocument, viewModel)
        .focusedSceneValue(\.isFilterSidebarVisible, $showFilter)
    }
}

// 3. Consume in Menu Bar Commands with proper .disabled() guards
struct DocumentCommands: Commands {
    @FocusedValue(\.activeDocument) private var document
    @FocusedBinding(\.isFilterSidebarVisible) private var isFilterVisible

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Export Snapshot...") {
                document?.exportSnapshot()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(document == nil)
        }
        CommandMenu("View Options") {
            Toggle("Show Filter Inspector", isOn: Binding(
                get: { isFilterVisible ?? false },
                set: { isFilterVisible = $0 }
            ))
            .keyboardShortcut("f", modifiers: [.command, .option])
            .disabled(isFilterVisible == nil)
        }
    }
}
```

---

## 4. AppKit Bridging, `NSPanel` & Layout-Loop Prevention

### A. Preventing 100% CPU Layout Loops in `NSHostingController` / `NSHostingView`
By default, `NSHostingController` and `NSHostingView` enable `.intrinsicContentSize` in `sizingOptions`. When embedded inside an `NSSplitView`, `NSScrollView`, or dynamically resized `NSWindow`, flexible SwiftUI views (`ScrollView`, `.frame(maxWidth: .infinity)`) trigger recursive constraint invalidation (`_postWindowNeedsUpdateConstraints`).

- **DO** strip unneeded `sizingOptions` when the parent AppKit container owns the geometry:
```swift
let hostingController = NSHostingController(rootView: RootDetailView())
// AppKit split view / window owns the frame; disable intrinsic size feedback loops
hostingController.sizingOptions = [.minSize]
```
- **DON'T** call `nsView.needsLayout = true`, `nsView.layoutSubtreeIfNeeded()`, or mutate `@State` synchronously inside `NSViewRepresentable.updateNSView(_:context:)`. Always guard mutations with an equality check so `updateNSView` is idempotent.
- **DO** normalize coordinate origins when custom-drawing or positioning subviews in AppKit bridges by overriding `override var isFlipped: Bool { true }` (matching SwiftUI's top-left origin).

### B. Non-Activating Floating Panels (`NSPanel`) & Safe Window Closing
When building Spotlight-style launchers, HUDs, or custom status-item popovers:

```swift
import AppKit
import SwiftUI

@MainActor
final class FloatingHUDPanel: NSPanel {
    init<Content: View>(contentRect: NSRect, @ViewBuilder content: () -> Content) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // CRITICAL: Prevent use-after-free crash when closing/hiding from inside an event callback
        self.isReleasedWhenClosed = false
        self.isFloatingPanel = true
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = true
        self.backgroundColor = .clear

        let host = NSHostingView(rootView: content())
        host.sizingOptions = [.minSize]
        self.contentView = host
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
```

### C. Opening `Settings` Safely from Accessory / Menu Bar Apps
In menu bar apps (`NSApp.setActivationPolicy(.accessory)`), SwiftUI's `SettingsLink` and `openSettings()` often open the Settings window behind other apps or fail silently.
- **DO** activate the application and bring the window to front explicitly:
```swift
@MainActor
func openPreferencesFromMenuBar(openSettings: OpenSettingsAction) {
    NSApp.setActivationPolicy(.regular)
    NSApp.activate()
    openSettings()
}
```

---

## 5. File System, Sandboxing & Security-Scoped Bookmarks

In sandboxed macOS apps (`com.apple.security.app-sandbox = true`), a `URL` returned by `NSOpenPanel` or `.fileImporter` loses access permission as soon as the process exits.

- **DO** persist external folder/file access across launches using **Security-Scoped Bookmarks** and always pair `startAccessingSecurityScopedResource()` with `defer { url.stopAccessingSecurityScopedResource() }`:

```swift
import Foundation

enum SandboxBookmarkStore {
    static func saveBookmark(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    static func withScopedAccess<T>(
        bookmarkData: Data,
        refreshStore: (Data) -> Void,
        operation: (URL) throws -> T
    ) throws -> T {
        var isStale = false
        let resolvedURL = try URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        guard resolvedURL.startAccessingSecurityScopedResource() else {
            throw CocoaError(.fileReadNoPermission)
        }
        defer { resolvedURL.stopAccessingSecurityScopedResource() }

        if isStale {
            let freshData = try saveBookmark(for: resolvedURL)
            refreshStore(freshData)
        }
        return try operation(resolvedURL)
    }
}
```

---

## 6. Background Helpers (`SMAppService`), XPC Security & Distribution

### A. Login Items & Background Agents (`SMAppService`)
- **DO** use `SMAppService.mainApp` for Launch-at-Login and `SMAppService.agent(plistName:)` / `.daemon(plistName:)` for background helpers.
- **DO** check `SMAppService.mainApp.status` (`requiresApproval`, `enabled`, `notRegistered`) and call `SMAppService.openSystemSettingsLoginItems()` when the user needs to approve a background agent in System Settings.

### B. XPC Inter-Process Isolation & Peer Validation
Offload crash-prone parsers, privileged operations, or heavy I/O to an XPC Service (`Contents/XPCServices/`) or helper daemon.
- **DO** enforce cryptographic peer validation using Swift's `XPCListener` / `XPCSession` with `XPCPeerRequirement.isFromSameTeam` (or `NSXPCConnection.setCodeSigningRequirement(_:)`).
- **DON'T** validate XPC peers using `connection.processIdentifier` (PID)—PIDs are subject to TOCTOU reuse attacks.

### C. Release, Hardened Runtime & Notarization Checklist
- **Sign Inside-Out:** Sign nested binaries (`XPCServices`, `LoginItems`, Sparkle `Installer.xpc`, dylibs, frameworks) with `--options runtime --timestamp` **before** signing the outer `.app` bundle.
- **Notarize & Staple:** Always submit via `xcrun notarytool submit App.dmg --keychain-profile "Profile" --wait` and run `xcrun stapler staple App.dmg` so Gatekeeper succeeds offline.

---

## 7. Legacy / iOS-Biased (Banned) -> Native macOS Idiom Lookup

| Legacy / iOS-Biased Pattern (Banned on macOS) | Native macOS Production Idiom |
| :--- | :--- |
| `NavigationStack` as top-level app shell | `NavigationSplitView` (Sidebar + Content + Detail) with `Commands` |
| `TabView` at the bottom of a window | Toolbar-styled `TabView`, segmented picker, or `Settings` scene tabs |
| `.sheet` for non-blocking inspector properties | `.inspector(isPresented:)` or `UtilityWindow` |
| `MenuBarExtra` (`.menu`) with live timers / gauges | `NSStatusItem` + custom `NSPanel` (`.nonactivatingPanel`) |
| `window.close()` inside event handler on reusable overlay | `panel.isReleasedWhenClosed = false` + `panel.orderOut(nil)` |
| Storing raw `URL.path` in `UserDefaults` for user folders | `url.bookmarkData(options: [.withSecurityScope])` + `startAccessingSecurityScopedResource()` |
| `SMLoginItemSetEnabled` or `LSSharedFileList` | `SMAppService.mainApp.register()` / `SMAppService.agent(plistName:)` |
| Checking `NSXPCConnection.processIdentifier` (PID) for auth | `XPCPeerRequirement.isFromSameTeam` or `auditToken` code-signing requirement |
| `xcrun altool` for notarization | `xcrun notarytool submit ... --wait` + `xcrun stapler staple` |
| `NSScreen.main` assumed to be the primary display | `NSScreen.main` is the screen with the *key window*; use `NSScreen.screens.first` for primary display or check `NSEvent.mouseLocation` |
