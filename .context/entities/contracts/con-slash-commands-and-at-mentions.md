---
id: "con:engine-runtime.slash-and-mentions"
entityType: "Contract"
title: "KV-Cache-Safe Slash Commands, AAIF Skills & 7-Contour @-Mentions Contract"
summary: "Unified / and @ trigger grammar, tail XML injection (<slash_command_directive>, <mentioned_context>), Sticky Read-Only, /learn, and progressive @ budgets."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
tags: ["slash-commands", "at-mentions", "aaif-skills", "progressive-injection"]
relations: []
---

# KV-Cache-Safe Slash Commands, AAIF Skills & 7-Contour @-Mentions Contract

Unified / and @ trigger grammar, tail XML injection (<slash_command_directive>, <mentioned_context>), Sticky Read-Only, /learn, and progressive @ budgets.

## 1. Scope & Boundary
- Unifies built-in `[SYS]` workflow commands (`/plan`, `/grill-me`, `/goal`, `/compact`, `/learn`), user-invocable AAIF `SKILL.md` skills, and 7-contour `@`-mentions while preserving 100% Contour #1 server KV-cache prefixes.

## 2. Contract Guarantees
- **C1 (Word-Boundary, Backtick-Safe Grammar & Native Floating Menu/Submenu):** `/` and `@` triggers activate only at start-of-input or after whitespace using real UTF-16 caret offsets when preceding backtick count is even (ignoring inline/fenced code and `user@domain`). Autocomplete renders in a non-activating `NSPanel` anchored above the composer top-left (never overlapping input text or stealing focus): empty `@` displays available categories with cascading right-side submenus plus priority session items; non-empty queries collapse into ranked fuzzy search up to `30` items with full `↑`/`↓`/`→`/`←`/`Tab`/`Return`/`Esc` navigation and two-way `@token <-> chip` UTF-16 sync.
- **C2 (100% KV-Cache-Safe Tail Envelopes):** Resolving `/` or `@` never mutates `pinnedSystemPrompt`, wire `tools` schemas, or persisted `ConversationMessage.text`; directives append strictly to the outbound user message tail inside `<slash_command_directive>` and `<mentioned_context>`.
- **C3 (Honest Session & A/B Context Contours):** `Scratch` sessions expose only `[AGENT]`, `[ART]`, and `[MCP]` `@`-contours (hiding `[FILE]`, `[DIR]`, `[SYM]`, `[CTX]`, `[GIT]`), and `ContextGraphMode == .disabled` strips all `[CTX]` candidates, `<context_graph_index>`, and `query_context`.
- **C4 (Smart Progressive `@` Budgets & Read-Cache Warmup):** `[FILE]` `<= 32 KB` & `<= 400` lines and `[CTX]` nodes inject in full while seeding `ToolOutputReadCacheStore`; larger files inject `60` lines + AST outline, `[SYM]` injects `[line-10...line+45]`, `[DIR]` lists `<= 60` files + AST skeletons, and `[GIT]` caps full diffs at `24 KB` (`16 KB` stat+hunks fallback).
- **C5 (AAIF `SKILL.md` Frontmatter & Sticky Read-Only Lifecycle):** Skills honor `user-invocable`, `disable-model-invocation`, `argument-hint`, and `$ARGUMENTS`; `/plan` and `/grill-me` activate persistent `Sticky Read-Only` (`SlashCommandExecutionGate`), surfaced solely as a dismissible `Read-Only` chip in `PromptComposerControlBarView` and forcing `<subagent_delegation_directive read_only="true">` on `@subagent` mentions. Explicit `×` dismissal, `/plan` `Proceed`/`/goal`, and `/grill-me` completion (successful non-empty response without `<grill_me_question>`) persist `.stickyModeChanged(mode: nil)` in `events-coordinator-1.jsonl` so `recomputeStickyMode` never resurrects cleared modes while `Undo` deterministically restores prior checkpoints.
- **C6 (Structured Output Envelopes & Zero-Trust `/learn`):** `/grill-me` extracts `<grill_me_question>` JSON (1 question/turn with `Recommended` option), `/plan` quarantines `.plan` artifacts, and `/learn` extracts `<harness_learn_proposal>` JSON so only user-approved `HarnessLearningWriter` writes sanitized slugs to `.agents/` or `~/.mcp-coop/config/`.
