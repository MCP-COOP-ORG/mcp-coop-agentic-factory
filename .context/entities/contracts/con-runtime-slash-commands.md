---
id: "contract:runtime.slash-commands"
entityType: "Contract"
title: "SystemHarness & AAIF Slash Commands"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-10"
updated_at: "2026-11-10"
superseded_by: null
tags: ["slash-commands", "aaif-skills", "sticky-read-only", "kv-cache-directive", "interactive-interview", "session-compaction", "harness-learning"]
source_files:
  - "agentic-factory/Domain/Models/Runtime/SlashCommands/SlashCommandDomainModels.swift"
  - "agentic-factory/Domain/Contracts/SlashCommandRuntimeContracts.swift"
  - "agentic-factory/SystemHarness/Dataset/system-harness-catalog.json"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-plan.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-grill-me.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-goal.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-compact.md"
  - "agentic-factory/SystemHarness/Dataset/system-harness-cmd-learn.md"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandCatalogService.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandInputParser.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandExecutionGate.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SlashCommandOutputExtractor.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/SessionContextCompactionService.swift"
  - "agentic-factory/Core/Runtime/SlashCommands/UITestSlashMockRuntimeSupport.swift"
  - "agentic-factory/Core/Runtime/Harness/Parsers/HarnessLearningWriter.swift"
  - "agentic-factory/Core/Runtime/Kernel/WorkspaceRuntimeCoordinator+SlashCommands.swift"
  - "agentic-factory/Features/PromptComposer/Components/SlashCommandPaletteView.swift"
  - "agentic-factory/Features/PromptComposer/Components/PromptActiveModeChipView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputInteractiveQuestionCardView.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputCompactionDividerView.swift"
  - "agentic-factory/Features/Workspace/Components/WorkspaceLearnProposalBannerView.swift"
  - "agentic-factory/Features/Workspace/ViewModels/WorkspaceViewModel+SlashCommands.swift"
relations:
  - type: "DEPENDS_ON"
    target: "contract:runtime.system-harness"
  - type: "DEPENDS_ON"
    target: "contract:runtime.harness-discovery"
  - type: "DEPENDS_ON"
    target: "contract:runtime.agent-caching"
  - type: "DEPENDS_ON"
    target: "contract:runtime.cognitive-state-graph"
  - type: "DEPENDS_ON"
    target: "contract:runtime.sandbox"
  - type: "DEPENDS_ON"
    target: "contract:inspector.artifacts-context"
  - type: "DEPENDS_ON"
    target: "contract:workspace.agent-output-timeline"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: SystemHarness & AAIF Slash Commands (`contract:runtime.slash-commands`)

> Spec-Driven Development (SDD) specification defining the declarative Slash Commands subsystem unifying built-in `SystemHarness` workflow commands (`[SYS]`: `/plan`, `/grill-me`, `/goal`, `/compact`, `/learn`) and user-invocable AAIF `SKILL.md` packages (`[SKILL]`), interactive `/` palette in `PromptComposer`, 100% KV-cache-safe directive injection, sticky `Read-Only` runtime gating, interactive `/grill-me` question cards, host-confirmed Zero-Trust `/learn` persistence, and JSONL-checkpointed `/compact` summarization.

---

## 1. Architectural Invariants & Design Boundaries

1. **Zero Hardcode & Bundled Dataset Ownership:**
   - All built-in `[SYS]` command metadata and workflow prompt templates live exclusively inside `agentic-factory/SystemHarness/Dataset/`:
     - Catalog entry array `"slashCommands"` inside `system-harness-catalog.json`.
     - Five dedicated Markdown templates:
       - `system-harness-cmd-plan.md`
       - `system-harness-cmd-grill-me.md`
       - `system-harness-cmd-goal.md`
       - `system-harness-cmd-compact.md`
       - `system-harness-cmd-learn.md`
   - Zero hardcoded prompt prose in `Domain`, `Core`, or `Features`.

2. **100% Server KV-Cache Preservation (`Contour #1` Compatibility):**
   - Invoking any workflow slash command (`/plan`, `/grill-me`, `/goal`, `/learn`, or `/<skill>`) **MUST NEVER** mutate `pinnedSystemPrompt` or alter the wire `tools` JSON schema array in `BranchPromptCacheCoordinator` mid-session.
   - Instead, the rendered command template is appended as a structured `<slash_command_directive>` XML block at the **tail of the user turn message** (mirroring `<context_graph_delta>`), preserving 100% prefix cache hits across `Explore -> Plan -> Proceed -> Execute`.
   - `Read-Only` restrictions (`blocksMutatingTools == true`) are enforced deterministically at runtime inside `SlashCommandExecutionGate` (blocking `write_file`, `edit_file`, `run_command`, `delegate_execution`, and non-readOnly MCP tools before execution while keeping the wire `tools` array byte-for-byte identical).

