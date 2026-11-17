---
id: "flow:engine.command-permission-and-sandbox"
entityType: "Workflow"
title: "Command Risk Gate, APFS Shadow Dry-Run & Two-Tier Sandbox Pipeline"
summary: "Zero-trust tool execution flow chaining path validation, hooks, O(N) shell risk analysis, stateless [DEC] safety, APFS shadow runs, and Seatbelt/Micro-VM."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-17"
tags: ["permission-pipeline", "shell-risk-gate", "shadow-dry-run", "sandbox-routing"]
relations:
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-execution]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-shell-inspection]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-runtime-llm]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-boundary]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-seatbelt]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-micro-vm]]"
  - type: "ROUTES_TO"
    target: "[[mod-engine-sandbox-network-guard]]"
  - type: "USES"
    target: "[[con-zero-trust-sandbox-and-egress-guard]]"
  - type: "USES"
    target: "[[con-llm-streaming-and-decisions-wire]]"
---

# Command Risk Gate, APFS Shadow Dry-Run & Two-Tier Sandbox Pipeline

Zero-trust tool execution flow chaining path validation, hooks, O(N) shell risk analysis, stateless [DEC] safety, APFS shadow runs, and Seatbelt/Micro-VM.

## 1. Execution Pipeline
- **Step 1 (Boundary & Hook Pre-Check):** `AgentToolArgumentDecoder` applies ACI smart subpath resolution, `PathCanonicalizer` enforces `realpath` and `ProtectedPathPolicy`, `SlashCommandExecutionGate` blocks mutations in `Sticky Read-Only`, and `PreToolUse` hooks run.
- **Step 2 (`< 1 ms` Lexical Risk & 4-Tier Permission Gate):** `ShellCommandRiskAnalyzer` classifies pipelines/subshells into `.safeReadOrTest`, `.ambiguousMutationOrNetwork`, or `.criticalDestructive`; `Auto` mode evaluates ambiguous commands via context-free `[DEC]` `StatelessCommandSafetyClassifier`, escalating uncertain or critical commands to user approval.
- **Step 3 (Speculative APFS CoW Shadow Dry-Run):** When shadow review is active for risky mutations, `ShadowWorkspaceDryRunService` clones the workspace via `Darwin.clonefile`, executes inside the clone, computes `ShadowExecutionDelta`, and awaits user `Inspect Diff / Apply / Discard`.
- **Step 4 (Tier Routing & Isolated Process Execution):** `SandboxTierRouter` dispatches native toolchains to `Seatbelt` (`Tier 1` SBPL + Mach allowlist + Clean ENV) or untrusted scripts to warm Linux `Micro-VM` (`Tier 2` RO `VirtioFS` + `OverlayFS`) routed through loopback `SandboxEgressProxyService`.
- **Step 5 (Cache Invalidation & Post-Hooks):** Any mutating execution invalidates `ToolOutputReadCacheStore` entries across session agents, triggers `PostToolUse` hooks, and emits workspace change notifications.

## 2. Behavioral & Failure Guarantees
- **G1 (100% KV-Cache Invariant Permission Switching):** Changing `Request Review / Default / Auto / Turbo` modes never alters LLM tool declarations or `toolsSignatureHash`.
- **G2 (Prompt-Injection-Proof Safety Judge & Fail-Closed VM):** `StatelessCommandSafetyClassifier` receives zero chat/tool history (`OWASP ASI01` immune) and defaults to `.ask` on timeout/error; `.preferMicroVM` fails closed if no `SHA-256`-verified VM image is installed.
