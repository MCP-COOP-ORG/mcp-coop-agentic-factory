---
id: "con:engine-runtime.llm-decisions-wire"
entityType: "Contract"
title: "LLM SSE Streaming, Decisions API & Quota Failover Contract"
summary: "Dual-dialect SSE and stateless Decisions API wire protocols, OTel token normalization, Decision slot isolation, and 3-contour rate-limit failover."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["sse-streaming", "decisions-api", "rate-limit-failover", "otel-usage"]
relations: []
---

# LLM SSE Streaming, Decisions API & Quota Failover Contract

Dual-dialect SSE and stateless Decisions API wire protocols, OTel token normalization, Decision slot isolation, and 3-contour rate-limit failover.

## 1. Scope & Boundary
- Governs outbound HTTP/SSE streaming codecs (OpenAI-compatible and Anthropic Messages), non-generative System One Decisions API calls, and module chain failover across `Thinking`, `Decision`, and `Execution`.
- Separates non-secret model/chain definitions (`~/.mcp-coop/config/models.json`) from API credentials stored exclusively via Keychain contracts.

## 2. Contract Guarantees
- **C1 (Dual SSE Tool Codecs, Parallel Collision Safety & Fail-Fast Timeout):** Fragmented `tool_calls` and `input_json_delta` SSE chunks are accumulated deterministically (resolving colliding parallel provider indices by call `id` or unindexed complete-call splits while preserving OpenAI fragmented `name` deltas and provider `thought_signature` fields), with a `30s` fail-fast `URLRequest` timeout before fallback rotation.
- **C2 (OTel Token Usage Normalization):** OpenAI requests inject `stream_options.include_usage = true` (parsed even on empty `choices: []`), Anthropic normalizes `inputTokens = uncached + cacheRead + cacheCreation`, and silent custom endpoints fall back to `UTF-8 bytes / 4`.
- **C3 (Dual-Dialect Stateless Decisions API):** Google routes to `POST /v1beta/decisions` (`x-goog-api-key`, `"input"`), OpenRouter/System One routes to `POST /api/alpha/decisions` (`Bearer`, `"state"`), supporting `noul`, `choice`, and `score` (`[A-Za-z0-9_-]{1,64}` keys) with `outputTokens == 0` and zero chat fallback.
- **C4 (Strict `Decision` Slot Isolation):** `Thinking` and `Execution` may fall back to the global `Default` model when untagged, whereas `Decision` activates strictly `.decision`-tagged models (`Models (0)` when none exist) and stores zero multi-turn chat history.
- **C5 (Calibrated `Decision` Gate Thresholds):** Auto-injects `can_resolve_without_user` (`noul`): triggers `Short-Circuit` user escalation when `can_resolve < 0.50` or `choiceConfidence < 0.65` (with non-empty `escalation_question`); command safety blocks at `hazard >= 0.50` and auto-allows only at `confidence >= 0.85`; `Foreman` aborts after `>= 2` consecutive errors when `progress < 0.30` or `abort >= 0.60`.
- **C6 (Honest Empty Chain Override):** An unset module override (`nil`) resolves profile/default chains, whereas toggling all models off (`[]`) persists an explicit `Not Connected` (`Models (0)`) state without hidden fallback.
- **C7 (Three-Contour Rate-Limit Mode & UTC Daily RPD):** When `Rate-Limited` mode is active, compaction lowers its trigger to `8,000` tokens (protecting the last `2` messages); `LLMRateLimitThrottleCoordinator` computes rolling 60-second `RPM`/`TPM` waits synchronously under `MutexBox` (zero sleep inside lock) while `ModelDailyQuotaStore` enforces persistent UTC daily `RPD` caps (never debiting local preflight/network errors), rotating ready fallback models or waiting out `Retry-After` cooldowns on `429`.
