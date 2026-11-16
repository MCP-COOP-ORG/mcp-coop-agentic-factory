# 06 · Modular Swift 6.2 Architecture, Storage & Verification

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/06-architecture-and-testing.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · [5. Zero-Trust Security](05-security-and-sandboxes.md) · **6. Architecture & Tests**

---

> [!IMPORTANT]
> **Problem → Solution:** Monolithic Xcode targets suffer from `MainActor Creep`, slow `TEST_HOST` test cycles, and leaked UI/SDK imports. **MCP COOP** uses a **Thin `App/` + Single Multi-Target `AgenticFactoryKit` (`Package.swift`)** architecture: **`17` modules** with `package` visibility, a single `public` boundary in `AppComposition`, split actor isolation (`headlessSwiftSettings` `nonisolated` vs `uiSwiftSettings` `.defaultIsolation(MainActor.self)`), **`275` instant `Swift Testing` tests across `10` targets (no `TEST_HOST`)**, and an automated quality pipeline (`make prep`, `make audit`, `make verify`).

---

## 🏗️ `AgenticFactoryKit` DAG (`17` Modules + `App/`)

```mermaid
flowchart TD
    App["App/ (Thin macOS Entry: ~67 LOC)"] --> AC["AppComposition (Sole public Boundary, DI Graph, Live Ports & ModalHost)"]

    subgraph UI["uiSwiftSettings (.defaultIsolation(MainActor.self))"]
        F["7 Independent Feature* Widgets (Projects · Orchestration · Chat · Terminal · SourceControl · Diagnostics · Settings)"]
        DS["DesignSystem (23-Slot ThemePalette, AppSymbols, .plain Primitives, WorkbenchShell, L10n)"]
        PS["PresentationState (8 @Observable Stores + ModalRouter — depends ONLY on Domain)"]
    end

    subgraph Engine["headlessSwiftSettings (nonisolated, 0% SwiftUI)"]
        ER["EngineRuntime (internal import MCP)"]
        EC["EngineContext (AST & .context/ GoT)"]
        ES["EngineSandbox (Seatbelt, MicroVM, Browser, Network, Persistence)"]
        PL["PlatformServices (Keychain, Speech, IDE)"]
        SH["SystemHarness (Bundle.module Dataset)"]
    end

    subgraph Base["Pure Foundation (nonisolated)"]
        Dom["Domain (Entities, Value Objects, Typed Errors, *ActionPort Struct Witnesses)"]
        CF["CommonFoundation (Mutex, Crypto, Formatting)"]
    end

    AC --> F & DS & PS & ER & EC & ES & PL & SH
    F --> DS & PS
    DS --> Dom
    PS --> Dom
    ER --> EC & ES & SH & PL
    EC & ES & PL & SH --> Dom
    Dom --> CF
```

---

## 📐 Core Engineering Invariants

1. **Compiler-Enforced Layer & SDK Isolation (`package` Visibility)**:
   - All `17` modules share contracts internally via Swift `package` access; `0` `public`/`open` declarations exist outside `AppComposition`.
   - `App/Entry/AppRootView.swift` stays `<= 60` lines; `Feature*` modules never import one another or any `Engine*` target.
   - Heavy SDKs are strictly quarantined: `MCP` only in `EngineRuntime` (`internal import MCP`), `SwiftTerm` only in `FeatureTerminal`, and `STTextView` only in `FeatureSourceControl`.
2. **Split Actor Isolation & `Struct Witnesses` (`*ActionPort`)**:
   - `Package.swift` enforces `headlessSwiftSettings` (`nonisolated` default) on `CommonFoundation`, `Domain`, `SystemHarness`, `PlatformServices`, `EngineContext`, `EngineSandbox`, and `EngineRuntime`, while `uiSwiftSettings` applies `.defaultIsolation(MainActor.self)` to `PresentationState`, `DesignSystem`, `Feature*`, and `AppComposition`.
   - `PresentationState` communicates with `AppComposition` live services strictly through `Domain` `Sendable` `Struct Witnesses` (`*ActionPort`), allowing `#Preview` and `Feature*` compilation in parallel with `Engine*`.
3. **Zero-Hardcode (`ThemePalette` + `AppSymbols`)**:
   - Zero raw hex colors, `Color.black`/`Color.white`, `.bordered`/`.borderedProminent`, or inline SF Symbol literals in `Feature*` / `AppComposition`. `DesignSystemTests` validates every registered `AppSymbols` entry against `NSImage(systemSymbolName:)` and verifies `Localizable.xcstrings` (`650` keys, `100%` EN/RU parity).

---

## 💾 Local Zero-Trust Storage Layout (`~/.mcp-coop/`)

```text
~/.mcp-coop/
├── config/          # models.json, agents.json, mcp_config.json, projects/<ID>.json (secrets in Keychain)
├── sessions/<UUID>/ # manifest.json, events-<agent>.jsonl, blobs/<sha256>.blob, telemetry-*.jsonl, artifacts/ (0o700/0o600)
├── sandbox/         # scratch/<UUID>/ (0o700), worktrees/ (Git + APFS clonefile), vm/ (SHA-256 Linux Micro-VM)
└── telemetry/       # token-ledger.jsonl (Global cross-project OTel GenAI ledger)
```

---

## ✅ `275` Instant Tests (`10` Targets) & Automated Quality Pipeline

- **Zero-`TEST_HOST` Unit & Integration Suites (`swift test --package-path Packages/AgenticFactoryKit`)**:
  - **`10` mirrored test targets**: `CommonFoundationTests`, `DomainTests`, `PlatformServicesTests`, `EngineContextTests`, `EngineSandboxTests`, `EngineRuntimeTests`, `DesignSystemTests`, `PresentationStateTests`, `FeaturesTests`, and `AppCompositionTests` — running **275 `Swift Testing` tests** in seconds without booting `MCP COOP.app`.
- **Automated DevEx & CI Gates (`scripts/kit-dev-tools.py` + `Makefile`)**:
  - `make prep MODULE=<Target>` — generates `task_brief.md`, `slice_toc.md`, and `slice_api_header.md` with file line counts and `DesignSystem` token summary.
  - `make audit` — checks `< 500` line ceilings, 4-line `ABOUTME` headers, DAG imports, `public` boundaries, Zero-Hardcode rules, `Localizable.xcstrings` parity, protected paths, and **Homebrew `PMD CPD`** clone detection.
  - `make verify` — single final gate running `audit` + `swift test` + `xcodebuild` (`AgenticFactoryApp`) with a timed verification passport.

---

<p align="left">
  ← <a href="05-security-and-sandboxes.md">05. Zero-Trust Security & Sandboxes</a> &nbsp;|&nbsp; <strong>Back to Cover:</strong> <a href="../../README.md">Overview ↺</a>
</p>
