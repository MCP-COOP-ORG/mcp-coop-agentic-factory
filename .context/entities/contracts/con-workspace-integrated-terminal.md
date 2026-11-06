---
id: "contract:workspace.integrated-terminal"
entityType: "Contract"
title: "Workspace Integrated PTY Terminal (SwiftTerm, Prompt ↔ Terminal Icon Switcher, ⌘J Shortcut, 100pt↔220pt Unified Card Chrome, Per-Chat Session Pool & Dynamic Theme Sync) Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-06"
updated_at: "2026-11-06"
superseded_by: null
tags: ["macos", "swift", "swiftui", "appkit", "terminal", "swiftterm", "pty", "workspace", "sdd", "clean-architecture"]
source_files:
  - "agentic-factory/Domain/Models/WorkspaceBottomInputMode.swift"
  - "agentic-factory/Core/Theme/Models/ThemePalette.swift"
  - "agentic-factory/Core/Theme/Models/AppDesignTokens.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs.swift"
  - "agentic-factory/Core/Navigation/AppFocusedValues.swift"
  - "agentic-factory/Core/Components/AppBottomInputCardChromeModifier.swift"
  - "agentic-factory/Features/PromptComposer/Views/PromptComposerView.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Models/WorkspaceTerminalThemeAdapter.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionController.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Controller/WorkspaceTerminalSessionPool.swift"
  - "agentic-factory/Features/WorkspaceTerminal/Views/WorkspaceTerminalView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceBottomControlBarView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel.swift"
  - "agentic-factory/Features/Workspace/Views/WorkspaceView.swift"
  - "agentic-factory/ContentView.swift"
  - "agentic-factory/agentic_factoryApp.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "DEPENDS_ON"
    target: "contract:theme.palette"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Workspace Integrated PTY Terminal` (`contract:workspace.integrated-terminal`)

> **MANDATORY SUBAGENT ORIENTATION (`SA-1`, `SA-2`, `SA-3`)**: Every subagent working on this feature MUST read this entire SDD contract before editing any file so all layers (`Domain`, `Core`, `Features/WorkspaceTerminal`, `Features/Workspace`, `AppShell`) understand the complete system context and adhere to the exact same type signatures, token names, and architectural invariants.

---

## 1. Purpose & End-to-End Architecture
Embeds a real interactive macOS pseudo-terminal (`PTY`) powered by **`SwiftTerm` (`LocalProcessTerminalView`)** into the bottom area of `WorkspaceView`, sharing the same bottom slot as `PromptComposerView`.
- **Agent vs User Separation**: Autonomous agent `run_command` tool executions remain 100% isolated inside `SandboxProcessRunner` (`sandbox-exec` Seatbelt profile + sterile environment). The embedded `SwiftTerm` terminal is an interactive login shell (`/bin/zsh -l`) for the developer, opened directly in the active chat's `rootDirectoryPath`.
- **End-to-End Data Flow**:
  1. `WorkspaceBottomControlBarView` sits directly above the bottom input card: on the leading side is `WorkspaceCheckoutSelectorView` (showing active branch / `Worktree` / `Scratch`), and on the trailing side is `AppSegmentedTabPicker` in `.sortBarIconOnly` mode switching `WorkspaceBottomInputMode` (`.prompt` ↔ `.terminal`, shortcut `⌘J`).
  2. When `.prompt` is active, `PromptComposerView` is displayed (`100pt` min height, expanding up to `220pt` as multiline text is typed).
  3. When `.terminal` is active, `WorkspaceTerminalView` is displayed immediately at `220pt` height (`theme.dimensions.workspacePromptMaxHeight`), reusing `.appBottomInputCardChrome(isFocused:)` for 100% visual parity.
  4. `WorkspaceTerminalSessionPool` maintains one live `WorkspaceTerminalSessionController` per chat (`sessionID: UUID`) in memory for the duration of the app process. Switching between `[MA]` and `[SA-1..3]` within the same chat or switching between chats in the sidebar preserves the live `LocalProcessTerminalView` instance and scrollback buffer.
  5. When the user changes isolation mode (`Direct Checkout` ↔ `Work in a New Worktree`), promotes `Scratch -> Project`, or types `exit`, the controller automatically restarts/updates the shell in the current `rootDirectoryPath`.
  6. Executing commands in the terminal (`Return` key) or switching back from `.terminal` to `.prompt` triggers `onTerminalActivityDidOccur?()`, which invokes `WorkspaceRuntimeCoordinator.refreshActiveSessionChanges()` and `refreshActiveSessionArtifacts()` so `Inspector -> Changes` and the Git branch pill update automatically.

---

## 2. Acceptance Criteria (`AC-1 .. AC-8`)

* **`AC-1` (`SwiftTerm` Real PTY Login Shell)**:
  - Uses `SwiftTerm.LocalProcessTerminalView` running the user's login shell (`ProcessInfo.processInfo.environment["SHELL"]` fallback `"/bin/zsh"`, `args: ["-l"]`).
  - Supports native `Tab` completion, arrow history, `Ctrl+C`, `Ctrl+L` / `⌘K`, and full ANSI escape sequences.
* **`AC-2` (Trailing Icon-Only Mode Switcher & `⌘J` Shortcut)**:
  - `WorkspaceBottomControlBarView` places `WorkspaceCheckoutSelectorView` on `.leading` and `AppSegmentedTabPicker` (`config: .sortBarIconOnly`) on `.trailing`.
  - Two modes in `WorkspaceBottomInputMode`: `.prompt` (`AppSymbols.workspaceInputModePrompt = "text.bubble"`) and `.terminal` (`AppSymbols.workspaceInputModeTerminal = "terminal"`).
  - `⌘J` (`AppShortcuts.toggleTerminalKey = "j"`) toggles between `.prompt` and `.terminal` via `WorkspaceCommandHandling.toggleBottomInputMode()` and transfers keyboard focus (`firstResponder`).
* **`AC-3` (Unified Card Height Scale `100pt ↔ 220pt` & Shared Card Chrome)**:
  - `ThemeDimensions.Prompt.minHeight = 100`, `ThemeDimensions.Prompt.maxHeight = 220`.
  - Both `PromptComposerView` and `WorkspaceTerminalView` apply `.appBottomInputCardChrome(isFocused:)` from `Core/Components/AppBottomInputCardChromeModifier.swift`.
  - In `.terminal` mode, the card is fixed at `220pt` height with clean internal padding and zero internal toolbars.
* **`AC-4` (`rootDirectoryPath` Synchronization & Auto-Restart on `exit`)**:
  - Terminal spawns with `currentDirectory = authority.rootDirectoryPath`.
  - Calling `synchronizeWorkingDirectory(_ newPath: String)` when `authority.rootDirectoryPath` changes restarts the shell in the new directory.
  - When the user types `exit` (`processTerminated`), the controller automatically respawns a fresh login shell in `rootDirectoryPath` unless `isTerminatedIntentionally == true`.
* **`AC-5` (In-Memory Per-Chat `sessionID` Persistence & Cleanup)**:
  - `WorkspaceTerminalSessionPool` keys controllers by `sessionID: UUID` (one shared terminal per chat across `[MA]` and `[SA-1..3]`).
  - Deleting a conversation calls `removeTerminalSession(for: sessionID)` to terminate the PTY process cleanly.
* **`AC-6` (Dynamic Theme Synchronization `WarmGraphiteTheme` ↔ `LightTheme`)**:
  - `WorkspaceTerminalThemeAdapter` maps `any ThemePalette` to `nativeBackgroundColor`, `nativeForegroundColor`, `caretColor`, monospaced font, and 16 ANSI `SwiftTerm.Color` entries on the fly without restarting the shell.
* **`AC-7` (Reactive `Inspector -> Changes` & Branch Sync)**:
  - Pressing `Return` in the terminal (debounced by `350ms`) or switching from `.terminal` to `.prompt` fires `WorkspaceViewModel.onTerminalActivityDidOccur`, triggering `refreshActiveSessionChanges()` and `refreshActiveSessionArtifacts()`.
* **`AC-8` (Clean Architecture, `SRP` Zero God-Files & Zero Magic Tokens)**:
  - `Domain` imports only `Foundation`.
  - Every file in `Features/WorkspaceTerminal/` has a single responsibility (`< 180` lines).
  - 100% of metrics, symbols, localized strings (`en` & `ru`), and accessibility IDs reside in centralized token catalogs.

---

## 3. Canonical Cross-Layer Type Signatures (Exact Contracts for `SA-1`, `SA-2`, `SA-3`)

### 3.1. `Domain/Models/WorkspaceBottomInputMode.swift` (`SA-1`)
```swift
import Foundation

