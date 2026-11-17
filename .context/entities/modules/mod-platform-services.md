---
id: "mod:platform-services"
entityType: "Module"
title: "Platform Services"
summary: "Platform Services module within build unit PlatformServices (3 source files)."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "PlatformServices"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["platform-services"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/MacOSKeychainService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Speech/SpeechAnalyzerService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/WorkspaceSystem/WorkspaceSystemService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/DomainBridgeAndKeychainTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/WorkspaceAndSpeechServicesTests.swift"
relations: []
---
# Platform Services

Platform Services module within build unit PlatformServices (3 source files).

## 1. Architectural Role
- <!-- Describe primary responsibility within the layer -->

## 2. Hard Invariants & Boundaries
- <!-- List non-negotiable isolation, dependency, or security rules -->

## 3. State & Data Rules
- <!-- Summarize state ownership, inputs, and outputs (do not list AST signatures) -->
