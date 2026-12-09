# Architecture, Building & Contributor Verification

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · **07. Developers**

---

## Architectural Philosophy

**MCP COOP** is built as a native **macOS 26.0+** desktop application in **Swift 6.4** with **`.strictMemorySafety()` (`SE-0458`)**, **`NonisolatedNonsendingByDefault` (`SE-0461`)**, **`InternalImportsByDefault` (`SE-0409`)**, and **`ExistentialAny` (`SE-0335`)**.

Instead of a single monolithic app target where SwiftUI views, background I/O, and third-party SDKs tangle together, the codebase is split into a **thin macOS entry shell** plus a **modular Swift Package (`AgenticFactoryKit`: 17 library targets + headless `EvalCLI`)** organized as a strict **5-layer acyclic graph (DAG)**. That architecture gives contributors three guarantees enforced directly by the Swift compiler and automated CI gates:
1. **Zero main-thread I/O on Frame 0:** Startup never touches disk or Keychain synchronously; all persistence, Git, Keychain, and AST work runs off `@MainActor` inside explicit `@concurrent` helpers.
2. **Compiler-enforced boundaries & SDK quarantine:** Feature slices never import each other or any Engine module, and heavy third-party SDKs stay strictly behind `internal import`.
3. **Instant hostless testing:** **10 mirrored `Swift Testing` targets** run in seconds via `swift test` without launching `MCP COOP.app`.

---

## 5-Layer Modular DAG (17 Library Targets + `EvalCLI` + Thin App Shell)

```mermaid
flowchart TD
    L5["Layer 5 · Entry & Composition (@MainActor + @concurrent)\nThin App Shell → AppComposition (Sole public Facade & DI Graph)"]
    L4["Layer 4 · 7 Autonomous Feature Slices (@MainActor, 0 Horizontal Imports)\nProjects · Orchestration · Chat · Terminal · SourceControl · Diagnostics · Settings"]
    L3["Layer 3 · State & Design System (@MainActor, 0% Engine Imports)\nPresentationState (8 @Observable Stores + ModalRouter) · DesignSystem (24-Slot ThemePalette, Liquid Glass, WorkbenchShell)"]
    L2["Layer 2 · Headless Engine & Platform (nonisolated, 0% SwiftUI)\nEngineRuntime · EngineContext · EngineSandbox · PlatformServices · SystemHarness"]
    L1["Layer 1 · Pure Foundation & Domain (nonisolated, 0% UI/I/O)\nDomain (100% Sendable Entities, Typed Errors, 12 Contract Files) · CommonFoundation (MutexBox, CoalescingGate, SHA-256)"]

    L5 --> L4 --> L3 --> L1
    L5 --> L2 --> L1
```

### Layer & Target Responsibilities

| Layer | Targets | Actor Isolation | Key Responsibilities & Boundaries |
| :---: | :--- | :---: | :--- |
| **L5** | `App`, `AppComposition` | `@MainActor` + `@concurrent` | Thin `@main` window shell (`1200×760`), graceful `⌘Q` shutdown (4s timeout), sole `public` API boundary, live DI graph, and SSE delta batching (`RuntimeDeltaBatcher`). |
| **L4** | `FeatureProjects`, `FeatureOrchestration`, `FeatureChat`, `FeatureTerminal`, `FeatureSourceControl`, `FeatureDiagnostics`, `FeatureSettings` | `@MainActor` | 7 independent UI slices reading `@Observable` stores via `@Environment`. Zero cross-feature imports and zero `Engine*`/`PlatformServices` imports. |
| **L3** | `PresentationState`, `DesignSystem` | `@MainActor` | `PresentationState` (0% SwiftUI/Engine): SSOT workspace context, 8 `@Observable` stores, pure `Projections`, and `Sendable` action-port witnesses. `DesignSystem`: 24-slot `ThemePalette`, macOS 26 Tahoe Liquid Glass popovers, `.buttonStyle(.ds(...))`, `WorkbenchShell`, EN/RU `Bundle.module`. |
| **L2** | `EngineRuntime`, `EngineContext`, `EngineSandbox`, `PlatformServices`, `SystemHarness` | `nonisolated` | Headless cognitive engine (`Loop` & `Graph`, 5-contour KV cache, MCP pool), Context Graph & sub-15ms Swift AST, Zero-Trust sandbox (Seatbelt, Micro-VM, Anti-SSRF, Zero-Secret, Browser), Keychain & `SpeechAnalyzer`, and bundled `SystemHarness` blueprints. |
| **L1** | `Domain`, `CommonFoundation` | `nonisolated` | 100% `Sendable` domain models, typed `DomainErrorDescribable` errors, 12 YAGNI contract files, `MutexBox` (wrapping `Synchronization.Mutex`), `CoalescingGate` (Single-Flight), `SHA256Digest`, and pure formatters. |

