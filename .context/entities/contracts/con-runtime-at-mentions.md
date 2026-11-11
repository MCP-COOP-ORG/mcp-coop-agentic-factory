---
id: "contract:runtime.at-mentions"
entityType: "Contract"
title: "Native @-Mentions & Context Injection"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-11"
updated_at: "2026-11-11"
superseded_by: null
tags: ["at-mentions", "composer-autocomplete", "progressive-injection", "kv-cache-directive", "zero-trust-boundary", "two-way-chip-sync"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/ComposerTriggerScanner.swift"
  - "agentic-factory/Domain/Models/Runtime/AtMentions/AtMentionDomainModels.swift"
  - "agentic-factory/Domain/Contracts/AtMentionRuntimeContracts.swift"
  - "agentic-factory/Core/Sandbox/Boundary/WorkspaceSafeFileWalker.swift"
  - "agentic-factory/Core/Runtime/AtMentions/AtMentionCatalogService.swift"
  - "agentic-factory/Core/Runtime/AtMentions/AtMentionPassportBuilders.swift"
  - "agentic-factory/Core/Runtime/AtMentions/AtMentionContextResolver.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+AtMentions.swift"
  - "agentic-factory/Core/Accessibility/AppAccessibilityIDs+AtMentions.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+AtMentions.swift"
  - "agentic-factory/Core/Localization/Models/AppStrings+AtMentionsRuntime.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptAutocompletePaletteScaffoldView.swift"
  - "agentic-factory/Features/PromptComposer/Components/AtMentionPaletteView.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerAutocompleteController.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerAutocompleteController+Actions.swift"
  - "agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel+AtMentions.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+AtMentions.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.slash-commands"
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "contract:runtime.context-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.mcp-connectors"
  - type: "DEPENDS_ON"
    target: "contract:runtime.subagent-orchestration"
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-caching"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "DEPENDS_ON"
    target: "contract:inspector.changes-worktree"
  - type: "DEPENDS_ON"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "contract:workspace.agent-output-timeline"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Native `@`-Mentions & Progressive Context Injection (`contract:runtime.at-mentions`)

> Spec-Driven Development (SDD) specification defining the native keyboard-first `@`-mentions subsystem across 7 live factory contours (`[FILE]`/`[DIR]`, `[SYM]`, `[CTX]`, `[GIT]`, `[AGENT]`, `[ART]`, `[MCP]`), unified `/` + `@` composer trigger scanning, two-way inline `@token` ↔ top attachment chip synchronization, Smart Progressive Injection with Contour #4 `SHA-256` Read-Cache warmup, `[MA]` subagent delegation directives, Zero-Trust boundary enforcement, and 100% Contour #1 Server KV-Cache preservation.

---

## 1. Architectural Invariants & Scope Boundaries

1. **7 Native Runtime Contours (Zero Static Mocks, Zero `Rules` Duplication):**
   - **`filesAndFolders` (`[FILE]` / `[DIR]`):** Safe relative files and directories inside the bound `WorkspaceAuthority` indexed via `WorkspaceSafeFileWalker` (respecting `.gitignore`, `AgentToolTokens.ignoredSearchDirectories`, `lstat` symlink checks, and `ProtectedPathPolicy`).
   - **`astSymbols` (`[SYM]`):** In-memory Swift declarations (`SwiftASTSymbolDescriptor` with 1-based `#L<line>`) from `ContextGraphSnapshot`.
   - **`contextGraph` (`[CTX]`):** Architectural GoT nodes (`mod-*`, `con-*`, `dec-*`, `dom-*`) from `ContextGraphSnapshot`.
   - **`git` (`[GIT]`):** Working-tree diff (`@git:diff` when modified files exist in `Changes`) and local unpushed commits (`@git:<shortSHA>` from `AgentUnpushedCommitItem`).
   - **`subagents` (`[AGENT]`):** Resident declarative squad members from `SystemHarnessProviding.declaredSquadSpecs` excluding `[MA]` (`@explorer`, `@implementer`, `@reviewer`).
   - **`artifacts` (`[ART]`):** Quarantined session items from `SessionArtifactStore` (`Plans`, `Walkthroughs`, `Attached Files`, `Images`).
   - **`mcpResources` (`[MCP]`):** Live discovered resources (`MCPDiscoveredResourceDescriptor`) from connected `MCPSessionPool` servers.
   - **Explicit Exclusions:** `Rules` (already compiled into `pinnedSystemPrompt` via `Workspace -> Harness`) and extra `@` buttons in `PromptAccessoryBarView` (`+` retains Finder/Connectors import; `@` is keyboard-triggered with placeholder hint).

2. **Honest Session Mode & A/B Experiment Isolation (`AC-1`):**
   - **`Scratch` Mode (`authority.mode.isScratch == true`):** Only session-scoped contours (`[AGENT]`, `[ART]`, `[MCP]`) appear in the `@` palette and resolver; `[FILE]`, `[DIR]`, `[SYM]`, `[CTX]`, and `[GIT]` are hidden until a project directory is bound.
   - **`AgentContextGraphMode == .disabled`:** All `[CTX]` nodes are excluded from both the `@` palette and `AtMentionContextResolver` so A/B experiments against `.context/` remain 100% uncontaminated.

3. **100% Server Prefix KV-Cache Preservation (`Contour #1` — `AC-6`):**
   - Resolving `@`-mentions **MUST NEVER** mutate `pinnedSystemPrompt` or alter wire `tools` JSON schemas mid-session.
   - Resolved payloads and `@subagent` orchestration directives are appended strictly at the **tail of the outbound user turn message** inside `<mentioned_context>...</mentioned_context>` (alongside `contextSupplement` and `<slash_command_directive>`), while keeping persisted `ConversationMessage.text` clean for `AgentOutput` rendering.

4. **6 Shared `DRY` Unifications Across `/` and `@`:**
   - `ComposerTriggerScanner` (`Domain`): single UTF-16 boundary & backtick-aware token scanner shared by `SlashCommandTokens` (`/`) and `AtMentionTokens` (`@`).
   - `WorkspaceSafeFileWalker` (`Core/Sandbox/Boundary`): single Zero-Trust workspace tree enumerator shared by `SearchCodebaseToolExecutor`, `AtMentionCatalogService`, and `[DIR]` passport generation.
   - `AppAttachmentChipView` (`Core/Components`): generalized chip presentation shared by `+` attachments and `@` mentions in both `PromptComposerView` and `AgentOutputUserTurnBubbleView`.
   - `PromptAutocompletePaletteScaffoldView` (`Features/PromptComposer/Components`): shared upward-floating `1...5` dynamic row card + `ScrollViewReader` container shared by `SlashCommandPaletteView` and `AtMentionPaletteView`.
   - Unified autocomplete callbacks on `PromptNativeTextEditor` (`isAutocompletePaletteVisible`, `onAutocompleteMoveUp/Down/Confirm/Dismiss`) eliminating duplicate AppKit `doCommandBy` branches.
   - `ToolOutputReadCacheStore.seedPreloadedRead(...)` (`Core/Runtime/Cache`): reuses `makeReadFileTargetKey` and `makeQueryContextTargetKey` so full-text `[FILE]` and `[CTX]` injections warm Contour #4 `SHA-256` Read Cache.

---

## 2. Tokenization Grammar, Hybrid Palette UX & Two-Way Chip Sync

1. **Trigger & Query Grammar (`AC-2`):**
   - Trigger character `@` activates **only** at `text.startIndex` or immediately after whitespace/newline, and **only** when the count of backticks `` ` `` before the caret is even (ignoring inline `` `@foo` `` and fenced ``` code blocks).
   - Concatenated strings such as `user@domain.com` or `package@1.0.0` have a non-whitespace character before `@` and **never** trigger the palette.
   - Valid `@` query characters: Unicode letters, decimal digits, and path/symbol punctuation `/`, `.`, `:`, `-`, `_`, `#` (`AtMentionTokens.isValidAutocompleteQueryCharacter`).

