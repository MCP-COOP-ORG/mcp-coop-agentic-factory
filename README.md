# MCP COOP — Native macOS Agentic Development Environment & Harness Orchestrator

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="README.ru.md">🇷🇺 Русский</a>
</p>

<p align="left">
  <img src="https://img.shields.io/badge/Platform-macOS_26.0%2B-111111?style=flat-square&logo=apple" alt="macOS 26.0+" />
  <img src="https://img.shields.io/badge/Xcode-27%2B-147EFB?style=flat-square&logo=xcode&logoColor=white" alt="Xcode 27+" />
  <img src="https://img.shields.io/badge/Swift-6.2_Strict_Concurrency-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.2 Strict Concurrency" />
  <img src="https://img.shields.io/badge/SPM-17_Modules_%2B_275_Tests-0A84FF?style=flat-square" alt="SPM Multi-Target (17 Modules, 275 Instant Unit Tests)" />
  <img src="https://img.shields.io/badge/MCP-swift--sdk_0.12.1-00A67E?style=flat-square" alt="MCP Swift SDK" />
  <img src="https://img.shields.io/badge/Sandbox-Seatbelt_%2B_Micro--VM-D97706?style=flat-square" alt="Zero-Trust Sandbox" />
  <a href="LICENSE.md"><img src="https://img.shields.io/badge/License-Source--Available_(Free_Use)-8B5CF6?style=flat-square" alt="Source-Available License" /></a>
</p>

> **Presentation Deck:** **Overview** · [1. Workspace & UI](docs/en/01-workspace-and-ui.md) · [2. AI Workflows & Squad](docs/en/02-ai-workflows-and-squad.md) · [3. Harness & MCP](docs/en/03-harness-and-mcp.md) · [4. Context & Caching](docs/en/04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](docs/en/05-security-and-sandboxes.md) · [6. Architecture & Tests](docs/en/06-architecture-and-testing.md)

---

**MCP COOP** (`MCP COOP.app`, built from `AgenticFactoryApp` + `AgenticFactoryKit`) is a native macOS 26+ agentic development environment and declarative harness orchestrator engineered as a **17-module Swift 6.2** architecture with strict actor isolation.

> [!IMPORTANT]
> **Why MCP COOP?** Traditional AI coding wrappers force every task through one monolithic chat loop, scatter rules across hidden files, burn tokens on repeated searches, and run shell commands with full host privileges. **MCP COOP** turns AI engineering into an observable, secure, and cache-optimal system — uniting a **4-slot modular `WorkbenchShell`**, **stateful cognitive workflows (`[THK] ⇄ [DEC] → [EXC]`)**, **live Harness & MCP orchestration**, a **self-validating `.context/` Graph-of-Thought**, and **two-tier Zero-Trust sandboxing**.

---

## 🧭 System Overview

```mermaid
flowchart TB
    subgraph UI["Modular 4-Slot WorkbenchShell + 7 Feature Widgets (@MainActor)"]
        WS["WorkbenchShell — leadingSidebar · centerMain · centerBottom · trailingSidebar"]
        FT["FeatureProjects · FeatureOrchestration · FeatureChat · FeatureTerminal · FeatureSourceControl · FeatureDiagnostics · FeatureSettings"]
        DS["DesignSystem (23-Slot ThemePalette, AppSymbols, .plain Primitives) + PresentationState (8 @Observable Stores)"]
    end

    subgraph Runtime["Headless Engine (nonisolated, 0% SwiftUI)"]
        ER["EngineRuntime — AgentKernel, Loop vs Graph [THK] ⇄ [DEC] → [EXC], Decisions API, 5-Contour Cache & MCP SDK"]
        EC["EngineContext — Sub-15ms Swift AST, 4-Contour .context/ Validator & Obsidian Bridge"]
        SH["SystemHarness — Bundled Markdown/JSON Prompts & Resident Squad (Bundle.module)"]
    end

    subgraph Security["Zero-Trust Execution & OS Boundary"]
        SBX["EngineSandbox — Tier 1 Seatbelt SBPL, Tier 2 Linux Micro-VM, APFS clonefile, Anti-SSRF Proxy, Split-Horizon Browser & JSONL"]
        PLT["PlatformServices — macOS Keychain, On-Device SpeechAnalyzer & IDE/Finder Bridges"]
    end

    UI --> Runtime
    Runtime --> Security
```

