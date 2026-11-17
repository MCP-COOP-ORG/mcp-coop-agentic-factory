---
id: "contract:runtime.local-permissions"
entityType: "Contract"
title: "Local Permissions & Domain Proxy"
layer: "CrossCutting"
status: "active"
valid_from: "2026-11-11"
updated_at: "2026-11-11"
superseded_by: null
tags: ["local-permissions", "shell-ast-analyzer", "stateless-classifier", "egress-proxy", "ssrf-guard", "domain-allowlist", "kv-cache-invariance"]
source_files: []
relations:
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
  - type: "GOVERNED_BY"
    target: "decision:2026-11-02.runtime-sandbox-architecture"
---

# Contract: Local Permissions, AST/Classifier Gate & Host Domain Proxy (`contract:runtime.local-permissions`)

> Defines the four-tier `AgentLocalPermissionMode` control system, two-stage command inspection (`ShellCommandRiskAnalyzer` + context-free `[DEC]` `StatelessCommandSafetyClassifier`), and loopback `SandboxEgressProxyService` enforcing post-DNS SSRF blocking and domain allowlists without invalidating server prefix KV caches.

## 1. Scope & Architectural Invariants
- Provides runtime command execution gating and outbound network mediation across `run_command` and local `Stdio` MCP servers (`SandboxStreamingProcessChannel`).
- Preserves 100% LLM server prefix KV-cache invariance: switching `AgentLocalPermissionMode` (`Request Review`, `Default`, `Auto`, `Turbo`) never mutates tool declarations or `toolsSignatureHash`.
- Isolates AI-assisted command safety classification (`Auto` mode) in a context-free call to the `.decision` (`[DEC]`) model chain receiving only `(userGoalSummary, candidateCommand)` — zero conversation or tool-output history is exposed, neutralizing Indirect Prompt Injection (`OWASP ASI01`).

## 2. Acceptance Criteria
- **`AC-1` (Four Local Permission Modes & Session Persistence):** Supports `AgentLocalPermissionMode` (`.requestReview`, `.defaultMode` `[default]`, `.autoApprove`, `.turbo`) persisted in `SessionWorkspaceSnapshot` and surfaced via `PromptPermissionModeSelectorView` in `PromptAccessoryBarView`.
- **`AC-2` (Deterministic Shell Lexer & AST Risk Analyzer `< 1 ms`):** Tokenizes shell strings (`ShellCommandLexer` + `ShellCommandRiskAnalyzer`) across quotes, escapes, pipes `|`, chains `&&`/`||`/`;`, redirections `>`/`>>`, command substitutions `$(...)`/backticks, and wrappers (`sh -c`, `zsh -c`, `env`, `xargs`, `eval`), classifying commands into `.safeReadOrTest`, `.ambiguousMutationOrNetwork(reasons:)`, or `.criticalDestructive(reasons:)` (`rm -rf`, `git reset --hard`, `git clean -f`, `git push --force`, `sudo`, out-of-workspace paths).
- **`AC-3` (Stateless `[DEC]` Safety Classifier in `Auto` Mode):** Evaluates `.ambiguousMutationOrNetwork` commands under `.autoApprove` using `StatelessCommandSafetyClassifier` over the `.decision` model chain via `DecisionsChainExecutor` ([[con-runtime-decisions-api]]: `safety_verdict` `choice` + `is_destructive_or_exfiltration` `noul`, `0` output tokens, bounded timeout), falling back to user confirmation (`ask`) on uncertainty, timeout, or transport failure.
- **`AC-4` (Unified `CommandPermissionExecutionGate` & Sticky Read-Only Precedence):** Composes `SlashCommandExecutionGate` (`Sticky Read-Only` always blocks mutations first), `AgentLocalPermissionMode`, `ShellCommandRiskAnalyzer`, and `StatelessCommandSafetyClassifier` (`Request Review` asks on every command; `Default` auto-runs `.safeReadOrTest` and asks on ambiguous/destructive; `Auto` runs `[DEC]` classifier on ambiguous and asks on `.criticalDestructive`; `Turbo` auto-runs non-critical commands while still gating `.criticalDestructive` and protected paths).
- **`AC-5` (Loopback `SandboxEgressProxyService` & Proxy Token Auth):** Runs an actor-isolated `Network.framework` `HTTP` + `CONNECT` proxy bound strictly to `127.0.0.1:<ephemeralPort>` requiring a per-session `Proxy-Authorization` secret token so unauthenticated local processes cannot relay traffic.
- **`AC-6` (`PrivateIPRangeGuard` Anti-SSRF & DNS Rebinding Defense):** Resolves target hostnames on the host before dialing and blocks loopback, `RFC1918` private IPv4 (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`), `RFC6598` CGNAT (`100.64.0.0/10`), link-local/cloud metadata (`169.254.0.0/16`), and IPv6 loopback/ULA/link-local (`::1`, `fc00::/7`, `fe80::/10`) unless an explicit loopback preview port is allowlisted.
- **`AC-7` (Seatbelt Loopback Proxy Narrowing & Domain Allowlist Escalation):** When `proxyEndpointPort` is provided to `SeatbeltProfileBuilder` and `CleanEnvironmentBuilder`, narrows outbound Seatbelt rules to `(allow network-outbound (remote ip "localhost:<port>"))`, injects `HTTP_PROXY`/`HTTPS_PROXY`/`ALL_PROXY` credentials, and escalates unknown domains to the user (`Allow Once` in session memory or `Always Allow for Project` persisted in `ProjectResourceConfig.allowedNetworkDomains`).
- **`AC-8` (Unified Escalation Banner, Project Domain Management & Bilingual L10n):** Extends `WorkspaceMCPEscalationBannerView` and `ProjectSettingsView` with full `en`/`ru` localization and accessibility identifiers to review pending shell commands (monospaced preview), approve/deny network domains, and remove saved project domains.

## 3. Key Protocols & Domain Types
- **`AgentLocalPermissionMode` & `ProjectResourceConfig.allowedNetworkDomains`** — Permission mode enum and per-project persisted domain allowlist.
- **`ShellCommandRiskAnalyzing` (`ShellCommandLexer`, `ShellCommandRiskAnalyzer`)** — Deterministic shell tokenizer and risk classifier.
- **`CommandSafetyClassifying` & `CommandPermissionGating`** — Context-free `[DEC]` classifier and continuation-backed runtime execution gate.
- **`SandboxEgressProxying` (`SandboxEgressProxyService`, `PrivateIPRangeGuard`)** — Ephemeral loopback `HTTP/CONNECT` proxy with SSRF protection and domain policy callbacks.

## 4. Participating Graph Nodes
- **Modules:** [[mod-domain]], [[mod-core-sandbox]], [[mod-core-runtime]], [[mod-feature-prompt-composer]], [[mod-feature-workspace]], [[mod-feature-detail-settings]], [[mod-core-localization]], [[mod-core-navigation-accessibility]]
- **Decisions:** [[dec-2026-10-29-foundation-architecture]], [[dec-2026-11-02-runtime-sandbox-architecture]]
