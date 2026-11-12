---
id: "graph:index"
entityType: "GraphIndex"
title: "index.md"
layer: "CrossCutting"
status: "active"
valid_from: "2026-10-29"
updated_at: "2026-11-12"
superseded_by: null
tags: ["architecture-map", "entry-point", "got-index"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "[[dec-2026-10-29-foundation-architecture]]"
  - type: "GOVERNED_BY"
    target: "[[dec-2026-11-02-runtime-sandbox-architecture]]"
---

# MCP Coop: Agentic Factory — Context Graph Index

> Root architectural map and entry point for the Graph-of-Thought (GoT) knowledge base across all application layers.

## Project Overview
**MCP Coop: Agentic Factory** is a native macOS 15+ SwiftUI application built with Swift 6 strict concurrency, `@Observable` state management, Clean Architecture, and zero magic tokens. It provides a three-column agentic development environment:
1. **Sidebar** — Adaptive two-level `Projects` tree and standalone `Conversations` catalog with a compact mini-rail and `Scratch -> Project` promotion.
2. **Workspace** — Multi-agent orchestration deck (`Pipeline`, `Harness`, and 3-level `Context` graph tree), event-sourced `AgentOutput` timeline, and bottom mode switcher (`Prompt` ↔ `Terminal`).
3. **Inspector** — Real-time telemetry and artifact streams (`Logs`, `Changes` with multi-file `STTextView` Diff Viewer, and Zero-Trust `Artifacts`).

---

## 1. Architectural Decisions (`CrossCutting`)
- [[dec-2026-10-29-foundation-architecture]] — Clean Architecture layer boundaries, centralized design tokens, custom split layout, live localization, and profile persistence.
- [[dec-2026-11-02-runtime-sandbox-architecture]] — Actor-isolated `AgentKernel`, two-tier `Seatbelt` / `Micro-VM` process sandbox, `git worktree` isolation, `SHA-256` hook gate, and per-agent `JSONL` event store.

## 2. App Shell & Core Infrastructure (`AppShell` & `Core`)
- [[mod-app-shell]] — Application entry point, window lifecycle, root split-view composition, toolbar controls, and menu command routing.
- [[mod-core-theme]] — Semantic color palettes, geometry dimensions, typography scale, SF Symbols, and system appearance resolution.
- [[mod-core-localization]] — Reactive runtime localization, BCP-47 bundle switching, and typed string catalog.
- [[mod-core-navigation-accessibility]] — Responder-chain focused values and stable accessibility identifiers.
- [[mod-core-components]] — Shared stateless SwiftUI primitives for info tiles, segmented pickers, inspector scaffolds, and popovers.
- [[mod-core-sandbox]] — Zero-trust filesystem boundary, `Seatbelt` process runner, Git diff/revert engines, Keychain, and `JSONL` / quarantine stores.
- [[mod-core-runtime]] — Offline `AgentKernel` actor, autonomous ReAct coding loop and tool executors, in-memory Context Graph & Swift AST scanner, Harness scanner, and LLM SSE streaming client.
- [[mod-system-harness]] — Bundled `SystemHarness` dataset loader, declarative topology graphs for orchestrator and subagents, and prompt compiler.

## 3. Domain & Feature Modules (`Domain` & `Features`)
- [[mod-domain]] — Pure `Foundation` business entities, value objects, AST & Context Graph models, ReAct tool schemas, and cross-layer protocol contracts.
- [[mod-feature-sidebar]] — Collapsible sidebar with `Projects` folder tree, `Conversations` list, search/filter bar, inline rename, and archived groups.
- [[mod-feature-workspace]] — Central workspace coordinator managing agent tiles, `Pipeline` / `Harness` / `Context` columns, cognitive model popovers, and checkout isolation selector.
- [[mod-feature-prompt-composer]] — Auto-growing prompt input card with on-device voice dictation and context file/image attachments.
- [[mod-feature-workspace-terminal]] — Embedded interactive `SwiftTerm` PTY login shell with per-conversation session pooling and dynamic ANSI theme synchronization.
- [[mod-feature-agent-output]] — Interactive event-sourced conversation timeline with checkpoint undo rollback, tool accordions, and prompt anchor rail.
- [[mod-feature-inspector]] — Auxiliary inspector column coordinating `Logs`, `Changes`, and `Artifacts` tabs with capsule sort/filter controls.
- [[mod-feature-agent-logs]] — Real-time newest-first session log stream with actor badges and severity filtering.
- [[mod-feature-agent-changes]] — Live working-tree diff stream, unpushed commits section, and centered multi-file `STTextView` Diff Viewer modal with hunk/file revert.
- [[mod-feature-agent-artifacts]] — Zero-Trust quarantined session artifact browser with category filtering and Finder reveal.
- [[mod-feature-detail-settings]] — Modal settings window for general preferences, theme/language/IDE selection, LLM model catalog management, and project configuration.

## 4. Verification Suite (`Tests`)
- [[mod-tests-suite]] — Mirrored unit (`Swift Testing`) and UI (`XCUITest`) verification suites covering runtime kernel, Seatbelt sandbox, Git worktrees, Context Graph, ReAct tools, and UI flows.

## 5. Active SDD Contracts (`Contracts`)
- [[con-theme-palette]] — Semantic color tokens, layout dimensions, typography scale, and system appearance synchronization.
- [[con-localization-catalog]] — Dynamic BCP-47 locale resolution and dual-language string catalog.
- [[con-sidebar-command-handling]] — Responder-chain keyboard shortcut routing across sidebar and workspace.
- [[con-sidebar-projects-conversations]] — Two-level project catalog, conversation lifecycle, and `Scratch -> Project` promotion.
- [[con-runtime-sandbox]] — Zero-trust path canonicalization, `Seatbelt` process isolation, `SHA-256` hooks, and append-only `JSONL` event store.
- [[con-runtime-llm-models]] — Cognitive model modules, profile tag priority over `Default`, model editing, Keychain credentials, live SSE streaming, and unified 3-contour `Rate-Limit Mode`.
- [[con-runtime-agent-manifest]] — Default orchestrator manifest, AAIF `agents.json` schema, and subagent context slicing.
- [[con-session-workspace-inspector-persistence]] — Per-session `manifest.json` state persistence, honest model toggle, and newest-first logs.
- [[con-inspector-changes-worktree]] — Sterile Git diff scanning, unpushed commits tracking, and `Branch / Worktree` checkout isolation.
- [[con-inspector-artifacts-context]] — Zero-Trust artifact quarantine store and prompt context attachments.
- [[con-runtime-harness-discovery]] — Global/local harness discovery and interactive `Harness -> Pipeline` binding.
- [[con-runtime-coding-tools-react]] — Autonomous ReAct coding loop, core file/search/command tools, and wire codecs.
- [[con-runtime-system-harness]] — Bundled markdown/JSON dataset and declarative topology graph compilation.
- [[con-agent-output-interactive-timeline]] — Interactive turn timeline, checkpoint undo rollback, process accordions, and `JSONL` replay.
- [[con-workspace-integrated-terminal]] — Embedded `SwiftTerm` PTY terminal, bottom mode switcher, and per-chat session pool.
- [[con-inspector-diff-viewer-ide]] — Multi-file `STTextView` Diff Viewer modal, selective/global revert, and external IDE launch.
- [[con-runtime-context-graph]] — In-memory Context Graph, Swift AST lexical scanner, 4-contour validator, `query_context` tool, and 3-level Context UI.
- [[con-runtime-cognitive-state-graph]] — Cognitive State-Graph (`[THK] ⇄ [DEC] → [EXC]`), 3 isolated memory branches, rotating model tile spinners, and `Loop` vs `Graph` engineering mode switcher.
- [[con-runtime-mcp-connectors]] — Official `modelcontextprotocol/swift-sdk` client runtime, streaming `Seatbelt` transport, `Keychain` / `OAuth 2.1 + PKCE`, `ToolAnnotations` cognitive routing, `Progressive Disclosure`, and `Connectors` UX.
- [[con-runtime-token-telemetry]] — End-to-end LLM token telemetry, `.context/` progressive disclosure token weight audit, 3-level `Telemetry` tile hierarchy, and dual-write OTel GenAI `JSONL` ledger.
- [[con-runtime-agent-caching]] — 5-contour agent caching architecture (`Server Prefix KV Cache`, `Branch Isolation`, `Progressive Disclosure`, `SHA-256 Read Cache`, and `Cache-Aware Observation Masking Compaction`) and two-tier cache analytics (`UI` vs `JSONL`).
- [[con-runtime-slash-commands]] — Declarative `SystemHarness` (`[SYS]`) and AAIF `SKILL.md` (`[SKILL]`) slash commands, `/` composer palette, 100% KV-cache-safe directive delivery, sticky `Read-Only` mode, interactive `/grill-me` cards, Zero-Trust `/learn` host persistence, and `/compact` checkpoints.
- [[con-runtime-subagent-orchestration]] — Declarative `SystemHarness` subagent squad (`Explorer`, `Implementer`, `Reviewer`), `[MA] -> [SA]` parallel `delegate_subagent` orchestration, `Sleep / Working / Standby / Stopped` lifecycle, role-scoped `query_context`, shared-workspace Seatbelt enforcement, and deterministic `<subagent_memory_footprint>` KV-cache preservation.
- [[con-runtime-at-mentions]] — Native `@`-mentions across 7 factory contours (`[FILE]`/`[DIR]`, `[SYM]`, `[CTX]`, `[GIT]`, `[AGENT]`, `[ART]`, `[MCP]`), hybrid composer palette, two-way inline `@token` ↔ chip sync, Smart Progressive Injection with `SHA-256` Read-Cache warmup, `[MA]` subagent delegation directives, and 100% KV-cache preservation.
- [[con-runtime-local-permissions]] — Four-tier `Local Permissions` modes (`Request Review` / `Default` / `Auto` / `Turbo`), deterministic shell AST analyzer + stateless `[DEC]` safety classifier, loopback `HTTP/CONNECT` domain proxy with `PrivateIPRangeGuard` SSRF defense, and 100% server KV-cache invariance.
- [[con-runtime-microvm-shadow]] — On-demand `Virtualization.framework` Linux `Micro-VM` warm pool (`VirtioFS RO + OverlayFS`), hybrid `Seatbelt` vs `Micro-VM` tier router, and APFS Copy-on-Write speculative shadow dry-run with multi-file diff review.
- [[con-runtime-hardened-browser]] — Hardened ephemeral `WKWebView` with `Split-Horizon` network isolation (`External Web` proxy vs single-port `Local Dev Preview`), isolated `WKContentWorld` DOM sanitizer, `SessionArtifactStore` `0o600` quarantine, declarative `[SA-4] Browser` subagent, host-verified `<browser_host_facts>`, and interactive human takeover modal.
- [[con-runtime-decisions-api]] — Non-generative System One `Decisions API` engine (`gemini-decision-1` / `Jev`, `0` output tokens), strict `[DEC]` slot isolation, optional `consult_decision` tool in `Loop` & `Graph` with `Short-Circuit` escalation, native `[DEC]` safety classifier, and `Foreman` loop-abort gate.