---

## 🗂️ Interactive Presentation Deck

Click through the chapters below as an interactive walkthrough of the platform:

| # | Presentation Tab | Core Focus | Key Capabilities |
| :-: | :--- | :--- | :--- |
| **01** | **[Workspace & Native UI](docs/en/01-workspace-and-ui.md)** | 4-Slot `WorkbenchShell` & `DesignSystem` | `TabbedCardContainer` slots, 23-slot `ThemePalette` (`Light` & `WarmGraphite`), `7` isolated `Feature*` widgets, `PromptComposerStore` isolation, `SwiftTerm` PTY (`⌘J`), TextKit 2 `STTextView` Diff Viewer & `ModalRouter` |
| **02** | **[AI Workflows & Squad](docs/en/02-ai-workflows-and-squad.md)** | Cognitive Orchestration | `Loop` vs `Graph` (`[THK] ⇄ [DEC] → [EXC]`) in `EngineRuntime`, System One `Decisions API` (`0` out tokens), `SystemHarness` 4-subagent squad, `/` workflows & 7-contour `@`-mentions bridged via `PresentationState` |
| **03** | **[Harness Wizard & MCP](docs/en/03-harness-and-mcp.md)** | Declarative Agent Tooling | Live Global/Local discovery of `Rules`, AAIF `Skills`, `Hooks`, `SystemHarness` (`Bundle.module`), Zero-Trust `/learn`, `PlatformServices` Keychain & encapsulated `internal import MCP` (`OAuth 2.1 + PKCE`) |
| **04** | **[Context, Caching & Telemetry](docs/en/04-context-caching-and-telemetry.md)** | Knowledge & Token Economics | Autonomous `EngineContext` (`< 15 ms` Swift AST, 4-contour `.context/` validator, Obsidian sync), `EngineRuntime/Caching` (5 contours), `EngineSandbox/Persistence` OTel `JSONL` ledger & `FeatureOrchestration` tabs |
| **05** | **[Zero-Trust Security & Sandboxes](docs/en/05-security-and-sandboxes.md)** | `OWASP Agentic Top 10` Defense | `EngineSandbox` (`Boundary`, `Seatbelt`, `MicroVM`, `BrowserSandbox`, `NetworkGuard`, `ShellInspection`, `Persistence` `0o600`), `APFS clonefile` Shadow Dry-Run & FIFO escalation queue in `ModalRouter` |
| **06** | **[Modular Architecture & Testing](docs/en/06-architecture-and-testing.md)** | Swift 6.2 `AgenticFactoryKit` | Thin `App/` + 17-module `Package.swift` (`package` visibility, `AppComposition` `public` boundary), `nonisolated` vs `@MainActor` split, `Struct Witnesses` (`*ActionPort`), **275 instant `Swift Testing` tests** & `make verify` |

---

## 📂 Repository Topology

