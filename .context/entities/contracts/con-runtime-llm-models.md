---
id: "contract:runtime.llm-models"
entityType: "Contract"
title: "Cognitive LLM Modules & SSE"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-10"
superseded_by: null
tags: ["cognitive-modules", "sse-streaming", "keychain", "fallback-chain", "model-catalog", "rate-limit-mode", "model-editing"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/LLMModelDomainModels.swift"
  - "agentic-factory/Domain/Models/Runtime/LLMModelCatalogConfiguration.swift"
  - "agentic-factory/Core/Runtime/LLM/URLSessionLLMStreamingClient.swift"
  - "agentic-factory/Core/Runtime/LLM/LLMRateLimitThrottleCoordinator.swift"
  - "agentic-factory/Core/Runtime/Cache/CacheAwareContextCompactor.swift"
  - "agentic-factory/Core/Runtime/Kernel/Graph/CognitiveNodeChainExecutor.swift"
  - "agentic-factory/Core/Components/AppModelCatalogTableView.swift"
  - "agentic-factory/Features/Settings/Views/ModelsSettingsView.swift"
  - "agentic-factory/Features/Settings/Components/ModelsSettingsFormSectionView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceModelModulePopoverView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Cognitive LLM Modules & SSE (`contract:runtime.llm-models`)

> Defines the `[THK]`, `[DEC]`, and `[EXC]` cognitive model modules, `~/.mcp-coop/config/models.json` catalog, macOS Keychain secret storage, fallback chains, and live SSE streaming.

## 1. Scope & Architectural Invariants
- Structures every agent's cognitive pipeline around three model modules (`[THK]` Thinking, `[DEC]` Decision, `[EXC]` Execution) with ordered per-module fallback chains.
- Separates non-secret model metadata (`~/.mcp-coop/config/models.json` via `ModelCatalogStore`) from API credentials (`MacOSKeychainService` in production and `InMemoryKeychainStore` in tests).
- Shares `AppModelCatalogTableView` in `Core/Components` between `Features/Workspace` inline popovers and `Features/Settings` model management without cross-feature imports.

## 2. Acceptance Criteria
- **`AC-1` (Cognitive Module Tiles `[THK]`, `[DEC]`, `[EXC]`):** Displays `.pinnedLocked` `[THK]` and configurable `[DEC]`/`[EXC]` tiles in `Pipeline -> Models`, showing the primary active model title (or `Not Connected`) and a `Models (N)` badge.
- **`AC-2` (`models.json` Catalog & Keychain Secrets):** Persists `LLMModelDescriptor` and module chains via `LLMModelCatalogStoring` while storing API keys exclusively via `LLMKeychainStoring`.
- **`AC-3` (`Settings -> Models` Tab & Top-5 Provider Autosuggest):** Renders `ModelsSettingsView` with the shared catalog table and a creation form offering focus-triggered Top-5 provider autosuggest (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`).
- **`AC-4` (Inline `+` Module Popover):** Opens `WorkspaceModelModulePopoverView` from any `[THK]`/`[DEC]`/`[EXC]` tile to toggle models in that module's fallback chain or jump to `Settings -> Models`.
- **`AC-5` (Live Multi-Turn SSE Streaming via `[THK]`):** Builds a multi-turn `LLMChatRequest` from session history and streams SSE delta chunks (`URLSessionLLMStreamingClient`) directly into `AgentOutputViewModel`.
- **`AC-6` (Automatic Fallback Chain Execution):** Automatically advances to the next active model in the module chain on retryable `429`, `5xx`, auth, or network errors while emitting a `.warning` log entry.
- **`AC-7` (Append-Only JSONL Persistence & Restoration):** Records completed responses in `events-<agentCode>.jsonl` and deterministically restores multi-turn conversation history across session switches and app restarts.
- **`AC-8` (Live UI Activity Rings & Inspector Telemetry):** Spins activity rings on active agent and module tiles during streaming and logs request lifecycle events to `Inspector -> Logs`.
- **`AC-9` (Zero Magic Tokens & Layer Isolation):** Keeps all layout metrics, symbols, localized strings, and shared table views inside `Core`.
- **`AC-10` (Profile Tag Priority & Fallback-Only `Default` Model):** Automatically activates all models matching `model.recommendedTag == module` for each cognitive module (`[THK]`, `[DEC]`, `[EXC]`) in fallback order. Uses the global `Default` model (`isDefault == true`) strictly as a fallback for generative modules (`[THK]`, `[EXC]`) when they have zero profile-tagged models of their own; `.decision` (`[DEC]`) never auto-substitutes `defaultModel` (remaining `Models (0)` unless a `.decision` model is registered, see [[con-runtime-decisions-api]]).
- **`AC-11` (Enabled-First Sorting in Module Popover):** Sorts models inside `WorkspaceModelModulePopoverView` (`sortedModelsForModulePopover(for:module:)`) so that currently enabled models for that module always appear first (in their active chain order), followed by disabled profile-tagged models for that module, and finally other catalog models. Displays the `Default` badge inside a module popover only when that module has no profile-tagged models of its own.
- **`AC-12` (In-Place Model Editing in `Settings -> Models`):** Provides an edit action (`AppSymbols.modelEdit`) on each catalog row that populates `ModelsSettingsFormSectionView` with the existing model's fields (`title`, `provider`, `modelIdentifier`, `recommendedTag`, `isDefault`), preserves the existing Keychain API key when the key field is left blank, and offers a `Cancel` action to exit edit mode.
- **`AC-13` (Unified `AgentAPIRateLimitMode` & 3-Contour Quota Protection):** Exposes a global `API Rate Limits` switcher (`Unlimited` vs `Rate-Limited`) in `Settings -> Models` persisted via `AppProfileStore.apiRateLimitMode`. When `.rateLimited` is active, applies a unified 3-contour strategy across all providers:
  1. **Tight Context Budget (TPM Protection):** `CacheAwareContextCompactor` lowers the observation-masking trigger threshold to `8,000` tokens and protects only the last `2` messages so multi-step loops fit inside narrow `16K–250K TPM` windows.
  2. **Per-Model Sliding Window & Pacing (`LLMRateLimitThrottleCoordinator`):** Tracks 60-second sliding `RPM`/`TPM` windows and minimum inter-request pacing per model using `Synchronization.Mutex` and `ContinuousClock`.
  3. **Smart Chain Rotation & `Retry-Cooldown` on `429`:** Prioritizes ready (non-throttled) models in multi-model module chains without waiting, and when a single-model chain (or the entire chain) hits `429` quota exhaustion, waits for the cooldown window and retries automatically instead of failing the turn.

## 3. Key Protocols & Domain Types
- **`AgentModelModuleKind`, `LLMModelDescriptor`, `LLMModelCatalogConfiguration` & `AgentAPIRateLimitMode`** — Domain types defining `[THK]`/`[DEC]`/`[EXC]` module roles, profile-first fallback chain resolution, popover sorting, and rate-limit mode configuration.
- **`LLMRateLimitThrottleCoordinator`** — `Sendable` sliding-window RPM/TPM tracker, chain rotation selector, and `429` retry-cooldown coordinator.
- **`LLMModelCatalogStoring` & `LLMKeychainStoring`** — Storage protocols separating `~/.mcp-coop/config/models.json` persistence from macOS Keychain API key management.
- **`LLMStreamingClientProtocol`** — Async streaming protocol implemented by `URLSessionLLMStreamingClient` for OpenAI and Anthropic SSE endpoints.
- **`AppModelCatalogTableView` & `ModelsSettingsFormSectionView`** — Reusable `Core/Components` table view and `Features/Settings` create/edit form component.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-core-components]], [[mod-feature-workspace]], [[mod-feature-detail-settings]], [[mod-feature-agent-output]], [[mod-feature-agent-logs]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
