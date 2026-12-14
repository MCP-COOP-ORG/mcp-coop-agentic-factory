---
id: "mod:platform-services"
entityType: "Module"
title: "Platform Services"
summary: "Thin OS adapter module wrapping Security Keychain storage, on-device SpeechAnalyzer dictation, Sparkle 2 auto-updates, and desktop workspace/IDE integration behind Domain contracts."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-14"
unit: "PlatformServices"
execution: "nonisolated"
visibility: "package"
constraints: ["zero-swiftui-imports", "package-visibility-only"]
allowed_deps: ["Sparkle"]
tags: ["keychain-store", "speech-dictation", "desktop-integration"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Feedback/FeedbackScreenshotPicker.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Feedback/FeedbackService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/KeychainSecItemBackend.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/MacOSKeychainService+Async.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Keychain/MacOSKeychainService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Speech/SpeechAnalyzerService.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Updates/SparkleCustomUserDriver.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/Updates/SparkleUpdateEngine.swift"
  - "Packages/AgenticFactoryKit/Sources/PlatformServices/WorkspaceSystem/WorkspaceSystemService.swift"
test_files:
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/DomainBridgeAndKeychainTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/FeedbackServiceTests.swift"
  - "Packages/AgenticFactoryKit/Tests/PlatformServicesTests/WorkspaceAndSpeechServicesTests.swift"
relations:
  - type: "USES"
    target: "[[con-mcp-connectors-and-progressive-disclosure]]"
---
# Platform Services

Thin OS adapter module wrapping Security Keychain storage, on-device SpeechAnalyzer dictation, and desktop workspace/IDE integration behind Domain contracts.

## 1. Architectural Role
- Implements `MacOSKeychainService` + `KeychainSecItemBackend` as a unified single-item JSON secrets vault preferring macOS Data Protection Keychain with automatic fallback to `login.keychain-db` on `errSecMissingEntitlement` (preserving Personal Team `Apple Development` signing compatibility, silent non-interactive migration, and `InMemoryKeychainStore` for tests), streaming `SpeechAnalyzerService` voice transcription, and `WorkspaceSystemService`.
- Shields `EngineRuntime` and UI stores from direct `Security`, `Speech`, and desktop utility framework coupling.

## 2. Hard Invariants & Boundaries
- Never persists secrets to `UserDefaults` or plaintext files, never triggers modal Keychain prompts during legacy migration (non-interactive auth context), never imports `SwiftUI` or `AppStrings`, and never leaks `AppKit` types into package signatures.

## 3. State & Data Rules
- Consolidates all LLM API keys and MCP server secrets into one Data Protection Keychain vault item (falling back to legacy Keychain on `errSecMissingEntitlement`) serialized on a dedicated serial `ipcQueue` (with async non-blocking wrappers and zero cooperative Mutex stalls over `securityd`), `@concurrent` IDE scanning, and active audio stream lifecycles behind `Sendable` protocols.
