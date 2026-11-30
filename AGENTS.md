# AGENTS.md — Repository Engineering & Context Graph Playbook

Authoritative operational instructions for AI coding agents working in `MCP COOP` (`AgenticFactoryKit`, macOS 26.0+, Swift 6.4, `.strictMemorySafety()` `SE-0458`). Keep this playbook in sync with [ARCHITECTURE.md](spec/ARCHITECTURE.md), [index.md](.context/index.md), and [SCHEMA.md](.context/SCHEMA.md).

---

## 1. Workspace Topology & Frozen Boundaries

- **Active Roots:** `App/` (thin `@main` shell, `AppRootView <= 60` lines), `Packages/AgenticFactoryKit/Sources/` (`17` Swift 6.4 targets), `Packages/AgenticFactoryKit/Tests/` (`10` `Swift Testing` targets), `UITests/`, and `.context/` (`SCHEMA.md v3.0` living knowledge graph).
- **Strictly Read-Only Legacy Archives (Out of Repo):** `../agentic-factory-archive/` (`agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/`, `con-old/`) — never modify or import.

---

## 2. Context-First Navigation & Token Hygiene

1. **Read the Architecture Handbook First:** Before designing features, cross-module flows, UI primitives, or persistence changes, read [ARCHITECTURE.md](spec/ARCHITECTURE.md) for the 5-layer DAG, UDF/SSOT rules, Zero-Trust boundaries, and Swift 6.4 standards.
2. **Start at the Graph Root:** Read `.context/index.md` (or use `query_context`) to orient across `sys-foundation`, `sys-engine`, `sys-presentation`, `sys-features`, and `sys-app` before broad searches.
3. **Generate Compact API Headers Before Coding (`make prep`):**
   ```bash
   make prep MODULE=EngineContext
   python3 scripts/kit-dev-tools.py prepare --module Domain --module EngineRuntime
   ```
4. **Never Guess APIs or Line Numbers:** Inspect the owning `mod-*.md`, `con-*.md`, or `flow-*.md` node and verify unfamiliar signatures via `make prep` or targeted `read_file` slices.
5. **Stop-on-Sufficiency & Minimum Scope:** Stop reading once sufficient facts are found; execute strictly the minimum requested — zero unrequested audits, refactoring, or extra suggestions.

---

## 3. Mandatory Post-Task `.context/` Synchronization (`01 -> 02 -> 03`)

**Every task that adds, moves, renames, deletes, or restructures files, ports, workflows, or architectural rules MUST update `.context/` before finishing.**

### Step A — Deterministic Sync Pipeline
```bash
python3 scripts/01-context-scan.py
python3 scripts/02-context-sync.py            # add --prune when removing an obsolete module
python3 scripts/03-context-check.py --strict
```
- `01-context-scan.py` indexes workspace files, `Package.swift` targets, and declared symbols into `.context/.obsidian/scan-snapshot.json`.
- `02-context-sync.py` idempotently updates YAML headers, file lists, `"[[stem]]"` edges, and `.obsidian/graph.json` without overwriting human Markdown.
- `03-context-check.py --strict` enforces all **12 integrity contours** of `.context/SCHEMA.md` (structure, ownership, ghost symbols, canonical sections, cross-doc links, contract coverage) and MUST exit with **`errors=0 | warnings=0`**.

### Step B — Curate Semantic Architecture Knowledge (`SCHEMA.md v3.0`)
Whenever behavior or boundaries change, update the affected English Markdown nodes (`<= 50` non-empty lines, `0` prose `[[wikilinks]]`, `0` AST signature dumps, real code symbols only in backticks):
- **`Module` (`entities/modules/mod-*.md`):** `summary`, `tags` (`1–4` domain tags, never `workspace.forbidden_tags`), and canonical sections (`Architectural Role`, `Hard Invariants & Boundaries`, `State & Data Rules`; leaf ceiling `<= 64` `source_files`).
- **`Contract` (`entities/contracts/con-*.md`):** Single owning `Module`/`System` via `CONTAINS`, wired via `IMPLEMENTS`/`USES`, with `Scope & Boundary` + numbered `Contract Guarantees` (`C1..Cn`).
- **`Workflow` (`entities/workflows/flow-*.md`):** Attached to Lowest Common Ancestor via `CONTAINS`, ordered `ROUTES_TO` hops, `Execution Pipeline` (`Step 1..N`) + `Behavioral & Failure Guarantees` (`G1..Gn`).
- **`DecisionLog` (`entities/decisions/dec-*.md`):** 100% parity between YAML `decisions[].id` and `## DEC-YYYY-MM-DD-NN` headings with `- **Why:**` + `- **Decision:**`; mark superseded entries `status: "superseded"`, never delete.
- Re-run `python3 scripts/03-context-check.py --strict` after any manual `.context/` edit.

