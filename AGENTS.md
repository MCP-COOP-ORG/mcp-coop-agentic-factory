# AGENTS.md — Repository Engineering & Context Graph Playbook

Authoritative operational instructions for AI coding agents working in `MCP COOP` (`AgenticFactoryKit`, macOS 26.0+, Swift 6.4, `.strictMemorySafety()` `SE-0458`). Keep this playbook in sync with [index.md](.context/index.md), [SCHEMA.md](.context/SCHEMA.md), [mcp-coop-architecture-v2-master-sdd.md](spec/mcp-coop-architecture-v2-master-sdd.md), and [swift64-six-contour-quality-gate-sdd.md](spec/swift64-six-contour-quality-gate-sdd.md).

---

## 1. Workspace Topology & Frozen Boundaries

- **Active Production & Test Roots:**
  - `App/` — Thin `@main` Xcode entry shell (`MCP COOP.app`, schemes `AgenticFactoryApp` / `AgenticFactoryApp-Verify` / `AgenticFactoryApp-Release`, `AppRootView <= 60` lines).
  - `Packages/AgenticFactoryKit/Sources/` — `17` modular Swift 6.4 targets (`CommonFoundation`, `Domain`, `SystemHarness`, `PlatformServices`, `EngineContext`, `EngineSandbox`, `EngineRuntime`, `DesignSystem`, `PresentationState`, `7` `Feature*` slices, `AppComposition`).
  - `Packages/AgenticFactoryKit/Tests/` (`10` `Swift Testing` targets) & `UITests/`.
  - `.context/` — Living `SCHEMA.md v3.0` architectural knowledge graph.
- **Strictly Read-Only Legacy Archives (Moved Out of Repo):**
  - `../agentic-factory-archive/` (`agentic-factory/`, `agentic-factoryTests/`, `agentic-factoryUITests/`, `con-old/`).

---

## 2. Context-First Navigation & Token Hygiene

1. **Read the Master Architecture Spec First:** Before designing new features, cross-module state flows, UI primitives, or persistence changes, read [mcp-coop-architecture-v2-master-sdd.md](spec/mcp-coop-architecture-v2-master-sdd.md) to align with the 5-layer DAG, UDF/SSOT (`AppWorkspaceContext` / `WorkbenchEventDispatcher`), `DesignSystem` Zero-Hardcode rules, blob offloading, and cancellation invariants.
2. **Start at the Graph Root:** Read `.context/index.md` (or use `query_context`) to orient across the `5` `System` branches (`sys-foundation`, `sys-engine`, `sys-presentation`, `sys-features`, `sys-app`) before running broad searches.
3. **Generate Compact API Headers Before Coding (`make prep`):**
   Instead of reading entire untouched Swift modules into your context window, extract compact `package`/`public` signatures and a line-indexed TOC:
   ```bash
   make prep MODULE=EngineContext
   # Multiple targets:
   python3 scripts/kit-dev-tools.py prepare --module Domain --module EngineRuntime
   ```
4. **Never Guess APIs or Line Numbers:** Inspect the owning `mod-*.md`, `con-*.md`, or `flow-*.md` node and verify unfamiliar signatures via `make prep` or targeted `read_file` slices.
5. **Stop-on-Sufficiency & Minimum Scope:** Stop reading files and context nodes immediately once sufficient facts are found to answer or act; never scan neighboring modules "just in case". Execute strictly the minimum requested by the user — zero unrequested audits, refactoring, or extra suggestions unless explicitly asked.

---

## 3. Mandatory Post-Task `.context/` Synchronization (`01 -> 02 -> 03`)

**Every task that adds, moves, renames, deletes, or restructures files, ports, workflows, or architectural rules MUST update `.context/` before finishing.**

### Step A — Run the Deterministic Sync Pipeline (in order)
```bash
python3 scripts/01-context-scan.py
python3 scripts/02-context-sync.py            # add --prune when removing an obsolete module
python3 scripts/03-context-check.py --strict
```
- `01-context-scan.py` scans `index.md -> workspace`, `Package.swift`, `source_files`, `test_files`, and target imports into `.context/.obsidian/scan-snapshot.json`.
- `02-context-sync.py` idempotently updates YAML headers, file lists, `"[[stem]]"` edges, and optional `.obsidian/graph.json` **without** overwriting human Markdown, contracts, workflows, or decisions.
- `03-context-check.py --strict` enforces all `7` integrity contours of `.context/SCHEMA.md` and MUST exit with **`errors=0 | warnings=0`**.

