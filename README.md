# MCP Coop: Agentic Factory - AI Workflows & Harness Wizard

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="README.ru.md">🇷🇺 Русский</a>
</p>

<p align="left">
  <img src="https://img.shields.io/badge/Platform-macOS_15.0%2B-111111?style=flat-square&logo=apple" alt="macOS 15.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0_Strict_Concurrency-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/UI-SwiftUI_%2B_%40Observable-0A84FF?style=flat-square" alt="SwiftUI" />
  <img src="https://img.shields.io/badge/MCP-swift--sdk_0.12.1-00A67E?style=flat-square" alt="MCP Swift SDK" />
  <img src="https://img.shields.io/badge/Sandbox-Seatbelt_%2B_Micro--VM-D97706?style=flat-square" alt="Zero-Trust Sandbox" />
  <img src="https://img.shields.io/badge/Architecture-Clean_%2B_Zero--Magic-6366F1?style=flat-square" alt="Clean Architecture" />
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/License-Source--Available_(Free_Use)-8B5CF6?style=flat-square" alt="Source-Available License" /></a>
</p>

> **Presentation Deck:** **Overview** · [1. Workspace & UI](docs/en/01-workspace-and-ui.md) · [2. AI Workflows & Squad](docs/en/02-ai-workflows-and-squad.md) · [3. Harness & MCP](docs/en/03-harness-and-mcp.md) · [4. Context & Caching](docs/en/04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](docs/en/05-security-and-sandboxes.md) · [6. Architecture & Tests](docs/en/06-architecture-and-testing.md)

---

**MCP Coop: Agentic Factory - AI Workflows & Harness Wizard** is a native macOS agentic development environment and declarative harness orchestrator engineered in Swift 6.

> [!IMPORTANT]
> **Why Agentic Factory?** Traditional AI coding wrappers force every task through one monolithic chat loop, scattering rules across hidden files, burning tokens on repeated searches, and running shell commands with full host privileges. **Agentic Factory** turns AI engineering into an observable, secure, and cache-optimal system — uniting a **3-column native IDE**, **stateful cognitive workflows (`[THK] ⇄ [DEC] → [EXC]`)**, **live Harness & MCP orchestration**, a **self-validating `.context/` Graph-of-Thought**, and **two-tier Zero-Trust sandboxing**.

---

## 🧭 System Overview

```mermaid
flowchart TB
    subgraph UI["3-Column Native macOS Environment"]
        SB["Sidebar — Projects, Scratch & 52pt Mini-Rail"]
        WS["Workspace — Agents, Pipeline, Harness, Context, Telemetry, Timeline & PTY"]
        IN["Inspector — Live Logs, STTextView Diff Viewer & Quarantined Artifacts"]
    end

    subgraph Runtime["Actor-Isolated Cognitive Runtime (AgentKernel)"]
        CG["Engineering Modes — Loop vs Graph [THK] ⇄ [DEC] → [EXC]"]
        DEC["System One Decisions API — 0 Output Tokens, Short-Circuit & Foreman"]
        SQ["Resident Squad — [MA] Orchestrator + Explorer, Implementer, Reviewer, Browser"]
        CH["5-Contour KV & SHA-256 Read Caching + OTel GenAI Telemetry"]
    end

    subgraph Ecosystem["Harness Wizard & Knowledge Graph"]
        HR["Global & Local Harness — Rules, AAIF Skills, Hooks & /learn"]
        MCP["Live MCP Connectors — Stdio Seatbelt, HTTP + OAuth 2.1, Progressive Disclosure"]
        CTX[".context/ Graph-of-Thought — Sub-15ms Swift AST, 4-Contour Validator & Obsidian"]
    end

    subgraph Security["Zero-Trust Execution Boundary"]
        SBX["Tier 1 Seatbelt SBPL + Tier 2 Virtualization.framework Linux Micro-VM"]
        SHD["APFS CoW Shadow Dry-Run + Git Worktree Isolation"]
        NET["Loopback Domain Proxy (Anti-SSRF) + Split-Horizon Ephemeral WKWebView"]
    end

    UI --> Runtime
    Runtime --> Ecosystem
    Runtime --> Security
```

---

## 🗂️ Interactive Presentation Deck

Click through the chapters below as an interactive walkthrough of the platform:

