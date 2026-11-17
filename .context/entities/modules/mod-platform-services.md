---
id: "mod:platform-services"
entityType: "Module"
title: "Platform Services"
summary: "Thin OS adapter module wrapping Security Keychain storage, on-device SpeechAnalyzer dictation, and desktop workspace/IDE integration behind Domain contracts."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
unit: "PlatformServices"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["keychain-store", "speech-dictation", "desktop-integration"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/MacOSKeychainService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Speech/SpeechAnalyzerService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/WorkspaceSystem/WorkspaceSystemService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/DomainBridgeAndKeychainTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/WorkspaceAndSpeechServicesTests.swift"
relations:
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
---
# Platform Services

Thin OS adapter module wrapping Security Keychain storage, on-device SpeechAnalyzer dictation, and desktop workspace/IDE integration behind Domain contracts.

## 1. Architectural Role
- Implements MacOSKeychainService (with deterministic InMemory fallback for tests), streaming SpeechAnalyzerService voice transcription, and WorkspaceSystemService (folder picker, Finder reveal, clipboard, external IDEs, Obsidian deep links).
- Shields EngineRuntime and UI stores from direct Security, Speech, and desktop utility framework coupling.

## 2. Hard Invariants & Boundaries
- Never persists secrets to UserDefaults or plaintext files, never imports SwiftUI or AppStrings, and never leaks AppKit types into package signatures.

## 3. State & Data Rules
- Manages scoped Keychain items and active audio/transcription stream lifecycles behind Sendable protocols.