### Step B — Curate Semantic Architecture Knowledge (`SCHEMA.md v3.0`)
Automated sync updates file lists and structural edges, **not** architectural meaning. Whenever behavior or boundaries change:
- **`Module` (`entities/modules/mod-*.md`):** Update `summary`, `tags` (`1–4` domain tags; never `workspace.forbidden_tags`), and concise English Markdown sections (`Architectural Role`, `Hard Invariants & Boundaries`, `State & Data Rules`; `<= 50` non-empty lines; `0` prose `[[wikilinks]]`; `0` AST/method signature lists; leaf ceiling `<= 64` `source_files`).
- **`Contract` (`entities/contracts/con-*.md`):** When introducing or changing a cross-module port, protocol, or wire schema, create/update `con-<name>.md` (`relations: []`), attach via `CONTAINS: "[[con-<name>]]"` to its single owning `Module`/`System` (`in-degree == 1`), wire `IMPLEMENTS` / `USES` (`"[[con-<name>]]"`), and write `Scope & Boundary` + numbered `Contract Guarantees` (`C1..Cn` with concrete wire rules, thresholds, and limits — never raw AST dumps).
- **`Workflow` (`entities/workflows/flow-*.md`):** When adding or changing a multi-module execution or event pipeline, attach `flow-<name>.md` via `CONTAINS` to its Lowest Common Ancestor (`mod-*`, `sys-*`, or `sys-app`), list ordered `ROUTES_TO: "[[mod-...]]"` hops, and write `Execution Pipeline` (`Step 1..N`) + `Behavioral & Failure Guarantees` (`G1..Gn`).
- **`DecisionLog` (`entities/decisions/dec-*.md`):** Record major architectural trade-offs using `- **Why:**` + `- **Decision:**` entries; never delete superseded ADRs — mark old entries `status: "superseded"` with `superseded_by: "DEC-..."`.
- Re-run `python3 scripts/03-context-check.py --strict` after any manual `.context/` edit.

---

## 4. Development & Verification Gates (`Makefile` / `scripts/`)

| Command | Script Equivalent | Purpose & When to Run |
| :--- | :--- | :--- |
| `make prep MODULE=<Target>` | `python3 scripts/kit-dev-tools.py prepare --module <Target>` | Before coding: generate compact API stubs, TOC, and DesignSystem token card. |
| `make format` | `python3 scripts/kit-dev-tools.py format` | Auto-format `App` + `Sources` + `Tests` to Swift 6.4 standard (`SwiftFormat`). |
| `make audit` | `python3 scripts/kit-dev-tools.py audit [Target...]` | Fast check (~2s): `<= 500` lines, `ABOUTME` headers, DAG imports, `xcstrings` EN/RU parity, PMD CPD clones. |
| `make deadcode` | `python3 scripts/kit-dev-tools.py deadcode` | Graph-based unused code & unused import check (`Periphery --strict` + `SwiftLint Analyze`). |
| `make verify` | `python3 scripts/kit-dev-tools.py verify` | **Mandatory 6-contour final gate (`10/10`):** `audit` + `.context/` + `SwiftFormat --lint` + `SwiftLint --strict` + `swift test` (`10` targets) + `xcodebuild` (`0` warnings, `SE-0458`) + `Periphery --strict`. |
| `make ship` / `make ship-open` | `make verify && ./scripts/install-release.sh [--open]` | Release delivery: passes `verify`, builds `Release` (`AgenticFactoryApp-Release`), and installs `/Applications/MCP COOP.app`. |

> **Fast Inner Loop (2–6s):** Do not loop on full `make verify` (~55s) while iterating. Use `swift build --package-path Packages/AgenticFactoryKit --build-tests -Xswiftc -continue-building-after-errors`, `swift test --package-path Packages/AgenticFactoryKit --filter <Suite>`, and `make format && make audit && swiftlint --strict --quiet`, then run `make verify` once before finishing.

---

## 5. Non-Negotiable Swift 6.4 & Architecture Standards