2. **Hybrid Navigation State Machine (`AC-2`):**
   - **Empty query (`@`) with `selectedCategory == nil`:** Displays compact category filter rows (only categories available in the current session mode) followed by priority active session items (modified files from `Inspector -> Changes` and recent `SessionArtifactStore` items). Selecting a category sets `selectedCategory` without closing the palette; pressing `Esc` while inside `selectedCategory` steps back to root categories (pressing `Esc` at root dismisses the palette while keeping `NSTextView` focus).
   - **Non-empty query (`@ker`, `@con-`, `@diff`, `@Models/User.swift`):** Immediately switches to ranked cross-contour fuzzy search across all active contours, capped to `AtMentionTokens.maxFuzzyResults` (`30` items) for zero UI lag.
   - **Ranking tiers:** Exact token/basename match > prefix match on basename/slug > camelCase / path-segment boundary match > substring match, with a deterministic tie-break boost for dirty files in `Changes` and recent session `Artifacts`.

3. **Inline `@Token` Preservation & Two-Way Chip Sync (`AC-3`):**
   - Confirming a candidate replaces the active `@<query>` range with `@<displayToken> ` (preserving trailing space if already present) and places the UTF-16 caret immediately after the space, preserving natural sentence structure (*"сверь `@AgentKernel.swift` с `@con-runtime-sandbox` через `@explorer`"*).
   - `PromptComposerAutocompleteController` maintains `pendingMentions: [AtMentionAttachment]` in two-way sync with `promptText`:
     - **Text → Chips:** Editing `promptText` retains in `pendingMentions` only attachments whose `@<displayToken>` still exists as a valid standalone `@`-token in `promptText` (plus reconciles exact manual `@<token>` matches from the live catalog).
     - **Chips → Text:** Clicking `×` on a chip removes its `@<displayToken>` (and collapses an adjacent duplicate space) from `promptText` while clamping `caretUTF16Offset` safely in UTF-16 units.

