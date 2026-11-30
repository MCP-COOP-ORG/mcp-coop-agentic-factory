---
id: "flow:app.live-browser-handoff-and-navigation"
entityType: "Workflow"
title: "Hardened Live Browser Viewport, Telemetry & Human Handoff Workflow"
summary: "End-to-end flow for the XL hardened live browser modal: AppKit-shielded Observe/Takeover viewport, live WebKit telemetry, Split-Horizon manual navigation, security audit reset, and handoff resume."
layer: "Composition"
status: "active"
updated_at: "2026-11-30"
tags: ["live-browser", "human-handoff", "split-horizon", "webkit-telemetry"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-feature-diagnostics]]"
  - type: "ROUTES_TO"
    target: "[[mod-presentation-state]]"
  - type: "ROUTES_TO"
    target: "[[mod-app-composition]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-browser-sandbox]]"
  - type: "ROUTES_TO"
    target: "[[mod-domain]]"
  - type: "USES"
    target: "[[con-hardened-browser-split-horizon]]"
  - type: "USES"
    target: "[[con-session-ledger-and-quarantine-storage]]"
---

# Hardened Live Browser Viewport, Telemetry & Human Handoff Workflow

End-to-end flow for the XL hardened live browser modal: AppKit-shielded Observe/Takeover viewport, live WebKit telemetry, Split-Horizon manual navigation, security audit reset, and handoff resume.

## 1. Execution Pipeline
- **Step 1 (Modal Opening & Viewport Slot Injection):** `WorkbenchModalHostModifier` presents the `.extraLarge` `BrowserTakeoverModalWidget` either manually from chat or automatically on `BrowserSessionRegistry.onHandoffTriggered`, injecting `BrowserWebViewHostRepresentable` into the generic `viewportContent` slot so `FeatureDiagnostics` never imports `WebKit` or `AppKit`.
- **Step 2 (AppKit Read-Only Shield & Responsive Viewport):** `BrowserHostContainerView` mounts `HardenedWebViewProviding.hostView` with layer corner clipping (`DSRadius.sm`) and blocks AppKit `hitTest(_:)`/`scrollWheel(with:)` in `Observe` mode; switching `[Desktop | Tablet | Mobile]` resizes the centered canvas and updates `customUserAgent` via `DiagnosticsActionPort`.
- **Step 3 (Live Telemetry & Manual Split-Horizon Navigation):** `HardenedWebViewSessionController` streams KVO progress, TLS status, SPA URL updates, HTTP status codes, and `ContinuousClock` load durations through `RuntimeEventStreamBinder` into `DiagnosticsStore`; user URL submissions validate `BrowserURLPolicyTokens.allowedNetworkSchemes` first, wipe ephemeral website data on cross-horizon switches, and enforce `SandboxEgressProxyService` domain confirmation.
- **Step 4 (Audit, Screenshot, External Open & Handoff Resume):** `BrowserSecurityAuditPopover` surfaces host-verified origins/downloads/injections and triggers `resetEphemeralData()`; footer actions capture `0o600` PNG screenshots into `SessionArtifactStore`, open validated `http`/`https` URLs via `NSWorkspace.shared.open`, and on Resume Agent clear `pendingHandoff`, return to `Observe`, and submit a continuation turn to the active idle chat session.

## 2. Behavioral & Failure Guarantees
- **G1 (Zero Cross-Layer WebKit Leakage):** `WebKit` remains encapsulated inside `EngineSandbox`, AppKit hosting stays inside `AppComposition`, and all UI/state communication traverses `Domain` value objects and `DiagnosticsActionPort`.
- **G2 (Non-Destructive Policy Rejection & Non-Bypassable Isolation):** Blocked URL schemes and per-project `blockedDomains`/`allowedDomains` rules reject before wiping active `localhost` sessions; `BrowserDownloadPolicy` gates downloads (`<= 10 MB`, `0o600` quarantine or `.denyAll`), and camera/microphone capture plus element fullscreen are unconditionally denied.
