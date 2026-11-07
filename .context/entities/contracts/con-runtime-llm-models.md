---
id: "contract:runtime.llm-models"
entityType: "Contract"
title: "Cognitive LLM Modules & SSE"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-03"
updated_at: "2026-11-07"
superseded_by: null
tags: ["cognitive-modules", "sse-streaming", "keychain", "fallback-chain", "model-catalog"]
source_files: []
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

## 3. Key Protocols & Domain Types
- **`AgentModelModuleKind` & `LLMModelDescriptor`** — Domain types defining the `[THK]`/`[DEC]`/`[EXC]` module roles, provider metadata, model IDs, and default flags.
- **`LLMModelCatalogStoring` & `LLMKeychainStoring`** — Storage protocols separating `~/.mcp-coop/config/models.json` persistence from macOS Keychain API key management.
- **`LLMStreamingClientProtocol`** — Async streaming protocol implemented by `URLSessionLLMStreamingClient` for OpenAI and Anthropic SSE endpoints.
- **`AppModelCatalogTableView`** — Reusable `Core/Components` table view shared by `ModelsSettingsView` and `WorkspaceModelModulePopoverView`.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-runtime]], [[mod-core-components]], [[mod-feature-workspace]], [[mod-feature-detail-settings]], [[mod-feature-agent-output]], [[mod-feature-agent-logs]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