---

## 3. Wire Protocol (`<mentioned_context>`) & Progressive Injection Budgets

Appended to the outbound LLM user turn message (never stored inside `ConversationMessage.text`):

```xml
<mentioned_context>
<mention kind="file" token="@agentic-factory/Core/Runtime/Kernel/AgentKernel.swift" path="agentic-factory/Core/Runtime/Kernel/AgentKernel.swift" injection="full" lines="1-184" sha256="a1b2c3d4">
Showing lines 1-184 of 184
1: // ...
</mention>
<mention kind="symbol" token="@PathCanonicalizer#L13" path="agentic-factory/Core/Sandbox/Boundary/PathCanonicalizer.swift" lines="1-48" injection="symbol_slice">
Showing lines 1-48 of 131
1: // ...
</mention>
<mention kind="directory" token="@agentic-factory/Core/Sandbox" path="agentic-factory/Core/Sandbox" injection="structural_passport">
[Directory Structural Passport — 11 files. Use read_file(path, start_line, end_line) for specific sections.]
- Boundary/PathCanonicalizer.swift — struct PathCanonicalizer (#L13)
...
</mention>
<subagent_delegation_directive read_only="false">
The user explicitly mentioned subagent role(s): @explorer (SA-1), @reviewer (SA-3).
You MUST delegate the corresponding subtasks to these subagents via `delegate_subagent` (dispatching independent read-only tasks in parallel within the same step when appropriate).
</subagent_delegation_directive>
</mentioned_context>
```