- **File Ceiling, Method Complexity & Header:** Every `.swift` file in `Sources/` and `Tests/` MUST stay **`<= 500` lines** (`function_body_length <= 55`, `closure_body_length <= 45`, `cyclomatic_complexity <= 10`, `function_parameter_count <= 5` — group >5 params into typed `*Request`/`*Input`/`*Context` structs, `nesting` type `<= 2` / func `<= 3`, `large_tuple <= 3`, `no_magic_numbers` outside `*Tokens`/`*Constants`/`Tests`, `0` force-unwraps; extend coordinators via `+Feature.swift` files inside target subfolders) and begin with the exact 4-line timeless semantic header written in the user's language (never put raw `.context/...` file paths or boilerplate stubs in `CONTEXT:`):
  ```swift
  // ABOUTME: <Target>/<Subfolder>/<File>.swift
  // ROLE: <Concise single-line responsibility of this file>
  // BOUNDARIES: <Explicit forbidden dependencies or side effects>
  // CONTEXT: <Meaningful architectural role and interaction context within the module/system>
  ```
  *(Never write temporal migration labels such as `Phase`, `Slice`, or `spec/phase-*` in code comments.)*
- **Zero-Bypass Anti-Cheat Policy:** `scripts/kit_audit_engine.py` hard-blocks `// periphery:ignore` (`FORBIDDEN_PERIPHERY_IGNORE`) and quality-rule `// swiftlint:disable` (`FORBIDDEN_SWIFTLINT_DISABLE`: `function_parameter_count`, `cyclomatic_complexity`, `function_body_length`, `closure_body_length`, `force_unwrapping`, `force_try`, `force_cast`, `no_magic_numbers`, `empty_count`) across `App/` and `Sources/`. Delete genuinely dead code instead of suppressing Periphery (only `.periphery.yml -> retain_files` holds explicit catalog exemptions: `DesignSystem/Tokens|Localization|Accessibility`; `0` Micro-VM exemptions); only narrow technical protocol/wire disables (`async_without_await`, `discouraged_optional_boolean`) are permitted.
- **Strict Engine / UI Decoupling & UDF SSOT:** `Feature*`, `DesignSystem`, and `PresentationState` NEVER import `Engine*` or `PlatformServices`, and `Feature*` targets NEVER import each other horizontally. Cross-store UI intents route through `WorkbenchEventDispatcher` (`AppWorkspaceContext` SSOT), and cross-layer calls traverse `Sendable` struct-witness `*ActionPort` contracts wired exclusively in `AppComposition`.
- **Main-Thread & Strict Memory Safety (`SE-0461` & `SE-0458`):** Engine targets compile as `nonisolated` by default; UI targets compile as `@MainActor` by default; all targets enforce `.strictMemorySafety()` (`SE-0458` — localize `unsafe` strictly on minimal C/POSIX/pointer calls, use `MutexBox` across `async`/escaping boundaries). Every disk, Git, Keychain, or context/AST call invoked from `AppComposition` MUST execute off `@MainActor` inside `@concurrent` background helpers (`0` synchronous Keychain/disk calls in `init()` on `Frame 0`).
- **Narrow Visibility & SDK Isolation:** `0` `public` declarations outside `AppComposition`. Use `package` only for cross-target symbols (`package import` only when re-exported in `package` signatures; never repeat `package` on members inside `package extension`). Third-party SDKs remain encapsulated via `internal import` (`MCP` in `EngineRuntime`, `Containerization` in `EngineSandbox`, `SwiftTerm` in `FeatureTerminal`, `STTextView` in `FeatureSourceControl`).
- **DesignSystem & Localization Discipline:** `100%` of colors (`ThemePalette`), spacing/typography (`DS*`), SF Symbols (`AppSymbols`), and EN/RU strings (`AppStrings` + `Localizable.xcstrings`) live in `DesignSystem`. Forbidden in production sources: `Color.black`/`Color.white` in UI, `.buttonStyle(.bordered)`/`.borderedProminent`, `ObservableObject`/`@Published`/`@StateObject`/`AnyView`, `Bundle.main`, `print`/`NSLog`/`fatalError`, and `TODO`/`FIXME`/`HACK` markers.
- **Language, Brevity & Operational Safety:** Write all code, identifiers, and `.context/` nodes in **English**; write all Swift headers (`ROLE`/`BOUNDARIES`/`CONTEXT`), `MARK:` sections, docstrings, architectural comments, and chat responses in the **user's language** (never overwrite existing comments into English). Default to ultra-concise responses strictly on point (1–5 lines, no filler intros or restatements), expanding details only when explicitly asked. Never run destructive shell/Git commands (`rm -rf`, `git reset --hard`, force-push) without explicit user approval. In multi-agent workflows, subagents edit files only — **only the Coordinator** runs project builds and test suites.
