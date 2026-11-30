---
id: "mod:platform-services"
entityType: "Module"
title: "Platform Services"
summary: "Thin OS adapter module wrapping Security Keychain storage, on-device SpeechAnalyzer dictation, and desktop workspace/IDE integration behind Domain contracts."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
unit: "PlatformServices"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: []
tags: ["keychain-store", "speech-dictation", "desktop-integration"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/MacOSKeychainService+Async.swift"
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
- Implements MacOSKeychainService as a unified single-item JSON secrets vault trusted across launches via code signing (with InMemoryKeychainStore for tests), streaming SpeechAnalyzerService voice transcription, and WorkspaceSystemService.
- Shields EngineRuntime and UI stores from direct Security, Speech, and desktop utility framework coupling.

## 2. Hard Invariants & Boundaries
- Never persists secrets to UserDefaults or plaintext files, never imports SwiftUI or AppStrings, and never leaks AppKit types into package signatures.

## 3. State & Data Rules
- Consolidates all LLM API keys and MCP server secrets into one Keychain vault item serialized on a dedicated serial `ipcQueue` (with async non-blocking wrappers and zero cooperative Mutex stalls over `securityd`), `@concurrent` IDE scanning, and active audio stream lifecycles behind Sendable protocols.