### Third-Party SDK Quarantine (`internal import`)
Every external dependency is confined to a single owning target so its types never leak into package or public APIs:
- **`MCP` (`mcp-swift-sdk`)** → strictly inside `EngineRuntime`
- **`Containerization` / `Virtualization` / `WebKit`** → strictly inside `EngineSandbox`
- **`SwiftTerm`** → strictly inside `FeatureTerminal`
- **`STTextView`** → strictly inside `FeatureSourceControl`
- **`Charts`** → strictly inside `FeatureOrchestration` (Telemetry)

---

## Local Build & Xcode Schemes

### Prerequisites
- **macOS 26.0+** (Apple Silicon recommended for optional Tier-2 Linux Micro-VM testing)
- **Xcode** with **Swift 6.4** toolchain
- Optional CLI tools used by the full verification gate: `SwiftFormat`, `SwiftLint`, `Periphery`, and Homebrew `PMD` (`CPD`)

### Xcode Schemes & Environment Overrides
- **`AgenticFactoryApp` (`Debug`):** Fast `⌘R` launch (`0 ms` script phase, `MCP_COOP_DISABLE_KEYCHAIN=1` switches to an in-memory Keychain so macOS never prompts for passwords during dev runs). Press `⌘U` to run all **10 `Swift Testing` targets**. Set `MCP_COOP_PROFILE_ROOT=<dir>` to isolate a test profile directory.
- **`AgenticFactoryApp-Verify` (`Verify`):** Strict compiler gate inside Xcode (`SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`).
- **`AgenticFactoryApp-Release` (`Release`):** Optimized `-O` build with dead-code stripping and live macOS Keychain for `/Applications/MCP COOP.app`.

---

## Automated Quality Pipeline & 6-Contour Verification (`Makefile`)

Every Pull Request and release passes through a deterministic `Makefile` workflow:

| Command | When to Run | What It Checks |
| :--- | :--- | :--- |
| `make prep MODULE=<Target>` | Before editing a module | Prints compact `package`/`public` API headers, file TOC, and a Design System token card. |
| `make format` | While iterating | Auto-formats all Swift targets to Swift 6.4 rules (`SwiftFormat`). |
| `make audit` | Fast inner loop (~2s) | Checks file (`<= 500` lines) & function ceilings, canonical headers, 5-layer DAG imports, Zero-Bypass policy (blocks `periphery:ignore` and quality `swiftlint:disable`), EN/RU `Localizable.xcstrings` parity, and `PMD CPD` duplicate detection. |
| `make deadcode` | After refactors | Runs graph-based unused code & import analysis (`Periphery --strict` + `SwiftLint` Analyze). |
| `make verify` | **Mandatory before PR / merge** | Runs all **6 quality contours**: `audit` + **12-contour Context Graph validation** + `SwiftFormat --lint` + `SwiftLint --strict` + all **10 hostless `Swift Testing` targets** + `xcodebuild` (`0` warnings, `SE-0458`) + `Periphery --strict`. |
| `make eval` | Optional (offline/live benchmarks) | Runs the headless `EvalCLI` target against Golden Dataset / squad / safety suites (isolated from `make verify` so CI stays 100% offline). |
| `make ui-test` | UI regression verification | Runs the native macOS `XCUITest` suite (`UITests`). |
| `make ship` / `make ship-open` | Release delivery | Executes `make verify`, builds the `Release` app, and installs `/Applications/MCP COOP.app` (optionally launching it). |

> [!TIP]
> **Fast Inner Loop:** Iterate with targeted `swift test --filter <Suite>` and `make format && make audit`, then run the full `make verify` gate once before committing or opening a Pull Request.

---

<p align="left">
  ← <a href="../06-settings-and-reference/keyboard-shortcuts-and-faq.md">Keyboard Shortcuts & FAQ</a> &nbsp;|&nbsp; <strong>Back to Cover:</strong> <a href="../index.md">Docs Home ↺</a>
</p>
