# UITestContract.md — UI Test Infrastructure & Deterministic Execution Contract

Authoritative specification for macOS UI Testing (`agentic-factoryUITests`, macOS 26.0+, Swift 6.4).
Defines environment variables, demo seeding contracts, Screen Object patterns, accessibility conventions, timing policies, and architectural ceilings.

---

## 1. Scope & Execution Principles

UI tests run native macOS automation via `XCTest` and `XCUIApplication` against the host application (`AgenticFactoryApp` / `MCP COOP.app`).

### Non-Negotiable Rules
1. **Zero Sleep Policy (`0` hardcoded sleeps):**
   - Direct calls to `Thread.sleep`, `Task.sleep`, or `sleep()` are strictly prohibited in assertions and screen objects.
   - All state transitions, element interactions, and content assertions must synchronize using explicit expectation predicates:
     `app.waitAndTap(...)` or `app.waitForPredicate(timeout: ...)`.
   - The only exception is structured pacing inside demonstration tours (`runTourChapter(pacing:)`), where delay is governed strictly by the `MCP_COOP_DEMO_PACING` environment variable.
2. **100% Deterministic Selectors via `UITestAccessibilityIDs`:**
   - No string literals or raw UI labels (such as `"Settings"`, `"Send"`, or Russian/English localized titles) inside test locators.
   - All locators must reference canonical constants in `UITestAccessibilityIDs.*`, which mirror `AppAccessibilityIDs.*` from `DesignSystem`.
   - On macOS, SwiftUI containers expose as `Group` rather than `Other`. Always query containers and generic elements via `app.element(id)` (`descendants(matching: .any)[id].firstMatch`), NEVER `app.otherElements[id]`.
   - Note: `DSModalFrame`'s close button currently exposes the language-independent SF Symbol identifier `"xmark"`, so close sheets via `modalElement.buttons["xmark"].firstMatch.waitAndTap()`.
3. **Hermetic File-System & Keychain Isolation:**
   - Every test run allocates an ephemeral temporary directory (`NSTemporaryDirectory()/mcp-coop-uitest-<UUID>`) passed as `MCP_COOP_PROFILE_ROOT`.
   - Tear-down strictly deletes the temporary directory.
   - `MCP_COOP_DISABLE_KEYCHAIN=1` forces in-memory mock keychain stores, preventing macOS keychain access prompt dialogs.
4. **State-Change Assertions:**
   - Every tap or keystroke must be verified by asserting the resultant UI state change (e.g. sheet presentation, selected tab mutation, badge counter update, or list population).
5. **AGENTS.md Compliance:**
   - Swift test files must stay `<= 500` lines.
   - Every `.swift` file must start with the standard 4-line `ABOUTME` header.
   - Language rules: Swift headers, docstrings, and comments in the user's language (Russian); identifiers, English documentation, and commit messages in English.

---

## 2. Environment Variables Specification

The test harness and demo mode recognize the following environment keys:

| Environment Variable | Allowed Values | Purpose & Behavioral Contract |
| :--- | :--- | :--- |
| `MCP_COOP_PROFILE_ROOT` | `/path/to/ephemeral/dir` | Overrides profile root directory. Directs configurations, logs, session stores, and scratch directories to the isolated directory. |
| `MCP_COOP_DISABLE_KEYCHAIN` | `1` or `true` | Replaces system macOS Keychain with `InMemoryKeychainStore`. Eliminates OS password prompts. |
| `MCP_COOP_UI_DEMO_SEED` | `1` or `true` | Activates deterministic offline demo seeding during `bootstrap()`. Seeds rich projects, sessions, orchestration, source control diffs, and diagnostics. |
| `MCP_COOP_UI_LOCALE` | `en` or `ru` | Forces application locale on launch regardless of system settings (defaults to `en` in demo/test mode). |
| `MCP_COOP_DEMO_PACING` | Floating-point (e.g. `0.8`) | Duration in seconds for demonstration pauses between tour chapters. Ignored or 0 during fast headless CI test runs. |
| `MCP_COOP_DEMO_RECORDING` | `1` or `0` | When set to `1`, disables non-essential animations and stabilizes window geometry for video tour recording. |

---

## 3. Screen Object Pattern & Chapter Automation

All UI interactions are encapsulated into Screen Objects conforming to or extending `UITestScreenBase`:

```swift
final class WorkbenchScreen: UITestScreenBase {
    @discardableResult
    func selectCenterTab(_ slug: String) -> Self {
        let tabButton = app.buttons[UITestAccessibilityIDs.Shell.centerMainTab(slug)]
        tabButton.waitAndTap()
        return self
    }

    @discardableResult
    func runTourChapter(title: String, pacing: TimeInterval, action: () throws -> Void) rethrows -> Self {
        try action()
        if pacing > 0 {
            app.demoPause(pacing)
        }
        return self
    }
}
```

### Tour Execution Contract
- `runTourChapter(title:pacing:action:)` executes the step, verifies the assertion, and applies pacing only when `pacing > 0`.
- Fast automated tests pass `pacing: 0` for sub-second execution.
- Tour recording scripts provide `MCP_COOP_DEMO_PACING=1.2` to capture clear screen transitions.

---

## 4. Zero-Trust Escalation & Modal Testing Hooks

When `MCP_COOP_UI_DEMO_SEED=1`, the `#if DEBUG` container provides deterministic triggers and sample requests for security modals:
- **Shadow Dry-Run Review:** `af.sourceControl.shadowReviewModal` (trigger: `/demo-dry-run` or `MCP_COOP_UI_DEMO_MODAL=dry-run`)
- **Browser Takeover:** `af.diagnostics.browser.modal` (trigger: `/demo-browser` or `MCP_COOP_UI_DEMO_MODAL=browser`)
- **Command & Untrusted Hook Escalations:** `af.modal.escalationContainer` (triggers: `/demo-escalate-cmd`, `/demo-escalate-hook` or `MCP_COOP_UI_DEMO_MODAL=escalate-cmd|escalate-hook`)
- **MCP Permissions:** `af.modal.escalationAllowOnceButton`, `af.modal.escalationAllowSessionButton`, `af.modal.escalationDenyButton` (trigger: `/demo-escalate-mcp` or `MCP_COOP_UI_DEMO_MODAL=escalate-mcp`)

Every modal can be triggered deterministically via seeded demo slash commands or `MCP_COOP_UI_DEMO_MODAL` without needing an active network connection or real LLM backend.

---

## 5. Architectural Ceilings & Verification

- Target: `UITests` (macOS UI Testing Bundle)
- Host: `AgenticFactoryApp` (`MCP COOP.app`)
- Running via CLI:
  ```bash
  make ui-test
  make record-tour
  xcodebuild test -project agentic-factory.xcodeproj -scheme AgenticFactoryApp -only-testing:UITests
  ```