### Progressive Disclosure Thresholds (`AtMentionTokens` — `AC-4`, `AC-5`):
- **Full File Injection (`[FILE]`):** Files `<= 32_768` bytes and `<= 400` lines are injected in full (`ReadFileToolExecutor` numbered format) and immediately registered in `ToolOutputReadCacheStore.seedPreloadedRead(...)` across active branches (`[THK]`, `[DEC]`, `[EXC]`) so redundant `read_file` calls return the Contour #4 `SHA-256` cache stub.
- **Oversized File Passport (`[FILE]` > cap):** Injects header preview (first `60` lines) + extracted `SwiftASTSymbolDescriptor` outline (`#L<line>`) with instruction to call `read_file` on specific line ranges.
- **AST Symbol Slice (`[SYM]`):** Injects `[max(1, line - 10) ... min(totalLines, line + 45)]` with 1-based line numbers and file path.
- **Context Graph Node (`[CTX]`):** Injects validated Markdown specification + neighbor summary + AST symbol signatures, and seeds `ToolOutputReadCacheStore` for `query_context` (`depth: 1, includeAST: true`).
- **Directory Passport (`[DIR]`):** Lists up to `60` safe child relative paths + top-level AST symbol skeletons without dumping raw file bodies.
- **Git Context (`[GIT]`):** Executes `SafeGitCommandRunner` (`diff HEAD` or `show <sha>`): if `<= 24_576` bytes, injects full unified diff; if larger, injects `diff --stat` + touched file list + bounded key hunks (`<= 16_384` bytes).
- **Session Artifact (`[ART]`) & MCP Resource (`[MCP]`):** Text artifacts/resources (`<= 32_768` bytes) inject text content (bounded preview above cap); binary/image artifacts inject structured metadata passport (`kind`, `fileName`, `byteCount`, `sha256`).
- **`@Subagent` Routing & `Sticky Read-Only` Precedence (`AC-5`):** Requests always stay in `[MA]`'s unified timeline. When `blocksMutatingToolsInTurn == true` (`/plan` or `/grill-me`), `<subagent_delegation_directive read_only="true">` instructs `[MA]` that read-only research delegation (`@explorer`, read-only `@reviewer`) is permitted while mutating delegations (`@implementer` write operations) are gated by `SlashCommandExecutionGate` without crashing the turn.

---

## 4. Zero-Trust Security, `JSONL` Persistence & `Undo` (`AC-7`, `AC-8`)

1. **Zero-Trust Validation (`AC-7`):** Every file/folder candidate and manual `@path` token passes `PathCanonicalizer.validatePath(..., intent: .read, authority:)`, explicit `lstat` / `isSymbolicLinkKey` escape rejection, and secret read-denylist checks (`ProtectedPathPolicy`: `.env*`, `.pem`, `.key`, `id_rsa`, `id_ed25519`, `.git/hooks`, `.git/config`, external paths). Blocked or nonexistent manual `@tokens` never abort `submitPrompt`: secret bytes are withheld and a localized `.warning` `AgentRuntimeLogRecord` is emitted to `Inspector -> Logs`.
2. **Event-Sourced `JSONL` & `Undo` (`AC-8`):** `AgentSessionEventPayload.userPromptSubmitted` and `ConversationMessage` persist `mentions: [AtMentionAttachment]` (default `[]`, backward-compatible `decodeIfPresent`). Replaying `events-MA.jsonl` restores header chips and inline `@token` highlights; `rollbackToUserPrompt` (`Undo`) deterministically rolls back the turn, its `mentions`, and invalidates `ToolOutputReadCacheStore`.

---

## 5. Canonical Layer & Type Blueprint

