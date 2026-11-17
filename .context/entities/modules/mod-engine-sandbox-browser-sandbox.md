---
id: "mod:engine-sandbox.browser-sandbox"
entityType: "Module"
title: "EngineSandbox — Browser Sandbox"
summary: "EngineSandbox — Browser Sandbox module within build unit EngineSandbox (5 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "EngineSandbox"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["browser-sandbox"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/BrowserSessionRegistry.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/BrowserSplitHorizonPolicy.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/HardenedWebViewSessionController.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/IsolatedDOMSnapshotBridge.swift"
  - "Packages/AgenticFactoryKit/Sources/EngineSandbox/BrowserSandbox/QuarantinedWebDownloadHandler.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/HardenedBrowserSandboxTests.swift"
  - "Packages/AgenticFactoryKit/Tests/EngineSandboxTests/SandboxTestHelpers.swift"
relations: []
---
# EngineSandbox — Browser Sandbox

EngineSandbox — Browser Sandbox module within build unit EngineSandbox (5 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
