# MCP COOP — Native macOS Agentic Development Environment & Harness Orchestrator

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="README.ru.md">🇷🇺 Русский</a>
</p>

<p align="left">
  <img src="https://img.shields.io/badge/Platform-macOS_26.0%2B-111111?style=flat-square&logo=apple" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/Swift-6.4_Strict_Memory_Safety-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.4 Strict Memory Safety" />
  <img src="https://img.shields.io/badge/Architecture-18_SPM_Targets_%2B_10_Test_Targets-0A84FF?style=flat-square" alt="18 SPM Targets + 10 Test Targets" />
  <img src="https://img.shields.io/badge/MCP-OAuth_2.1_%2B_Sandboxed_Stdio-00A67E?style=flat-square" alt="MCP Ecosystem" />
  <img src="https://img.shields.io/badge/Sandbox-Seatbelt_%2B_Linux_Micro--VM-D97706?style=flat-square" alt="Zero-Trust Sandbox" />
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/License-Source--Available_(Free_Use)-8B5CF6?style=flat-square" alt="Source-Available License" /></a>
</p>

> **Official Documentation:** **[Docs Home](docs/en/index.md)** · [01. Workspace](docs/en/01-workspace/workbench-and-themes.md) · [02. Agents & Orchestration](docs/en/02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](docs/en/03-harness-and-mcp/harness-control-deck.md) · [04. Context, Telemetry & Evals](docs/en/04-context-and-telemetry/context-graph-mission-map.md) · [05. Security & Sandboxes](docs/en/05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings & Reference](docs/en/06-settings-and-reference/unified-settings.md) · [07. Developers](docs/en/07-developers/architecture-and-building.md)

---

**MCP COOP** is a native **macOS 26.0+** agentic development environment and declarative harness orchestrator engineered in **Swift 6.4** with `.strictMemorySafety()` (`SE-0458`). It brings multi-agent coding, live MCP connectors, architectural context graphs, model readiness & regression evals, and kernel-level sandboxing into one fast, native desktop workbench.

> [!IMPORTANT]
> **Why MCP COOP?** Most AI coding wrappers squeeze every task into a single opaque chat box, scatter rules across hidden config files, waste tokens re-reading the same files, and execute shell commands with your full host privileges. **MCP COOP** turns AI engineering into an observable, secure, and cache-optimal workflow — uniting a **4-slot modular Workbench**, **dual cognitive modes (`Loop` & `Graph`) with an 11-role recursive agent squad and 7 deterministic phase-gated workflows**, a **5-ribbon Harness & MCP Control Deck**, a **12-contour self-validating Context Graph**, **Model Readiness Probes & Golden Dataset Evals**, and **two-tier Zero-Trust sandboxing**.

---

## 🧭 Platform Overview

```mermaid
flowchart TB
    subgraph Workspace["Native macOS 26 Workbench (Liquid Glass & 24-Slot ThemePalette)"]
        UI["4-Slot WorkbenchShell: Projects · Conveyor Chat & Orchestration Deck · Composer & Terminal · Source Control & Diagnostics"]
    end

    subgraph Intelligence["Cognitive Orchestration, Context & Quality"]
        WF["Loop & Graph Modes (Thinking ⇄ Decision → Execution) + 11-Role Agent Tree & 7 Phase-Gated Workflows (#H-N Handoffs)"]
        HR["Harness Control Deck (Rules, Skills, Hooks, MCP, Learned Guardrails) + 5-Contour KV Cache"]
        CG["Context Graph Mission Map (Visual Steering · Opt-In Drift Routine) · 3-Zone Telemetry · Quick A/B Guard & Golden Evals"]
    end

    subgraph Security["Zero-Trust Execution & OS Boundary"]
        SBX["Tier 1 Seatbelt SBPL · Tier 2 Linux Micro-VM · APFS Shadow Dry-Run · Anti-SSRF Proxy · Zero-Secret Gateway · Split-Horizon Browser"]
    end

    Workspace --> Intelligence --> Security
```

---

## 📚 Official Product Documentation

Start at the **[Documentation Home](docs/en/index.md)** or jump directly to any section:

