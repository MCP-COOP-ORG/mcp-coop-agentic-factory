---
id: "flow:engine.command-permission-and-sandbox"
entityType: "Workflow"
title: "Command Risk Gate, APFS Shadow Dry-Run & Two-Tier Sandbox Pipeline"
summary: "Zero-trust tool execution flow chaining path validation, hooks, O(N) shell risk analysis, stateless Decision safety, APFS shadow runs, and Seatbelt/Micro-VM."
layer: "Infrastructure"
status: "active"
updated_at: "2026-11-30"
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

Zero-trust tool execution flow chaining path validation, hooks, O(N) shell risk analysis, stateless Decision safety, APFS shadow runs, and Seatbelt/Micro-VM.

## 1. Execution Pipeline
- **Step 1 (Boundary & Hook Pre-Check):** `AgentToolArgumentDecoder` applies ACI smart subpath resolution, `PathCanonicalizer` enforces `realpath` and `ProtectedPathPolicy`, `SlashCommandExecutionGate` blocks mutations in `Sticky Read-Only`, and "PreToolUse" hooks run.
- **Step 2 (`< 1 ms` Lexical Risk & 3-Mode Permission Gate):** `ShellCommandRiskAnalyzer` classifies pipelines/subshells into `.safeReadOrTest`, `.ambiguousMutationOrNetwork`, or `.criticalDestructive`; `defaultMode` evaluates ambiguous commands via context-free `Decision` `StatelessCommandSafetyClassifier`, escalating uncertain or critical commands to user approval while `turbo` preserves all hard sandbox boundaries.
- **Step 3 (Speculative APFS CoW Shadow Dry-Run):** When shadow review is active for risky mutations, `ShadowWorkspaceDryRunService` clones the workspace via `Darwin.clonefile`, executes inside the clone, computes `ShadowExecutionDelta`, and awaits user `Inspect Diff / Apply / Discard`.
- **Step 4 (`SandboxRuntimePort` Tier Routing, Warm Pool, Zero-Secret & Quotas):** `SandboxTierRouter` dispatches native toolchains to `SeatbeltSandboxRuntime` (`Tier 1`, PGID teardown + quotas) or untrusted scripts to `AppleContainerSandboxRuntime` (`Tier 2`, embedded in-process Apple `Containerization` `LinuxContainer` via `WarmMicroVMContainerPool` with SHA-256 Kata ARM64 kernel + VirtioFS) routed through `ZeroSecretGatewayService` and `SandboxEgressProxyService`.
- **Step 5 (Output DLP, Audit & Cache Invalidation):** `OutputDLPScrubber` redacts secret patterns (`[REDACTED:<kind>]`) across `stdout`/`stderr`/MCP outputs, `SecurityAuditLedgerStore` records blocked/redacted events (`0o600` JSONL), mutating runs invalidate `ToolOutputReadCacheStore`, and "PostToolUse" hooks run.

## 2. Behavioral & Failure Guarantees
- **G1 (100% KV-Cache Invariant 3-Mode Switching & Zero-Trust Gating):** Changing `Request Review / Default / Turbo` modes (with backward-compatible `"autoApprove" -> .defaultMode` decoding) never alters LLM tool declarations or `toolsSignatureHash`; `.turbo` and `.preferMicroVM` are locked in UI until Micro-VM OCI status is `.ready`, automatically downgrading (`.turbo -> .defaultMode`, `.preferMicroVM -> .autoHybrid`) if the image is removed.
- **G2 (Prompt-Injection-Proof Safety Judge & Fail-Closed OCI Micro-VM):** `StatelessCommandSafetyClassifier` receives zero chat/tool history (`OWASP ASI01` immune) and defaults to `.ask` on timeout/error; `.preferMicroVM` fails closed if the embedded OCI runtime/image is unavailable.