3. **AAIF `agentskills.io` (Autumn 2026) Standard Unification:**
   - `HarnessSkillParser` parses YAML frontmatter extensions:
     - `user-invocable: Bool` (default `true`) — exposes the skill in the `/` command palette as `/<skill-slug>` with badge `[SKILL]`.
     - `disable-model-invocation: Bool` (default `false`) — when `true`, omits the skill from the automatic `<available_skills>` XML system prompt catalog so only explicit `/<skill-slug>` invocation loads it.
     - `argument-hint: String?` (default `nil`) — displayed in the `/` autocomplete palette.
   - When a `[SKILL]` command is invoked as `/<slug> <args>`, if the `SKILL.md` body contains `$ARGUMENTS`, every occurrence is replaced with `<args>`; otherwise, if `<args>` is non-empty, it is preserved as the user request accompanied by the skill directive.
   - Disabling a skill tile in `Workspace -> Harness -> Rules / Skills` (`disabledHarnessIDs`) immediately hides it from the `/` palette; built-in `[SYS]` commands remain an always-available core in `/` (and in `[MA]`'s info tooltip) without adding clutter tiles to `Workspace -> Harness`.

4. **Zero-Trust Sandbox Integrity for `/learn`:**
   - `ProtectedPathPolicy` and `SeatbeltProfileBuilder` remain 100% locked against direct agent `write_file` / `edit_file` / `run_command` writes to `.agents/` and `~/.mcp-coop/config/`.
   - `/learn` instructs the agent to emit a structured `<harness_learn_proposal>` JSON payload. The host runtime extracts it and presents a non-blocking review banner (`WorkspaceLearnProposalBannerView` built on shared `AppActionBannerCardView`) where the user selects `Local (.agents/)` or `Global (~/.mcp-coop/config/)` and clicks `Save`, triggering host-side `HarnessLearningWriter` + immediate harness & `/` palette refresh.

---

## 2. Wire & Structured Extraction Protocols

### 2.1. Tail Directive XML Envelope (`<slash_command_directive>`)
Appended to the outbound `LLMChatMessage` content for the turn (never persisted inside the user's visible `ConversationMessage.text` in `AgentOutput`):
```xml
<slash_command_directive name="plan" source="system" lifecycle="sticky_read_only" read_only="true">
[Rendered Markdown body of system-harness-cmd-plan.md or SKILL.md]
</slash_command_directive>
```

### 2.2. Interactive `/grill-me` Question Envelope (`<grill_me_question>`)
Emitted at the end of an assistant turn in `/grill-me` mode, stripped from visible Markdown prose by `SlashCommandOutputExtractor`, and decoded into `InteractiveGrillQuestionPayload`:
```xml
<grill_me_question>
{
  "question": "Single focused architectural question?",
  "options": [
    {
      "id": "opt_1",
      "title": "Option 1 summary",
      "description": "Concise trade-off explanation",
      "isRecommended": true
    },
    {
      "id": "opt_2",
      "title": "Option 2 summary",
      "description": "Alternative trade-off",
      "isRecommended": false
    }
  ]
}
</grill_me_question>
```

### 2.3. `/learn` Draft Proposal Envelope (`<harness_learn_proposal>`)
Emitted by the assistant during `/learn`, stripped from raw XML clutter (leaving human-readable explanation in chat), and decoded into `HarnessLearnProposal`:
```xml
<harness_learn_proposal>
{
  "kind": "skill",
  "suggestedSlug": "swiftui-glass-audit",
  "title": "SwiftUI Glass Audit",
  "summary": "Reusable checklist learned from session corrections",
  "recommendedScope": "local",
  "markdownContent": "---\nname: swiftui-glass-audit\ndescription: ...\n---\n\n# Instructions..."
}
</harness_learn_proposal>
```

---

## 3. Business Acceptance Criteria (`SDD AC-1 .. AC-11`)

- **`AC-1` (Declarative `SystemHarness` `[SYS]` Catalog):** `system-harness-catalog.json` defines `slashCommands` for `/plan`, `/grill-me`, `/goal`, `/compact`, and `/learn` paired with 5 bundled `.md` templates loaded by `BundledSystemHarnessDatasetLoader` into `SystemHarnessDatasetSnapshot`. Shown in `/` palette and `[MA]` info passport.
- **`AC-2` (AAIF `SKILL.md` `[SKILL]` Unification & Harness Sync):** `HarnessSkillParser` parses `user-invocable`, `disable-model-invocation`, and `argument-hint`. Active user-invocable skills appear in `/` with `$ARGUMENTS` interpolation; skills with `disable-model-invocation: true` are omitted from `<available_skills>`; toggling a skill off in `Workspace -> Harness` hides it from `/`.
- **`AC-3` (`PromptComposer` `/` Autocomplete Palette & AppKit Responder Hygiene):** Typing `/<query>` at the start of `PromptNativeTextEditor` or after any whitespace/newline outside inline code backticks opens an upward-floating `SlashCommandPaletteView` strictly above `PromptComposerView` with dynamic content height for `1...5` rows (`slashPaletteMaxVisibleRows = 5`) and vertical scroll beyond `5` rows. `Up`/`Down`, `Tab`/`Return`, `Esc` (closes palette only without losing editor focus), and mouse click select and replace only the active `/<query>` token at the cursor while preserving surrounding text.
- **`AC-4` (KV-Cache-Safe Directive Delivery across `Loop` & `Graph` + `.context/`):** Workflow commands leave `pinnedSystemPrompt` and wire `tools` unchanged, append `<slash_command_directive>` to the user turn payload, execute seamlessly in both `Loop Engineering` and `Graph Engineering` (`[THK] ⇄ [DEC] → [EXC]`), and leverage `query_context` / `.context/` rules when Context Graph is enabled.
- **`AC-5` (Hybrid Sticky `Read-Only` Mode for `/plan` & `/grill-me`):** Invoking `/plan` or `/grill-me` activates a session-persisted `SessionStickySlashMode` rendered via `PromptActiveModeChipView` (`Read-Only ×`) in `PromptAccessoryBarView`'s `leadingContent` slot. While active, `SlashCommandExecutionGate` blocks all mutating tool calls across multi-turn follow-ups until dismissed (`×`), overridden by `/goal`, or exited via `Proceed`.
- **`AC-6` (`/grill-me` Flow & Interactive Question Card):** Asks strictly 1 question per turn in `Read-Only` mode and emits `<grill_me_question>`. `AgentOutputInteractiveQuestionCardView` renders clickable 1-click option buttons (with `Recommended` badge on option 1) alongside normal text input support in `PromptComposer`.
- **`AC-7` (`/plan` Flow, Quarantine `.plan` Artifact & `Proceed` CTA):** Audits codebase & `.context/` in `Read-Only`, outputs a structured Markdown plan automatically stored in `SessionArtifactStore` (`Inspector -> Artifacts`, `.plan`), and displays a **«Реализовать план» (`Proceed`)** button on the plan turn that clears `Sticky Read-Only` mode and triggers implementation while preserving the hot KV cache.
- **`AC-8` (`/goal` Autonomous Verified Execution):** One-shot directive multiplying iteration budgets (`maxReActIterations` / `maxExecutionNodeIterations` / `maxGraphTransitionsPerTurn`) and instructing the agent to decompose, implement, run verification checks, sync `.context/`, and finish only when acceptance criteria are met or an external blocker occurs.
- **`AC-9` (`/learn` Zero-Trust Host Persistence Banner):** Extracts `<harness_learn_proposal>` and displays `WorkspaceLearnProposalBannerView` (reusing `AppActionBannerCardView`) with `Local (.agents/)` ↔ `Global (~/.mcp-coop/config/)` scope picker. Clicking `Save` writes atomically via `HarnessLearningWriter` and refreshes `Workspace -> Harness` and `/` palette immediately.
- **`AC-10` (`/compact` Semantic Checkpoint Summarization):** Summarizes accumulated conversation & cognitive branch history via `[THK]`, appends `.contextCompacted(summaryMarkdown:beforeTokens:afterTokens:)` to `events-<agentCode>.jsonl`, resets `[DEC]`/`[EXC]` histories prior to checkpoint, invalidates `BranchPromptCacheCoordinator` for a clean baseline, and renders `AgentOutputCompactionDividerView` (`Context Compacted`) in UI while retaining visual scrollback above it.
- **`AC-11` (`AgentOutput` Badges, Deterministic `Undo`, Localization & `.context/` Integrity):** User bubbles highlight `/command` chips, `rollbackToUserPrompt` (`Undo`) deterministically rolls back sticky mode state and `.contextCompacted` checkpoints, all UI strings support live `RU`/`EN` switching in `AppStrings`/`Localizable.xcstrings`, and `.context/` passes 4-contour validation (`0 errors / 0 warnings`).

---

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-localization]], [[mod-core-theme]], [[mod-core-navigation-accessibility]], [[mod-core-components]], [[mod-system-harness]], [[mod-core-runtime]], [[mod-feature-prompt-composer]], [[mod-feature-agent-output]], [[mod-feature-workspace]], [[mod-tests-suite]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
