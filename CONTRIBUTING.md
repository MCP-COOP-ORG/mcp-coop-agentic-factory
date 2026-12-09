# Contributing to MCP COOP

Thank you for your interest in improving **MCP COOP**! We welcome bug reports, product ideas, documentation improvements, Harness skills/workflows, MCP presets, and Pull Requests.

Before contributing, please review our [Code of Conduct](CODE_OF_CONDUCT.md) and the licensing terms in [LICENSE.md](LICENSE.md).

---

## Licensing & Contribution Terms

**MCP COOP** is distributed under the **[MCP Coop Source-Available & Free Use License](LICENSE.md)** (not an OSI open-source license):

- **Forks for Upstream PRs Only:** Under Section 4.1 of [LICENSE.md](LICENSE.md), you may fork this repository and modify your fork strictly to develop, test, and submit Pull Requests back to this official repository.
- **Inbound Contribution Grant:** Under Section 4.2 of [LICENSE.md](LICENSE.md), submitting a Pull Request, patch, prompt, or documentation update grants **MCP Coop** a perpetual, worldwide, non-exclusive, irrevocable, royalty-free, transferable, and sublicensable license to incorporate, modify, relicense, and distribute your contribution as part of MCP COOP.

If you do not agree with these terms, please do not submit Pull Requests to this repository.

---

## Ways to Contribute

- **Report a Bug:** Open a [Bug Report](.github/ISSUE_TEMPLATE/bug_report.yml) with macOS version, reproduction steps, and relevant logs (never paste API keys or secrets).
- **Suggest a Feature or Improvement:** Open a [Feature Request](.github/ISSUE_TEMPLATE/feature_request.yml) or start a thread in GitHub Discussions.
- **Improve Documentation:** Fix typos, clarify user guides, or keep English (`docs/en/`) and Russian (`docs/ru/`) guides in sync.
- **Submit Code:** Fix bugs, harden sandbox policies, add tests, or implement approved features via Pull Request.

For large architectural changes, please open an Issue or Discussion first to align on the design before investing significant time.

---

## Development Setup

### Prerequisites
- **macOS 26.0+** (Apple Silicon recommended for optional Tier-2 Linux Micro-VM testing)
- **Xcode** with **Swift 6.4** toolchain
- Optional CLI tools required for the full verification gate: `SwiftFormat`, `SwiftLint`, `Periphery`, and Homebrew `PMD` (`CPD`)

### Building & Running Locally
1. Open `agentic-factory.xcodeproj` in Xcode, select the **`AgenticFactoryApp`** scheme, and press `⌘R`.
   - The `Debug` scheme runs with `MCP_COOP_DISABLE_KEYCHAIN=1` (in-memory Keychain) so macOS does not prompt for passwords during development.
   - To run with your own Apple Developer Team in Xcode, select your personal Team under **Signing & Capabilities** locally (do not commit personal `DEVELOPMENT_TEAM` or `xcuserdata` changes).
2. Run hostless unit tests directly via SwiftPM:
   ```bash
   swift test --package-path Packages/AgenticFactoryKit
   ```

---

## Engineering Standards & Verification Gate

All code changes must respect the architectural guardrails documented in [spec/ARCHITECTURE.md](spec/ARCHITECTURE.md) and [AGENTS.md](AGENTS.md):

- **5-Layer DAG:** UI/State targets (`Feature*`, `DesignSystem`, `PresentationState`) never import `Engine*` or `PlatformServices`; feature targets never import each other.
- **Swift 6.4 & Strict Memory Safety:** Zero warnings, zero force-unwraps, zero `// periphery:ignore` or quality-rule `// swiftlint:disable` bypasses.
- **Bilingual UI & Docs:** User-facing strings must be added to both English and Russian in `Localizable.xcstrings`; user-facing feature changes should update both `docs/en/` and `docs/ru/`.
- **Context Graph Sync:** If you add, move, rename, or remove source files, contracts, or modules, synchronize `.context/`:
  ```bash
  python3 scripts/01-context-scan.py
  python3 scripts/02-context-sync.py
  python3 scripts/03-context-check.py --strict
  ```

### Mandatory Pre-PR Check
Before opening a Pull Request, run the full 6-contour verification gate:

```bash
make format
make verify
```

> **Note:** `make eval` (live LLM evaluation via `EvalCLI`) is intentionally excluded from `make verify` so CI and contributor checks remain 100% offline and deterministic.

---

## Pull Request Process

1. Create a focused branch from `main` (e.g., `fix/terminal-resize` or `docs/clarify-eval-cases`).
2. Keep PRs scoped to a single cohesive change and add `Swift Testing` tests for new behavior or bug fixes.
3. Run `make verify` and ensure all checks pass with zero warnings.
4. Fill out the Pull Request template completely, including the license contribution acknowledgement.
