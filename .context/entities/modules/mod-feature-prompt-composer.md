---
id: "module:feature.prompt-composer"
entityType: "Module"
title: "Prompt Composer & Voice Input"
layer: "Features"
status: "active"
valid_from: "2026-10-30"
updated_at: "2026-11-11"
superseded_by: null
tags: ["prompt-composer", "speech-analyzer", "dictation-transcriber", "context-attachments", "auto-growing-editor"]
source_files:
  - "agentic-factory/Core/Speech/SpeechAnalyzerService.swift"
  - "agentic-factory/Features/PromptComposer/Views/PromptComposerView.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerAutocompleteController.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerAutocompleteController+Actions.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel+AtMentions.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptNativeTextEditor.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptAccessoryBarView.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptPermissionModeSelectorView.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptActiveModeChipView.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptAutocompletePaletteScaffoldView.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptConnectorsResourcePickerSheet.swift"
  - "agentic-factory/Features/PromptComposer/Components/AtMentionPaletteView.swift"
  - "agentic-factory/Features/PromptComposer/Components/SlashCommandPaletteView.swift"
relations:
  - type: "IMPLEMENTS"
    target: "contract:runtime.local-permissions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.at-mentions"
  - type: "IMPLEMENTS"
    target: "contract:runtime.slash-commands"
  - type: "IMPLEMENTS"
    target: "contract:runtime.mcp-connectors"
  - type: "IMPLEMENTS"
    target: "contract:inspector.artifacts-context"
  - type: "IMPLEMENTS"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.navigation-accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "TESTED_BY"
    target: "module:tests.suite"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: Prompt Composer & Voice Input (`module:feature.prompt-composer`)

> Provides the auto-growing native `NSTextView` prompt composer, context file attachment strip, and on-device `SpeechAnalyzer` live voice dictation engine.

## 1. Architectural Responsibility
- Implements the `Features` prompt input card occupying the bottom slot of `WorkspaceView` when `WorkspaceBottomInputMode.prompt` is active.
- Streams live on-device voice transcription segments (`SpeechAnalyzer` / `DictationTranscriber`) into the composer text buffer and manages attached context files.
- Decouples speech recognition hardware from `PromptComposerViewModel` via the `SpeechTranscribing` domain contract and auto-stops recording upon prompt submission.

## 2. Key Subsystems & Types
- **`PromptComposerViewModel` & `PromptSpeechTranscriptAccumulator`** — `@MainActor @Observable` view model managing prompt text, context file attachments, focus state, and live voice dictation lifecycle.
- **`SpeechAnalyzerService`** — Actor-backed on-device speech transcription service bridging Apple's `SpeechAnalyzer` and `DictationTranscriber` APIs to `SpeechTranscribing`.
- **`PromptNativeTextEditor`** — Auto-growing `NSViewRepresentable` `NSTextView` host (`100pt ↔ 220pt`) handling `Return` to submit and `Shift + Return` for newline insertion.
- **`PromptAccessoryBarView`** — Bottom control bar hosting `PromptAddContextMenuButton` (`+`), `PromptVoiceButton` (idle `mic`, pulsing `waveform`, or permission-denied `mic.slash`), and `PromptSendButton`.
- **`PromptComposerView`** — Composes the `AppAttachmentChipView` strip, native text editor, and accessory bar inside `.appBottomInputCardChrome(isFocused:)`.
- **`PromptComposerViewModel` (Subagent Read-Only Seam)** — Replaces prompt composer with read-only `WorkspaceSubagentControlCardView` when subagents are selected and routes `requestStop` cascade conforming to [[con-runtime-subagent-orchestration]].

## 3. Graph Relations
- **Implements / Exposes:** [[con-inspector-artifacts-context]], [[con-runtime-subagent-orchestration]]
- **Depends On:** [[mod-domain]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]]
- **Governed By:** [[dec-2026-10-29-foundation-architecture]]