| Section | Focus | Guides Included |
| :-: | :--- | :--- |
| **01** | **[Workspace & Native UI](docs/en/01-workspace/workbench-and-themes.md)** | [Workbench & Themes](docs/en/01-workspace/workbench-and-themes.md) · [Conveyor Chat](docs/en/01-workspace/conveyor-chat.md) · [Slash Commands & `@`-Mentions](docs/en/01-workspace/slash-commands-and-mentions.md) · [Terminal, Diff & Diagnostics](docs/en/01-workspace/terminal-diff-and-diagnostics.md) |
| **02** | **[Agents & Orchestration](docs/en/02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md)** | [Cognitive Engine (`Loop` vs `Graph`)](docs/en/02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [Pipeline, Roles & Workflows](docs/en/02-agents-and-orchestration/pipeline-and-subagents.md) · [Hardened Live Browser](docs/en/02-agents-and-orchestration/live-browser.md) |
| **03** | **[Harness & MCP Ecosystem](docs/en/03-harness-and-mcp/harness-control-deck.md)** | [5-Ribbon Harness Control Deck](docs/en/03-harness-and-mcp/harness-control-deck.md) · [MCP Connectors & OAuth 2.1](docs/en/03-harness-and-mcp/mcp-connectors.md) |
| **04** | **[Context, Telemetry & Evals](docs/en/04-context-and-telemetry/context-graph-mission-map.md)** | [Context Graph Mission Map](docs/en/04-context-and-telemetry/context-graph-mission-map.md) · [Caching, Quotas & Telemetry](docs/en/04-context-and-telemetry/caching-quotas-and-telemetry.md) · [Model Readiness & Evals](docs/en/04-context-and-telemetry/model-readiness-and-evals.md) |
| **05** | **[Security & Sandboxes](docs/en/05-security-and-sandboxes/zero-trust-and-seatbelt.md)** | [Zero-Trust & Seatbelt](docs/en/05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [Linux Micro-VM & Shadow Dry-Run](docs/en/05-security-and-sandboxes/microvm-and-shadow-dry-run.md) · [Audit & Local Storage](docs/en/05-security-and-sandboxes/audit-and-storage.md) |
| **06** | **[Settings & Reference](docs/en/06-settings-and-reference/unified-settings.md)** | [Unified Settings Reference](docs/en/06-settings-and-reference/unified-settings.md) · [Keyboard Shortcuts & FAQ](docs/en/06-settings-and-reference/keyboard-shortcuts-and-faq.md) |
| **07** | **[Developers](docs/en/07-developers/architecture-and-building.md)** | [Architecture, Building & Verification](docs/en/07-developers/architecture-and-building.md) |

---

## 🏗️ High-Level Project Layout

For deep architectural invariants, actor isolation rules, and module dependency graphs, see the authoritative engineering handbook in **[spec/ARCHITECTURE.md](spec/ARCHITECTURE.md)**.

```text
├── App/                        # Thin macOS 26 entry shell (MCP COOP.app)
├── Packages/AgenticFactoryKit/ # Modular Swift 6.4 SPM package (17 library targets + EvalCLI + 10 hostless test targets)
├── UITests/                    # XCUITest suite targeting accessibility identifiers
├── docs/                       # Bilingual hierarchical product documentation (docs/en/* & docs/ru/*)
├── spec/ARCHITECTURE.md        # Authoritative engineering & architecture handbook
├── .context/                   # 12-contour self-validating Knowledge Graph
├── scripts/                    # Developer automation, static audit, and context sync tools
└── Makefile                    # prep, format, audit, deadcode, verify, eval, ui-test, ship, ship-open
```

---

## 🚀 Quick Start

1. **Prerequisites:** **macOS 26.0+** (Apple Silicon recommended for optional Tier-2 Linux Micro-VM execution) and **Xcode** with **Swift 6.4**.
2. **Build & Run:**
   - Open `agentic-factory.xcodeproj` in Xcode, select **`AgenticFactoryApp`**, and press `⌘R`.
   - Or run the full 6-contour verification gate and install the Release app to `/Applications/MCP COOP.app`:
     ```bash
     make ship-open
     ```
3. **Configure Models & Connectors:**
   - Press `⌘,` to open **Settings → Models** and connect `OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`, or local OpenAI-compatible endpoints — API keys stay exclusively in **macOS Keychain**, and built-in **Model Readiness Probes** verify each model's capabilities on save.
   - Open **Settings → Connectors** to enable curated presets (`GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, `Filesystem`) or add custom `Stdio` / `Streamable HTTP` MCP servers.
4. **Run Your First Structured Workflow:**
   - Type **`/grill-me`** to clarify requirements one question at a time in Read-Only mode, then **`/plan`** to build a structured plan with a 1-click **Proceed** button. Use **`@`** to attach files, Swift symbols, Git diffs, or Context Graph nodes, or paste up to **3 screenshots** via **`⌘V`**.
5. **Verify Before Shipping or Opening a PR:**
   - Review Git changes in the right sidebar's **Changes** tab, open the multi-file **Diff Viewer** (with `#H-N` handoff attribution, `.context/` impact popover, and 1-click **Reject & Explain** back to the composer), or run 2 parallel isolated candidates with **Speculative Arena / Race (`Race 2x` / `/race`)** on instant **APFS Shadow Dry-Run** clones.
   - Contributors: run `make verify` before opening a Pull Request (and optional `make eval` for headless model regression benchmarks).

---

## 🤝 Community & Contributing

We welcome engineers, AI researchers, and macOS developers who want to co-evolve **MCP COOP** — whether refining cognitive workflows, authoring new Harness skills and MCP connectors, hardening sandbox policies, or improving native macOS ergonomics.

- **Contributing Guide:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **Security Policy:** [SECURITY.md](SECURITY.md)
- **Code of Conduct:** [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)
- **Key Developer:** **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

## 📄 License

**MCP COOP** is distributed under the **[MCP Coop Source-Available & Free Use License](LICENSE.md)**:

- **Free to Use & Open Code:** Free to download, build locally, run, and audit every line of source code.
- **Upstream Contributions Welcome:** Forking is permitted strictly for submitting Pull Requests back to this official repository.
- **No Unauthorized Reuse:** Copying, modifying for external use, redistributing standalone forks, or reusing code/prompts in third-party projects is prohibited.

Copyright (c) 2026 **MCP Coop** · Key Developer: **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

<p align="right">
  <strong>Open Full Documentation →</strong> <a href="docs/en/index.md">MCP COOP Docs Home →</a>
</p>
