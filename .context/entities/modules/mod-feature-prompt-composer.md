---
id: "module:feature.prompt-composer"
entityType: "Module"
title: "Features.PromptComposer — Standalone Agent Prompt Composer & Live On-Device SpeechAnalyzer Voice Input"
layer: "Features"
status: "active"
valid_from: "2026-10-30"
updated_at: "2026-11-04"
superseded_by: null
tags: ["macos", "swift", "swiftui", "appkit", "speech-analyzer", "dictation-transcriber", "prompt-composer", "add-context", "attachments", "nstextview", "nsscrollview", "auto-growing", "view-model", "observable", "clean-architecture"]
source_files:
  - "agentic-factory/Domain/Models/SpeechTranscriptionModels.swift"
  - "agentic-factory/Domain/Contracts/SpeechTranscribing.swift"
  - "agentic-factory/Core/Speech/SpeechAnalyzerService.swift"
  - "agentic-factory/Features/PromptComposer/Views/PromptComposerView.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptNativeTextEditor.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptAccessoryBarView.swift"
  - "agentic-factoryTests/Features/PromptComposer/ViewModels/PromptComposerViewModelTests.swift"
  - "agentic-factoryUITests/Features/PromptComposer/PromptComposerUITests.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.PromptComposer` (`module:feature.prompt-composer`)

## Responsibility
Provides a standalone, self-contained AI agent prompt composer module (`Features/PromptComposer`) modeled after macOS desktop AI chat clients (ChatGPT, Claude, Cursor), integrated with Apple's on-device `SpeechAnalyzer` / `DictationTranscriber` engine via Clean Architecture (`Domain` + `Core` + `Features`).

## Clean Architecture Breakdown (`Domain` / `Core` / `Features`)
* **`Domain` Layer (`SpeechTranscriptionModels.swift`, `SpeechTranscribing.swift`):**
  * `SpeechTranscriptionSegment` (`text: String`, `isFinal: Bool`), `VoiceInputFailureReason` (`.microphonePermissionDenied`, `.speechModelUnavailable`, `.audioCaptureFailed`), `VoiceRecordingState` (`.idle`, `.recording`, `.failed(...)`).
  * `PromptSpeechTranscriptAccumulator`: pure value-type accumulator composing `Base + Finalized + Volatile` live transcription segments without duplicate spaces.
  * `TimedTranscriptionRun` & `BilingualTranscriptMerger`: pure domain algorithm merging primary and secondary system language segments (e.g., `ru-RU` and `en-US`) by time overlap and `transcriptionConfidence`.
  * `PromptSpeechDomainVocabulary`: domain technical vocabulary (`MCP`, `Coop`, `Agentic Factory`, `Pipeline`, `Harness`, `Context`, etc.) passed into `AnalysisContext.contextualStrings`.
  * `@MainActor protocol SpeechTranscribing`: dependency inversion contract decouples `PromptComposerViewModel` from `Speech` and `AVFoundation`.
* **`Core` Layer (`SpeechAnalyzerService.swift`):**
  * Implements `SpeechTranscribing` using `AVCaptureDevice`, `CaptureInputSequenceProvider`, `SpeechAnalyzer`, `DictationTranscriber` (`.progressiveLongDictation` with `.frequentFinalization`, `.transcriptionConfidence`, and `.audioTimeRange`), and `AssetInventory` with cascade resolution of up to 2 installed system locales (`Locale.preferredLanguages`).
  * Opens macOS Microphone Privacy settings (`AppSystemURLs.microphonePrivacySettings`) when microphone permission is denied.
* **`Features` Layer (`PromptComposerViewModel.swift`, `PromptAccessoryBarView.swift`, `PromptComposerView.swift`):**
  * `PromptComposerViewModel` streams `SpeechTranscriptionSegment`s into `promptText`, auto-stops recording on `submitPrompt()`, and opens macOS Privacy Settings if clicked while in `.failed(.microphonePermissionDenied)` state.
  * `PromptAccessoryBarView` renders the Cursor-style circular `26pt` `PromptVoiceButton` (`mic` in idle, contrasting circle with animated `waveform` + pulsing ring indicator in active recording, and `mic.slash` with a tooltip guiding to System Settings when permission is denied) and `PromptSendButton` over a unified `PromptCircularActionButton` component.
