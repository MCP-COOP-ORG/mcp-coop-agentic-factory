---
id: "mod:engine-sandbox.browser-sandbox"
entityType: "Module"
title: "EngineSandbox — Browser Sandbox"
summary: "Hardened ephemeral WKWebView controller enforcing Split-Horizon network isolation, isolated-world DOM sanitization, and 0o600 download quarantine."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Containerization"]
tags: ["browser-isolation", "split-horizon", "dom-sanitizer"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/BrowserSessionRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/BrowserSplitHorizonPolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Delegates.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Lifecycle.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+Telemetry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController+ViewportAndNavigation.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/IsolatedDOMSnapshotBridge.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/QuarantinedWebDownloadHandler+AsyncIO.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/QuarantinedWebDownloadHandler.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/HardenedBrowserSandboxTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/HardenedBrowserViewportAndHardeningTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/SandboxTestHelpers.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/ZeroTrustSandboxV2Tests.swift"
relations:
  - type: "CONTAINS"
    target: "[[con-hardened-browser-split-horizon]]"
---
# EngineSandbox — Browser Sandbox

Hardened ephemeral WKWebView controller enforcing Split-Horizon network isolation, isolated-world DOM sanitization, and 0o600 download quarantine.

## 1. Architectural Role
- Operates non-persistent WKWebView sessions separated into External Web (via loopback egress proxy) vs single-port Local Dev Preview horizons, detecting login/CAPTCHA human handoffs and denying camera/microphone/fullscreen access.
- Extracts prompt-injection-sanitized [ref=N] accessibility DOM snapshots in an isolated WKContentWorld, streams KVO/HTTP/load-time telemetry, adapts Desktop/Tablet/Mobile User-Agent presets, and quarantines downloads up to 10 MB.

## 2. Hard Invariants & Boundaries
- Marks WebKit session controllers @MainActor for framework affinity without exposing WebKit or NSImage types in Domain/UI contracts; exposes opaque hostView for AppComposition mounting and wipes ephemeral data before manual cross-horizon switches.

## 3. State & Data Rules
- Tracks ephemeral per-session web controllers, verified <browser_host_facts> navigation ledgers, and live BrowserPageTelemetrySnapshot updates in BrowserSessionRegistry.
