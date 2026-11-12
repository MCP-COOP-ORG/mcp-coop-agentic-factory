# 06 · Clean Architecture, Storage & Verification

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/06-architecture-and-testing.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · **6. Architecture & Tests**

---

> [!IMPORTANT]
> **Problem → Solution:** Fast-moving AI codebases quickly degrade into tightly coupled God-files, scattered magic constants, and flaky UI states. **Agentic Factory** enforces **Clean Architecture inward dependencies**, **Swift 6 strict actor concurrency**, **100% Zero-Magic token registries**, **crash-safe `JSONL` event sourcing**, and **95+ automated `Swift Testing` and `XCUITest` suites**.

---

## 🏗️ Layer Dependency Graph

```mermaid
flowchart BT
    Domain["Domain Layer — Pure Foundation Sendable Entities, Value Objects & Contracts"]
    SH["SystemHarness — Bundled Markdown/JSON Dataset & Declarative Squad Graphs"]
    Core["Core Layer — AgentKernel Actor, Sandbox/Micro-VM, MCP, LLM Codecs, Theme & L10n"]
    Features["Features Layer — Decoupled @MainActor @Observable UI Modules (MVVM-C)"]
    AppShell["AppShell — Window Lifecycle, Root Split Composition & Menu Command Bridge"]
    Tests["Verification — 85+ Swift Testing Unit/Integration Suites + 11 XCUITest Suites"]

    SH --> Domain
    Core --> Domain
    Core --> SH
    Features --> Domain
    Features --> Core
    AppShell --> Features
    AppShell --> Core
    Tests -.->|"Verifies"| Core & SH & Features
```

---

## 📐 Core Engineering Invariants

1. **Strict Layer Isolation (`Domain` Purity)**:
   - `Domain/` imports **only `Foundation`** — zero `SwiftUI`, `AppKit`, `WebKit`, or persistence coupling.
   - Sibling `Features/` modules never import one another; cross-column coordination happens exclusively through `Domain` protocols, `Core` primitives, and `WorkspaceRuntimeCoordinator` (`+Feature` extensions preserving `SRP` with zero God-files).
2. **100% Zero-Magic Policy**:
   - Zero raw hex colors, layout numbers, inline SF Symbol strings, or hardcoded UI text in views. Every token lives in typed `Core` registries: `ThemePalette`, `ThemeDimensions`, `ThemeTypography`, `AppSymbols`, `AppAnimations`, `AppShortcuts`, `AppStrings` (`Localizable.xcstrings`), and `AppAccessibilityIDs`.
3. **Swift 6 Concurrency & Actor Safety**:
   - Background execution runs inside the reentrancy-safe `AgentKernel` actor and `Synchronization.Mutex`-backed `AgentEventBus`, bridged deterministically to `@MainActor @Observable` view models.

---

## 💾 Local Zero-Trust Storage Layout (`~/.mcp-coop/`)

All runtime state is self-contained, inspectable, and crash-safe on disk while keeping credentials strictly inside **macOS Keychain**:

```text
~/.mcp-coop/
├── config/
│   ├── models.json                  # LLM model catalog & module chains (API keys live in macOS Keychain)
│   ├── agents.json                  # AAIF agent manifests & bound harness IDs
│   ├── mcp_config.json              # Global MCP server transport metadata (secrets live in Keychain)
│   └── projects/<ProjectID>.json    # Canonical paths, Workspace Trust consent & allowed domains
├── sessions/<SessionUUID>/
│   ├── manifest.json                # Workspace/Inspector UI snapshot, sticky mode & model overrides
│   ├── events-<agentCode>.jsonl     # Append-only per-agent event log ([MA], [SA-1..4])
│   ├── blobs/<sha256>.blob          # Content-addressed offload for tool payloads > 64 KB
│   ├── telemetry-<agentCode>.jsonl  # Per-session OTel GenAI step & cache analytics
│   └── artifacts/                   # 0o700 dir / 0o600 non-executable quarantined files (<= 10 MB)
├── sandbox/
│   ├── scratch/<SessionUUID>/       # Isolated 0o700 standalone session workspaces
│   ├── worktrees/                   # Detached Git worktrees & APFS clonefile snapshots
│   └── vm/                          # On-demand SHA-256-verified Linux Micro-VM kernel & rootfs
└── telemetry/
    └── token-ledger.jsonl           # Global cross-project OTel GenAI analytical ledger
```

---

## ✅ Mirrored Verification Suite (`Swift Testing` + `XCUITest`)

| Suite Tier | Scope & Methodology |
| :--- | :--- |
| **Sandbox, Git & Micro-VM Integration (`Core/Sandbox`)** | Real temporary filesystem boundaries, symlink escape blocking, `sandbox-exec` Seatbelt Mach/credential denials, `git worktree` & `Darwin.clonefile` shadow dry-runs, shell AST risk analysis, loopback anti-SSRF proxy, and warm Micro-VM pool lifecycle. |
| **Runtime, Graph, Caching & MCP (`Core/Runtime`)** | `AgentKernel` boot/restore, `Loop` & `[THK] ⇄ [DEC] → [EXC]` state machines, dual-dialect `Decisions API` (`Short-Circuit` & `Foreman`), parallel subagent fan-out, 5-contour KV/SHA-256 caching, `.context/` AST & 4-contour validation, `/` & `@` resolvers, and `MCPSessionPool`. |
| **Feature ViewModels & End-to-End UI (`Features` & `UITests`)** | Deterministic `@MainActor` state tests across all ViewModels plus **11 `XCUITest` suites** querying elements strictly through `UITestTokens` mirrored from `AppAccessibilityIDs` — locale-independent on any developer or CI machine. |

---

<p align="left">
  ← <a href="05-security-and-sandboxes.md">05. Zero-Trust Security & Sandboxes</a> &nbsp;|&nbsp; <strong>Back to Cover:</strong> <a href="../../README.md">Overview ↺</a>
</p>
