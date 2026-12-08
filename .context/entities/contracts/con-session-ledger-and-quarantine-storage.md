---
id: "con:engine-sandbox.session-and-quarantine"
entityType: "Contract"
title: "Event-Sourced JSONL Ledger, Artifact Quarantine & Workspace Diff Contract"
summary: "Append-only JSONL + >64KB/>32KB blob event & handoff sourcing, per-session manifest snapshots, 0o600 artifact quarantine, and Git/APFS diff & revert rules."
layer: "Infrastructure"
status: "active"
updated_at: "2026-12-08"
tags: ["jsonl-event-sourcing", "artifact-quarantine", "workspace-diff", "session-manifest"]
relations: []
---

# Event-Sourced JSONL Ledger, Artifact Quarantine & Workspace Diff Contract

Append-only JSONL + >64KB blob event sourcing, per-session manifest snapshots, 0o600 artifact quarantine, and Git/APFS unified diff & revert rules.

## 1. Scope & Boundary
- Defines durable `~/.mcp-coop/` session persistence, Zero-Trust file/attachment quarantine, and workspace change/diff reconciliation across Git worktrees, APFS snapshots, and `Scratch` sandboxes.

## 2. Contract Guarantees
- **C1 (Lossless Per-Agent JSONL, `#H-N` Handoff Ledger & Blob Offloading):** Conversation turns, ReAct steps, cognitive branches, mentions, and compactions append to `sessions/<id>/events-<agentID>.jsonl` (`0o600`, offloading payloads `> 64 KB`), while `#H-N` `HandoffEnvelope` records append to `handoffs.jsonl` (`0o600`, offloading bodies `> 32 KB` into `SessionBlobStore` `blobs/<sha256>.blob` with SHA-256 verification and turn-based Undo truncation).
- **C2 (Isolated `manifest.json` & Scratch Retention Guard):** Per-session model chain overrides, disabled harness IDs, checkout isolation mode, and UI filter states persist in `manifest.json`; empty `Scratch` cleanup preserves any session where `hasCustomWorkspaceOrInspectorState == true`.
- **C3 (Zero-Trust `0o700`/`0o600` Artifact Quarantine):** Ingested attachments and generated `Plans`/`Walkthroughs` live under `sessions/<id>/artifacts/<kind>/` with `+x` stripped, `lstat` symlink rejection, `ProtectedPathPolicy` secret blocking, and a `10 MB` cap (`<= 64 KB` UTF-8 inline prompt injection).
- **C4 (Deterministic Change Tree & Unpushed Commits):** Modified paths form a compact `A -> Z` directory prefix tree (`git status --porcelain=v1 -z` + `--numstat -z`, or `<= 1 MB` snapshot fallback for non-Git folders) paired with `@{u}..HEAD` unpushed commit stats.
- **C5 (Unified Diff Segments & Boundary-Validated Revert):** Diff documents combine `git diff --unified=0` (or Anchored Myers Diff for non-Git/Scratch) with expandable `AgentDiffCollapsedRange` segments; single-file and bulk reverts validate every target via `PathCanonicalizer`.
- **C6 (Explicit Multi-Session Attribution, Dual-Channel Bus & Worktree Teardown):** Every JSONL append, blob offload, hook record, and `manifest.json` timestamp update requires an explicit `sessionID` from the owning turn (reading a global active session is forbidden); `SecurityAuditLedgerStore` rotates `0o600` JSONL logs at `<= 10 MB`, `AgentEventBus` splits unbounded control/audit streams from bounded `.turnDelta` ring buffers, and deleting an `.isolatedSnapshot` session removes its `~/.mcp-coop/sandbox/worktrees/<sessionID>-*` checkout via serialized `git worktree remove --force`.
