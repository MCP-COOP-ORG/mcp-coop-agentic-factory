---
id: "contract:runtime.llm-models"
entityType: "Contract"
title: "Cognitive Model Modules ([THK]/[DEC]/[EXC]), User Model Catalog, Keychain & Live SSE Streaming Contract"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-03"
superseded_by: null
tags: ["macos", "swift", "swiftui", "llm", "streaming", "sse", "keychain", "fallback", "sdd"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Contracts/RuntimeContracts.swift"
  - "agentic-factory/Core/Persistence/ModelStore/ModelCatalogStore.swift"
  - "agentic-factory/Core/Persistence/ModelStore/MacOSKeychainService.swift"
  - "agentic-factory/Core/Runtime/LLM/URLSessionLLMStreamingClient.swift"
  - "agentic-factory/Core/Runtime/Kernel/AgentKernel.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift"
  - "agentic-factory/Core/Components/AppModelCatalogTableView.swift"
  - "agentic-factory/Features/Settings/Views/ModelsSettingsView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceModelModulePopoverView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: `Cognitive Model Modules & Live LLM Streaming` (`contract:runtime.llm-models`)

## Purpose
Defines the Spec-Driven Development (SDD) acceptance criteria (`AC-1 .. AC-9`), domain entities, storage schemas (`~/.mcp-coop/config/models.json` + macOS Keychain), fallback chain resolution rules, and UI invariants for the three cognitive model modules (`[THK]`, `[DEC]`, `[EXC]`), shared model catalog table, and real-time multi-turn SSE chat streaming.

## Specification Acceptance Criteria (`AC-1 .. AC-9`)
* **`AC-1` (Cognitive Module Tiles `[THK]`, `[DEC]`, `[EXC]` in Workspace)**:
  The `Pipeline -> Models` column for every agent always displays 3 module tiles (`AgentModelModuleKind`):
  - `[THK]` (`Thinking`) — locked at the top of the list (`.pinnedLocked`, identical to `[MA]` in `Agents`). All chat responses are generated through `[THK]`.
  - `[DEC]` (`Decision`) — configurable pin (`.configurable(isPinned:)`).
  - `[EXC]` (`Execution`) — configurable pin (`.configurable(isPinned:)`).
  Each tile dynamically displays the short `Title` of the primary (first active) model in that module's chain (or the `Default` model, or localized `Not Connected` when 0 models are active), while the second row displays a `.models` tag chip (`InfoTileTagCategory.models`) showing the active model count (`Models (N)`) and a native tooltip listing the ordered fallback chain.
* **`AC-2` (Model Metadata in `~/.mcp-coop/config/models.json` & API Keys in macOS Keychain)**:
  Model descriptors (`LLMModelDescriptor`: `id`, `title`, `provider`, `modelIdentifier`, `recommendedTag`, `isDefault`, `createdAt`, `updatedAt`) and per-agent module chains (`LLMModelCatalogConfiguration`) are persisted via `LLMModelCatalogStoring` (`ModelCatalogStore`) inside `~/.mcp-coop/config/models.json`, while API keys are stored exclusively via `LLMKeychainStoring` (`MacOSKeychainService` backed by `Security` framework in production and `InMemoryKeychainStore` in isolated tests).
* **`AC-3` (`Settings -> Models` Tab & Top-5 Provider Autosuggest)**:
  `SettingsSection.models` in the `.settings` group renders `ModelsSettingsView`:
  - Top section: shared `AppModelCatalogTableView` allowing the user to toggle the global `Default` model and delete saved models.
  - Bottom section: creation form with `Title`, `Provider` (manual text field with a focus-triggered Top-5 provider autosuggest bar: `OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`), `Model` (manual model ID), `API Key` (`SecureField`), recommended `Tag` (`AppSegmentedTabPicker` over `[THK] / [DEC] / [EXC]`), `Default` toggle, and save button.
* **`AC-4` (Inline `+` Module Popover & Shared Table Component)**:
  Clicking `+` (`onTopAccessoryTap`) on any `[THK]`, `[DEC]`, or `[EXC]` tile opens `WorkspaceModelModulePopoverView` anchored to that tile. It reuses `AppModelCatalogTableView` (`Core/Components`) with a trailing `Toggle` switch per model to include/exclude models in that module's fallback chain, and a bottom `Add Model` button that closes the popover and opens `SettingsModalView(initialSection: .models)`.
* **`AC-5` (Live Multi-Turn SSE Streaming via `[THK]`)**:
  Submitting a prompt in `PromptComposerView` resolves the active model chain for the current agent's `[THK]` module (explicitly enabled models in order, falling back to the `Default` model if the module's explicit list is empty), builds a multi-turn `LLMChatRequest` from the current session's `ConversationMessage` history for that agent, and streams SSE delta chunks (`URLSessionLLMStreamingClient`) directly into `AgentOutputViewModel` (`appendStreamingChunk` -> `finishStreaming`).
* **`AC-6` (Automatic Fallback Chain Execution in `[THK]`)**:
  When `2+` models are active in `[THK]` and an earlier model fails with a retryable/fallback error (`429` rate limit/quota exhaustion, `5xx` server error, auth error, or network error), `WorkspaceRuntimeCoordinator` emits a `.warning` log entry to `Inspector -> Logs` and automatically switches to the next model in the `[THK]` chain.
* **`AC-7` (Append-Only `JSONL` Persistence & Full Conversation Restoration)**:
  Completed agent responses are persisted via `AgentKernel.recordAgentResponse` as `.agentResponseEmitted` events in `events-<agentCode>.jsonl` (offloading payloads `> 64 KB` to `SessionBlobStore`). Switching conversations in `Sidebar` or relaunching the app (`restoreLastOrStartSession`) deterministically restores both user prompts and model responses via `SessionCatalogService.loadConversationHistory`.
* **`AC-8` (Live UI Status & Telemetry in `Inspector -> Logs`)**:
  While streaming a response, the active agent tile and `[THK]` module tile display a spinning activity ring (`InfoTileTopAccessory.activityRing(..., isSpinning: true)`), and `PromptComposerViewModel.isGeneratingResponse` prevents duplicate submissions. Request start, active model/provider, fallback transitions, completion, and API/network errors are logged to `Inspector -> Logs` (`info`, `warning`, `success`, `error`) and surfaced in the conversation output when all models fail.
* **`AC-9` (Zero Magic Tokens & Layer Isolation)**:
  100% of layout metrics, SF Symbols, localized strings (`en` & `ru`), and accessibility identifiers reside in `Core/` token registries, and `Core/Components/AppModelCatalogTableView` prevents any cross-feature imports between `Features/Workspace` and `Features/Settings`.
