---
id: "dec:2026-12-06.model-evals-and-learning-loop"
entityType: "DecisionLog"
title: "Model Readiness Probes & Evaluation Architecture Decisions"
summary: "Architectural decisions for save-gated soft-gate model readiness probing and offline isolation from make verify."
layer: "CrossCutting"
status: "active"
superseded_by: null
updated_at: "2026-12-06"
tags: ["model-readiness", "evaluation-architecture", "soft-gate"]
decisions:
  - id: "DEC-2026-12-06-01"
    status: "active"
    superseded_by: null
  - id: "DEC-2026-12-06-02"
    status: "active"
    superseded_by: null
relations: []
---
# Model Readiness Probes & Evaluation Architecture Decisions

Architectural rationale for LLM readiness probing and evaluation boundaries in `MCP COOP`.

## `DEC-2026-12-06-01`: Save-Gated Soft Gate Over Hard Block for Model Readiness
- **Why:** Users frequently configure offline local endpoints (Ollama/LM Studio) or custom proxies that may be temporarily stopped or lack parallel tool calling; a hard save block would prevent legitimate configuration.
- **Decision:** Run role-specific `[THK]`/`[DEC]`/`[EXC]` probes inline on significant model changes and present an explicit review step (`Apply Model` / `Apply Anyway` / `Retry` / `Cancel`) that persists the resulting `ModelReadinessPassport` status visibly in the catalog.

## `DEC-2026-12-06-02`: Strict Isolation of Live LLM Evaluations from `make verify`
- **Why:** Live LLM calls are non-deterministic, require network access and API quotas, and would break fast deterministic CI verification.
- **Decision:** Keep `EngineRuntimeTests` and `make verify` 100% mock-driven and offline, while confining live probes to explicit user-triggered `FeatureSettings` actions and future headless `make eval` runs.