---

## 4. Development & Verification Gates (`Makefile`)

| Command | Script Equivalent | Purpose & When to Run |
| :--- | :--- | :--- |
| `make prep MODULE=<Target>` | `python3 scripts/kit-dev-tools.py prepare --module <Target>` | Before coding: compact API stubs, TOC, and `DesignSystem` token card. |
| `make format` | `python3 scripts/kit-dev-tools.py format` | Auto-format `App` + `Sources` + `Tests` to Swift 6.4 (`SwiftFormat`). |
| `make audit` | `python3 scripts/kit-dev-tools.py audit [Target...]` | Fast static check (~2s): `<= 500L`, `ABOUTME`, DAG, Zero-Bypass, EN/RU `xcstrings`, `PMD CPD`. |
| `make deadcode` | `python3 scripts/kit-dev-tools.py deadcode` | Graph-based unused code & import check (`Periphery --strict` + `SwiftLint` Analyze). |
| `make verify` | `python3 scripts/kit-dev-tools.py verify` | **Mandatory 6-contour final gate:** `audit` + 12-contour `.context/` + `SwiftFormat --lint` + `SwiftLint --strict` + `swift test` (`10` targets) + `xcodebuild` (`0` warnings) + `Periphery --strict`. |
| `make ship` / `make ship-open` | `make verify && ./scripts/install-release.sh [--open]` | Release delivery to `/Applications/MCP COOP.app`. |

> **Fast Inner Loop (2–6s):** Iterate with `swift build --package-path Packages/AgenticFactoryKit --build-tests -Xswiftc -continue-building-after-errors`, `swift test --package-path Packages/AgenticFactoryKit --filter <Suite>`, and `make format && make audit && swiftlint --strict --quiet`; run full `make verify` once before finishing.

---

## 5. Non-Negotiable Coding & Operational Rules

- **Header & Ceilings:** Every `.swift` file stays `<= 500` lines (`function_body_length <= 55`, `closure_body_length <= 45`, `cyclomatic_complexity <= 10`, `function_parameter_count <= 5`, `0` force-unwraps/magic numbers) and starts with the 4-line timeless header in the user's language (no raw `.context/` paths or temporal labels like `Phase`/`Slice`):
  ```swift
  // ABOUTME: <Target>/<Subfolder>/<File>.swift
  // ROLE: <Concise single-line responsibility>
  // BOUNDARIES: <Explicit forbidden dependencies or side effects>
  // CONTEXT: <Meaningful architectural role within the module/system>
  ```
- **Zero-Bypass Anti-Cheat Policy:** `scripts/kit_audit_engine.py` hard-blocks `// periphery:ignore` and quality-rule `// swiftlint:disable` across `App/` and `Sources/`. Delete dead code instead of suppressing tools.
- **Architectural Guardrails:** Follow [ARCHITECTURE.md](spec/ARCHITECTURE.md) strictly — zero `Engine*`/`PlatformServices` imports in UI/State, zero horizontal `Feature*` imports, `0` `public` outside `AppComposition`, `internal import` for third-party SDKs, `@concurrent` off-`@MainActor` I/O in `AppComposition` (`0` sync Keychain/disk on `Frame 0`), `.strictMemorySafety()` localized `unsafe`, `DesignSystem` Zero-Hardcode (`.buttonStyle(.ds(...))`, `ThemePalette`, `AppSymbols`, `AppStrings`, `Bundle.module`), zero `print`/`NSLog`/`fatalError`/`TODO`/`FIXME`.
- **Language, Brevity & Safety:** Write code, identifiers, and `.context/` nodes in **English**; write Swift headers, `MARK:` sections, docstrings, comments, and chat replies in the **user's language** (never overwrite existing comments into English). Keep responses ultra-concise (1–5 lines) unless asked to expand. Never run destructive shell/Git commands (`rm -rf`, `git reset --hard`, force-push) without explicit user approval. In multi-agent workflows, subagents edit files only — **only the Coordinator** runs project builds and test suites.
