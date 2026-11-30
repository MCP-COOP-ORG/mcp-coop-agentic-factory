# MCP COOP Documentation

> **Docs:** **Home** · [01. Workspace](01-workspace/workbench-and-themes.md) · [02. Agents](02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](06-settings-and-reference/unified-settings.md) · [07. Developers](07-developers/architecture-and-building.md)

---

Welcome to the official documentation for **MCP COOP** — a native **macOS 26.0+** agentic development environment and declarative harness orchestrator built in **Swift 6.4**.

MCP COOP turns AI-assisted software engineering from a single opaque chat box into an observable, cache-optimal, and Zero-Trust desktop workbench. Whether you are shipping production features every day, configuring team-wide rules and MCP servers, or auditing sandbox boundaries and token budgets, these guides walk you through every capability step by step.

```mermaid
flowchart LR
    Start["1. Connect Models & Open a Project"] --> Work["2. Collaborate in Conveyor Chat & Orchestration Deck"]
    Work --> Extend["3. Extend via Harness Rules, Skills, Hooks & MCP"]
    Extend --> Observe["4. Inspect Context Graph & Telemetry Quotas"]
    Observe --> Protect["5. Execute Safely in Seatbelt, Micro-VM & Shadow Dry-Run"]
```

---

## 5-Minute Quick Start & Onboarding

Follow these five steps to go from first launch to your first verified multi-agent workflow:

1. **Install & Launch (`macOS 26.0+`)**
   Launch **MCP COOP.app** (Apple Silicon is recommended if you plan to use the optional Tier-2 Linux Micro-VM sandbox). Choose your preferred theme (`System`, `Light`, or `Warm Graphite`) and interface language (`English` or `Russian`) anytime via **`⌘,` → Appearance**.
2. **Connect Your First AI Model (`⌘,` → Models)**
   Add an API key for `OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`, or a local OpenAI-compatible endpoint. Every key is stored exclusively in **macOS Keychain** — never in plaintext JSON. Optionally add your model's `RPM` / `TPM` / `RPD` quotas, context window, and `$/1M` pricing so the Telemetry Observatory can track live rings and cost.
3. **Open a Project or Start a Scratch Chat**
   Click the folder button in the left sidebar to bind a local repository, or switch to **Conversations** and press **`⌘N`** to start an isolated **Scratch** chat that you can promote to a full project later in one click.
4. **Run Your First Structured Workflow**
   Type **`/grill-me`** to clarify requirements one question at a time in Read-Only mode, then **`/plan`** to generate a structured implementation plan with a 1-click **Proceed** button. Use **`@`** to attach exact files, Swift symbols, Git diffs, or architecture graph nodes, or paste up to **3 screenshots** with **`⌘V`**.
5. **Review Safely Before Shipping**
   Watch live tool execution in the Conveyor timeline, inspect Git changes in the right sidebar's **Changes** tab, open the multi-file **Diff Viewer**, or drop into the built-in terminal with **`⌘J`**. Risky shell commands can be previewed inside an instant **APFS Shadow Dry-Run** clone before touching your working tree.

---

## Complete Documentation Map

### 01 · Workspace & Native macOS UI
Master the 4-slot macOS 26 desktop workbench, themes, conversation flow, and built-in developer tools.
- **[Workbench & Themes](01-workspace/workbench-and-themes.md)** — 4-slot `WorkbenchShell`, active-pinned project accordion, 3-character auto-search, Scratch promotion, 24-slot `Light` & `Warm Graphite` themes, macOS 26 Tahoe Liquid Glass, and live EN/RU localization.
- **[Conveyor Group Chat](01-workspace/conveyor-chat.md)** — Multi-agent conveyor timeline, non-blocking FIFO prompt queue (`Edit` / `Remove` / `Run now`), 16-bucket anchor rail, drag-and-drop & `⌘V` image attachments (up to 3), safe-default `Undo`, and floating interactive overlays.
- **[Slash Commands & `@`-Mentions](01-workspace/slash-commands-and-mentions.md)** — Complete reference for all 5 built-in `/` workflows (`/plan`, `/grill-me`, `/goal`, `/compact`, `/learn`), user-invocable AAIF skills, and all 7 `@`-mention contours.
- **[Terminal, Diff & Diagnostics](01-workspace/terminal-diff-and-diagnostics.md)** — Built-in PTY terminal (`⌘J`), multi-file syntax-highlighted Diff Viewer, and trailing sidebar (`Logs` 5-kind filter, flat `A`/`M`/`D` `Changes` with Commit/Push, and quarantined `Artifacts`).