| # | Presentation Tab | Core Focus | Key Capabilities |
| :-: | :--- | :--- | :--- |
| **01** | **[Workspace & Native UI](docs/en/01-workspace-and-ui.md)** | 3-Column Agentic Desktop | Adaptive `52pt` Mini-Rail, `Scratch → Project` promotion, `AgentOutput` with atomic `Undo`, on-device Speech dictation, `SwiftTerm` PTY (`⌘J`), TextKit 2 `STTextView` Diff Viewer & IDE launch |
| **02** | **[AI Workflows & Squad](docs/en/02-ai-workflows-and-squad.md)** | Cognitive Orchestration | `Loop` vs `Graph` (`[THK] ⇄ [DEC] → [EXC]`), System One `Decisions API` (`0` out tokens), resident 4-subagent squad (`Explorer`, `Implementer`, `Reviewer`, `Browser`), `/` slash commands & 7-contour `@`-mentions |
| **03** | **[Harness Wizard & MCP](docs/en/03-harness-and-mcp.md)** | Declarative Agent Tooling | Live Global/Local discovery of `Rules`, AAIF `Skills`, `Hooks`, interactive `Harness → Pipeline` binding, bundled `SystemHarness`, Zero-Trust `/learn` & official `mcp-swift-sdk` (`OAuth 2.1 + PKCE`) |
| **04** | **[Context, Caching & Telemetry](docs/en/04-context-caching-and-telemetry.md)** | Knowledge & Token Economics | `.context/` GoT (`< 15 ms` Swift AST scanner, 4-contour validator, Obsidian sync), 5-contour caching (`5m` KV pinning + `<context_graph_delta>`), 3-level `Telemetry` UI, OTel `JSONL` ledger & `Rate-Limit Mode` |
| **05** | **[Zero-Trust Security & Sandboxes](docs/en/05-security-and-sandboxes.md)** | `OWASP Agentic Top 10` Defense | Workspace Trust Gate, `Seatbelt` + warm Apple Silicon `Linux Micro-VM` pool, 4-tier `Local Permissions` + AST/`[DEC]` safety gate, `APFS clonefile` Shadow Dry-Run, anti-SSRF proxy & `Split-Horizon` browser |
| **06** | **[Clean Architecture & Testing](docs/en/06-architecture-and-testing.md)** | Engineering Rigor & Storage | Pure `Foundation` `Domain`, Swift 6 strict concurrency, Zero-Magic token registries, crash-safe `JSONL` + `SHA-256` blob store under `~/.mcp-coop/`, and 95+ `Swift Testing` & `XCUITest` suites |

---

## 📂 Repository Topology

```text
├── .context/                   # Graph-of-Thought (GoT) knowledge graph (index.md, SCHEMA.md, modules, contracts, decisions)
├── .agents/                    # Workspace AAIF plugins, engineering rules, and skills
├── docs/                       # Bilingual presentation slides (docs/en/* & docs/ru/*)
├── agentic-factory/            # Main macOS 15+ application target
│   ├── Domain/                 # Pure Foundation entities, value objects, and cross-layer contracts
│   ├── SystemHarness/          # Bundled Markdown/JSON prompt dataset & declarative squad topology
│   ├── Core/                   # AgentKernel, Sandbox/Micro-VM, MCP, LLM wire codecs, Theme & L10n tokens
│   ├── Features/               # Isolated UI modules (Sidebar, Workspace, PromptComposer, Terminal, Inspector, Settings)
│   └── agentic_factoryApp.swift
├── agentic-factoryTests/       # Mirrored Swift Testing unit & Seatbelt/Worktree integration suites
├── agentic-factoryUITests/     # Deterministic XCUITest suites anchored on AppAccessibilityIDs
├── agentic-factory.xcodeproj   # Native Xcode 16+ project
└── LICENSE.md                  # Source-Available & Free Use License
```

---

## 🚀 Quick Start

1. **Prerequisites**: **macOS 15.0+**, **Xcode 16+**, and the **Swift 6.0** compiler *(Apple Silicon required for optional Tier-2 `Virtualization.framework` Linux Micro-VM execution)*.
2. **Open & Build**: Open `agentic-factory.xcodeproj` in Xcode, select the `agentic-factory` scheme, and run (`⌘R`).
3. **Connect Models & Connectors**:
   - Open `Settings → Models` to register providers (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`, or local endpoints) — API keys are stored exclusively in **macOS Keychain**.
   - Open `Settings → Connectors` to enable preset or custom `Stdio` / `Streamable HTTP` MCP servers.
4. **Context-Driven Development**: Explore `.context/index.md` (or the live `Workspace → Context` tab) — architectural modules, SDD contracts, and AST symbols are automatically validated across 4 integrity contours.

---

## 🤝 Community & Contributing

We warmly welcome engineers, AI researchers, and macOS enthusiasts who want to join the community and co-evolve **Agentic Factory** together! Whether you want to refine cognitive state-graph workflows, author new `Harness` skills and MCP integrations, harden sandbox boundaries, or improve native UI ergonomics — open an Issue, join architectural discussions, or submit a Pull Request to the official repository.

- **Key Developer:** **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

## 📄 License

**MCP Coop: Agentic Factory - AI Workflows & Harness Wizard** is distributed under the **[MCP Coop Source-Available & Free Use License](LICENSE.md)**:

- **Free to Use & 100% Open-Code:** Free to download, build locally, run, and audit every line of source code.
- **Upstream Contributions Welcome:** Forking is permitted strictly for submitting Pull Requests back to this official repository.
- **No Unauthorized Copying or Reuse:** Copying, modifying for external use, redistributing standalone forks, or reusing code/prompts in third-party projects is prohibited.

Copyright (c) 2026 **MCP Coop** · Key Developer: **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

<p align="right">
  <strong>Start Presentation →</strong> <a href="docs/en/01-workspace-and-ui.md">01. Workspace & Native UI →</a>
</p>

---
*Built with precision for the Agentic Era.*