- **`Domain`:**
  - `agentic-factory/Domain/Models/Runtime/ComposerTriggerScanner.swift` (`ComposerTriggerScanner`, `ActiveComposerTriggerMatch`)
  - `agentic-factory/Domain/Models/Runtime/AtMentions/AtMentionDomainModels.swift` (`AtMentionTokens`, `AtMentionCategoryKind`, `AtMentionBadgeKind`, `AtMentionTarget`, `AtMentionCandidateDescriptor`, `AtMentionAttachment`, `ResolvedAtMentionItem`, `AtMentionResolutionOutcome`)
  - `agentic-factory/Domain/Contracts/AtMentionRuntimeContracts.swift` (`AtMentionCatalogProviding`, `AtMentionContextResolving`)
- **`Core`:**
  - `agentic-factory/Core/Sandbox/Boundary/WorkspaceSafeFileWalker.swift` (`WorkspaceSafeFileWalker`, `WorkspaceIndexedEntry`)
  - `agentic-factory/Core/Runtime/AtMentions/AtMentionCatalogService.swift` (`AtMentionCatalogService`)
  - `agentic-factory/Core/Runtime/AtMentions/AtMentionContextResolver.swift` (`AtMentionContextResolver`)
  - `agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+AtMentions.swift`
  - `agentic-factory/Core/Accessibility/AppAccessibilityIDs+AtMentions.swift`
  - `agentic-factory/Core/Localization/Models/AppStrings+AtMentions.swift`
- **`Features`:**
  - `agentic-factory/Features/PromptComposer/Components/PromptAutocompletePaletteScaffoldView.swift`
  - `agentic-factory/Features/PromptComposer/Components/AtMentionPaletteView.swift`
  - `agentic-factory/Features/PromptComposer/ViewModels/PromptComposerAutocompleteController.swift`
  - `agentic-factory/Features/PromptComposer/ViewModels/PromptComposerViewModel+AtMentions.swift`
  - `agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+AtMentions.swift`

---

## 6. Business Acceptance Criteria (`SDD AC-1 .. AC-8`)

- **`AC-1`:** Live 7-contour `@` catalog adapting honestly to `Scratch` mode (`[AGENT]`, `[ART]`, `[MCP]` only) and `ContextGraphMode == .disabled` (`[CTX]` excluded).
- **`AC-2`:** Word-boundary & backtick-safe `@` trigger, hybrid empty-`@` categories + priority session items, and instant ranked fuzzy search on query input (`1...5` dynamic rows, keyboard `↑`/`↓`/`Tab`/`Return`/`Esc`).
- **`AC-3`:** Multiple inline `@tokens` per prompt coexisting with `/` and `+`, trailing-space cursor placement, two-way `inline @token ↔ top chip` sync, and updated `/` + `@` placeholder without extra accessory buttons.
- **`AC-4`:** Smart Progressive Injection (full text + Contour #4 `SHA-256` Read-Cache warmup for `[FILE]`/`[CTX]`; `#L` slice for `[SYM]`; compact structural passports for `[DIR]`, oversized files, and large `[GIT]` diffs).
- **`AC-5`:** `[MA]` timeline exclusivity with `<subagent_delegation_directive>` for `@explorer`/`@implementer`/`@reviewer` and `Sticky Read-Only` safety precedence.
- **`AC-6`:** 100% Contour #1 Server KV-Cache preservation (`pinnedSystemPrompt` and `tools` untouched; tail `<mentioned_context>` delivery in both `Loop` and `Graph` modes).
- **`AC-7`:** Zero-Trust path canonicalization, `lstat` symlink escape rejection, `ProtectedPathPolicy` secret blocking, and non-fatal `.warning` logging in `Inspector -> Logs`.
- **`AC-8`:** Clean `AgentOutput` user bubble chips + inline `@token` accent styling (raw `<mentioned_context>` hidden), `events-MA.jsonl` persistence, deterministic `Undo`, and live `RU`/`EN` localization.

---

## 7. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-core-theme]], [[mod-core-localization]], [[mod-core-navigation-accessibility]], [[mod-core-components]], [[mod-feature-prompt-composer]], [[mod-feature-agent-output]], [[mod-feature-workspace]], [[mod-tests-suite]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