### 02 · Agents & Orchestration
Understand how MCP COOP thinks, decides, delegates to specialists, and supervises live web browsing.
- **[Cognitive Engine: `Loop` vs `Graph`](02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md)** — Dual engineering modes (`Loop` vs `Graph` `[THK] ⇄ [DEC] → [EXC]`), zero-output-token `Decisions API` arbitration, Foreman loop protection, model fallback chains, and Rate-Limit Mode.
- **[Pipeline Mission Control & Subagents](02-agents-and-orchestration/pipeline-and-subagents.md)** — Fixed 3-tier Pipeline dashboard, resident subagent squad (`Explorer`, `Implementer`, `Reviewer`, `Browser`), session-scoped Pin & Drag-and-Drop, cascade Stop, and warm Standby memory.
- **[Hardened Live Browser (`[SA-4]`)](02-agents-and-orchestration/live-browser.md)** — Ephemeral WebKit isolation, Split-Horizon networking (`External Web` vs `Local Dev Preview`), domain & download policies, prompt-injection stripping, and live Human Handoff takeover.

### 03 · Harness & MCP Ecosystem
Configure reusable rules, skills, lifecycle hooks, and live external tool servers without editing scattered JSON files.
- **[5-Ribbon Harness Control Deck](03-harness-and-mcp/harness-control-deck.md)** — Live Global & Local discovery of `Rules`, AAIF `Skills`, chronological `Hooks`, and `MCP Servers`, per-agent inheritance (`Session Override` → `Role Default` → baseline), and host-confirmed `/learn`.
- **[MCP Connectors & OAuth 2.1](03-harness-and-mcp/mcp-connectors.md)** — Sandboxed `Stdio` & remote `Streamable HTTP` servers, native `OAuth 2.1 + PKCE (S256)`, Keychain zero-plaintext storage, curated presets, SHA-256 rug-pull pinning, and `Eager` vs `Lazy` Progressive Disclosure.

### 04 · Context Graph & Telemetry
Eliminate blind `grep` loops, maximize server KV-cache hits, and monitor real-time token and quota economics.
- **[Context Graph Mission Map](04-context-and-telemetry/context-graph-mission-map.md)** — Interactive force-directed canvas with 3 lenses (`Architecture`, `Tokens`, `Health & Live`), 3-stage progressive retrieval, 12-contour self-validation, Live Radar pulses, and Obsidian sync.
- **[Caching, Quotas & Telemetry Observatory](04-context-and-telemetry/caching-quotas-and-telemetry.md)** — 5-contour KV-cache engine, 3-zone Telemetry Observatory, `N+1` overlapping turn split charts, concentric `RPM`/`TPM`/`RPD` quota rings, UTC daily rollover, and OpenTelemetry JSONL ledgers.

### 05 · Security & Sandboxes
Defend against the OWASP Agentic Top 10 with kernel-level sandboxing, hypervisor containers, and speculative dry-runs.
- **[Zero-Trust Model & Tier-1 Seatbelt](05-security-and-sandboxes/zero-trust-and-seatbelt.md)** — OWASP Agentic threat model, 4-tier Local Permissions, static shell AST + stateless `[DEC]` safety classifier, Deny-Default Seatbelt SBPL, Anti-SSRF Egress Proxy, Zero-Secret Keychain Gateway, and Output DLP.
- **[Tier-2 Linux Micro-VM & APFS Shadow Dry-Run](05-security-and-sandboxes/microvm-and-shadow-dry-run.md)** — 1-click SHA-256 Linux Micro-VM setup, warm standby pool, CPU/RAM quotas, fail-closed routing, and speculative APFS Copy-on-Write Shadow Dry-Run diff review.
- **[Audit Logs & Local Storage](05-security-and-sandboxes/audit-and-storage.md)** — Complete `~/.mcp-coop/` directory layout, `0o700`/`0o600` POSIX permissions, append-only JSONL session & security audit ledgers, `> 64 KB` CAS blobs, and `<= 10 MB` artifact quarantine.

### 06 · Settings & Quick Reference
Look up every preference, keyboard shortcut, and troubleshooting tip in one place.
- **[Unified Settings Reference](06-settings-and-reference/unified-settings.md)** — Every tab, card, toggle, and stepper inside Unified Settings (`General`, `Appearance`, `Models`, `Connectors`, `Conversations`, and per-Project Settings).
- **[Keyboard Shortcuts & FAQ](06-settings-and-reference/keyboard-shortcuts-and-faq.md)** — Complete macOS shortcut table, daily workflow cheat-sheet, and common troubleshooting answers.

### 07 · Developers & Contributors
Explore the native Swift 6.4 architecture and run the automated verification pipeline locally.
- **[Architecture, Building & Verification](07-developers/architecture-and-building.md)** — Native macOS 26 / Swift 6.4 (`SE-0458`) design, 17-target 5-layer DAG, 10 hostless `Swift Testing` targets, `make verify`, and `make ship`.

---

<p align="right">
  <strong>Start Reading →</strong> <a href="01-workspace/workbench-and-themes.md">01. Workbench & Themes →</a>
</p>