nonisolated public enum WorkspaceBottomInputMode: String, CaseIterable, Identifiable, Sendable, Codable {
    case prompt
    case terminal

    public var id: String { rawValue }
    public var isTerminal: Bool { self == .terminal }
}
```

### 3.2. `Core/` Tokens, Shortcuts, Strings, Accessibility IDs & Shared Card Chrome (`SA-1`)
- **`ThemeDimensions.Prompt` (`ThemePalette.swift`)**:
  - `public let minHeight: CGFloat = 100`
  - `public let maxHeight: CGFloat = 220`
  - `public let terminalHorizontalPadding: CGFloat = 12`
  - `public let terminalVerticalPadding: CGFloat = 10`
  - `public let terminalFontSize: CGFloat = 12`
  - `public let terminalCommandRefreshDebounceMilliseconds: Int = 350`
- **`AppSymbols` (`AppDesignTokens.swift`)**:
  - `public static let workspaceInputModePrompt = "text.bubble"`
  - `public static let workspaceInputModeTerminal = "terminal"`
- **`AppFocusedValues.swift`**:
  ```swift
  @MainActor
  public protocol WorkspaceCommandHandling: AnyObject {
      func toggleBottomInputMode()
  }

  public extension FocusedValues {
      @Entry var workspaceCommandHandler: (any WorkspaceCommandHandling)?
  }

  // Inside AppShortcuts:
  public static let toggleTerminalKey: KeyEquivalent = "j"
  ```
- **`AppStrings.swift` & `Localizable.xcstrings` (`en` / `ru`)**:
  - `public static var workspaceInputModePromptTitle: String` (`"workspace.inputMode.prompt.title"`, EN: `"Prompt"`, RU: `"Промпт"`)
  - `public static var workspaceInputModePromptTooltip: String` (`"workspace.inputMode.prompt.tooltip"`, EN: `"Prompt Mode ⌘J"`, RU: `"Режим промпта ⌘J"`)
  - `public static var workspaceInputModeTerminalTitle: String` (`"workspace.inputMode.terminal.title"`, EN: `"Terminal"`, RU: `"Терминал"`)
  - `public static var workspaceInputModeTerminalTooltip: String` (`"workspace.inputMode.terminal.tooltip"`, EN: `"Terminal Mode ⌘J"`, RU: `"Режим терминала ⌘J"`)
  - `public static var workspaceInputModeToggleMenuTitle: String` (`"workspace.inputMode.toggleMenu"`, EN: `"Toggle Prompt / Terminal"`, RU: `"Переключить Промпт / Терминал"`)
- **`AppAccessibilityIDs.swift`**:
  - `public static let workspaceBottomModePicker = "workspace.bottom.modePicker"`
  - `public static let workspaceBottomModePrompt = "workspace.bottom.mode.prompt"`
  - `public static let workspaceBottomModeTerminal = "workspace.bottom.mode.terminal"`
  - `public static let workspaceTerminalContainer = "workspace.terminal.container"`
  - `public static let workspaceTerminalSurface = "workspace.terminal.surface"`
- **`Core/Components/AppBottomInputCardChromeModifier.swift`**:
  ```swift
  import SwiftUI

  public struct AppBottomInputCardChromeModifier: ViewModifier {
      public let isFocused: Bool
      @Environment(\.theme) private var theme

      public init(isFocused: Bool) {
          self.isFocused = isFocused
      }

      public func body(content: Content) -> some View {
          content
              .background(
                  RoundedRectangle(cornerRadius: theme.dimensions.workspacePromptCornerRadius, style: .continuous)
                      .fill(theme.surfaceSidebar)
              )
              .overlay(
                  RoundedRectangle(cornerRadius: theme.dimensions.workspacePromptCornerRadius, style: .continuous)
                      .strokeBorder(
                          isFocused ? theme.textMuted : theme.borderSubtle,
                          lineWidth: theme.dimensions.dividerThickness
                      )
                      .allowsHitTesting(false)
              )
      }
  }

  public extension View {
      func appBottomInputCardChrome(isFocused: Bool) -> some View {
          modifier(AppBottomInputCardChromeModifier(isFocused: isFocused))
      }
  }
  ```

### 3.3. `Features/WorkspaceTerminal/` Module (`SA-2`)
- **`WorkspaceTerminalThemeAdapter.swift`**:
  - `@MainActor public enum WorkspaceTerminalThemeAdapter`
  - `public static func apply(theme: any ThemePalette, to terminalView: LocalProcessTerminalView)`
  - `public static func makeANSIColors(for theme: any ThemePalette) -> [SwiftTerm.Color]`
- **`WorkspaceTerminalSessionController.swift`**:
  ```swift
  @Observable
  @MainActor
  public final class WorkspaceTerminalSessionController: Identifiable {
      public let sessionID: UUID
      public private(set) var rootDirectoryPath: String
      public var isFocused: Bool = false
      public private(set) var processRestartCount: Int = 0
      public private(set) var isTerminatedIntentionally: Bool = false
      public var onCommandSubmitted: (() -> Void)?
      public var id: UUID { sessionID }

      public init(
          sessionID: UUID,
          rootDirectoryPath: String,
          autoStartProcess: Bool = !SandboxTokens.isRunningInUnitTestProcess,
          onCommandSubmitted: (() -> Void)? = nil
      )
      public func startShellIfNeeded()
      public func synchronizeWorkingDirectory(_ newPath: String)
      public func applyTheme(_ theme: any ThemePalette)
      public func focus()
      public func unfocus()
      public func terminateSession()
  }
  ```
- **`WorkspaceTerminalSessionPool.swift`**:
  ```swift
  @MainActor
  public final class WorkspaceTerminalSessionPool {
      public var onTerminalCommandSubmitted: (() -> Void)?
      public private(set) var activeSessionIDs: Set<UUID>
      public init(autoStartProcesses: Bool = !SandboxTokens.isRunningInUnitTestProcess)
      public func controller(for sessionID: UUID, rootDirectoryPath: String) -> WorkspaceTerminalSessionController
      public func existingController(for sessionID: UUID) -> WorkspaceTerminalSessionController?
      public func synchronizeWorkingDirectory(_ newPath: String, for sessionID: UUID)
      public func applyThemeToAll(_ theme: any ThemePalette)
      public func removeSession(for sessionID: UUID)
      public func removeAllSessions()
  }
  ```
- **`WorkspaceTerminalView.swift`**:
  ```swift
  public struct WorkspaceTerminalView: View {
      @Bindable public var controller: WorkspaceTerminalSessionController
      public init(controller: WorkspaceTerminalSessionController)
  }
  ```

### 3.4. `Features/Workspace/` Integration (`SA-3`)
- **`WorkspaceBottomControlBarView.swift`**:
  - Extends `WorkspaceBottomInputMode: AppSegmentedTabItem` (`title`, `systemImage`, `tooltip`, `accessibilityID`).
  - Renders `HStack` with `WorkspaceCheckoutSelectorView` on `.leading`, `Spacer()`, and `AppSegmentedTabPicker(items: availableModes, selectedItem: selectedMode, config: .sortBarIconOnly, accessibilityID: AppAccessibilityIDs.workspaceBottomModePicker, onSelect: onSelectMode)` on `.trailing`.
- **`WorkspaceViewModel.swift`**:
  - Conforms to `WorkspaceCommandHandling`.
  - Properties & methods:
    - `public var availableBottomInputModes: [WorkspaceBottomInputMode]`
    - `public var selectedBottomInputMode: WorkspaceBottomInputMode`
    - `public let terminalSessionPool: WorkspaceTerminalSessionPool`
    - `public var onTerminalActivityDidOccur: (() -> Void)?`
    - `public var activeTerminalController: WorkspaceTerminalSessionController`
    - `public func selectBottomInputMode(_ mode: WorkspaceBottomInputMode)`
    - `public func toggleBottomInputMode()`
    - `public func removeTerminalSession(for sessionID: UUID)`