```text
├── App/                                 # Thin macOS entry target (AgenticFactoryApp -> MCP COOP.app, ~67 LOC)
│   ├── Entry/                           # AgenticFactoryApp.swift, AppRootView.swift (<= 60 LOC)
│   ├── Composition/                     # AppBootstrapper.swift
│   └── Resources/                       # Assets.xcassets, Info.plist, agentic-factory.entitlements
├── Packages/AgenticFactoryKit/          # Single multi-target Swift 6.2 SPM package (17 modules + 10 test targets)
│   ├── Package.swift
│   ├── Sources/
│   │   ├── CommonFoundation/            # [1. Base] Mutex, SHA-256, formatters (nonisolated, pure Foundation)
│   │   ├── Domain/                      # [1. Base] Entities, value objects, typed errors, *ActionPort contracts
│   │   ├── SystemHarness/               # [2. Engine] Bundled Markdown/JSON prompt & squad dataset (Bundle.module)
│   │   ├── PlatformServices/            # [2. Engine] macOS Keychain, SpeechAnalyzer, Finder/IDE bridges
│   │   ├── EngineSandbox/               # [2. Engine] Boundary, Seatbelt, MicroVM, BrowserSandbox, NetworkGuard, ShellInspection, Persistence
│   │   ├── EngineContext/               # [2. Engine] GraphScanner, SwiftAST, TechStack (Bundle.module), ObsidianBridge
│   │   ├── EngineRuntime/               # [2. Engine] AgentKernel, Execution, LLM, Caching, MCP (internal import MCP), Harness
│   │   ├── PresentationState/           # [3. State] 8 @Observable stores + ModalRouter + WorkbenchStateContainer
│   │   ├── DesignSystem/                # [3. UI] 23-slot ThemePalette, AppSymbols, .plain Primitives, WorkbenchShell, L10n
│   │   ├── FeatureProjects/             # [4. Feature] Projects tree, Scratch promotion & search
│   │   ├── FeatureOrchestration/        # [4. Feature] Agents, Pipeline, Harness, Context & Telemetry deck
│   │   ├── FeatureChat/                 # [4. Feature] Timeline, Undo checkpoints & isolated PromptComposerWidget
│   │   ├── FeatureTerminal/             # [4. Feature] Pooled PTY terminal (SwiftTerm)
│   │   ├── FeatureSourceControl/        # [4. Feature] Git changes, worktrees & STTextView Diff Viewer
│   │   ├── FeatureDiagnostics/          # [4. Feature] Logs stream, quarantined artifacts & browser viewer
│   │   ├── FeatureSettings/             # [4. Feature] Profile, model catalog & MCP connectors
│   │   └── AppComposition/              # [5. Composition] DI graph, live ports, WorkbenchRootView & public boundary
│   └── Tests/                           # 10 mirrored Swift Testing targets (275 instant tests, no TEST_HOST)
├── scripts/                             # kit-dev-tools.py (prepare/audit/verify/gauge) & kit_audit_engine.py
├── Makefile                             # install, run, install-new, run-new, prep, audit, verify
├── docs/                                # Bilingual presentation slides (docs/en/* & docs/ru/*)
├── .context/                            # Graph-of-Thought (GoT) knowledge graph
├── .agents/                             # Workspace AAIF plugins, engineering rules, and skills
└── agentic-factory.xcodeproj            # Xcode 27+ project (Buildable Folders)
```

---

## 🚀 Quick Start

1. **Prerequisites**: **macOS 26.0+**, **Xcode 27+**, and **Swift 6.2** *(Apple Silicon required for optional Tier-2 `Virtualization.framework` Linux Micro-VM execution)*.
2. **Build & Run (`MCP COOP.app`)**:
   - Open `agentic-factory.xcodeproj` in Xcode, select the **`AgenticFactoryApp`** scheme, and run (`⌘R`).
   - Or build and launch the Release app from CLI: `make run-new` (installs to `/Applications/MCP COOP.app`).
3. **Developer & CI Quality Gates**:
   - `make prep MODULE=FeatureChat` — generate a compact task brief, TOC, and `package`/`public` API header.
   - `make audit` — run static hygiene, `ABOUTME`, DAG boundary, `Localizable.xcstrings`, and `PMD CPD` checks across `App/` + 17 modules + 10 test targets.
   - `swift test --package-path Packages/AgenticFactoryKit` — run all **275 instant `Swift Testing` unit tests** without launching a host `.app`.
   - `make verify` — single final gate running `audit` + `swift test` + `xcodebuild` (`AgenticFactoryApp`).
4. **Connect Models & Connectors**:
   - Open `Settings → Models` to register providers (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`, or local endpoints) — API keys are stored exclusively in **macOS Keychain**.
   - Open `Settings → Connectors` to enable preset or custom `Stdio` / `Streamable HTTP` MCP servers.

---

## 🤝 Community & Contributing

We warmly welcome engineers, AI researchers, and macOS enthusiasts who want to join the community and co-evolve **MCP COOP** together! Whether you want to refine cognitive state-graph workflows, author new `Harness` skills and MCP integrations, harden sandbox boundaries, or improve native UI ergonomics — open an Issue, join architectural discussions, or submit a Pull Request to the official repository.

- **Key Developer:** **[Vitali Shpakowski](https://shpakowski.github.io/)**

---

## 📄 License

**MCP COOP** is distributed under the **[MCP Coop Source-Available & Free Use License](LICENSE.md)**:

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
