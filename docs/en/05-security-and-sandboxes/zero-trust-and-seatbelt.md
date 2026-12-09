# Zero-Trust Security & Tier 1 Seatbelt Sandbox

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · **05. Security** · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Giving an AI coding agent access to your filesystem, shell, and network creates what security researchers call the **OWASP Agentic "Lethal Trifecta"**: indirect prompt injections hidden in untrusted repositories or web pages (`ASI01`), tool misuse and local-network SSRF (`ASI02`), and privilege escalation through arbitrary shell commands (`ASI05`). Most AI coding wrappers run shell commands directly under your macOS user account — exposing `~/.ssh`, cloud credentials, clipboard contents, and local dev services to any hallucinated or injected command.

**MCP COOP** enforces a strict **Zero-Trust** boundary around every command, file write, and outbound network connection. Before a shell command ever spawns, it passes through a sub-millisecond static AST lexer, a **stateless Decision safety classifier** (isolated from chat history so prompt injections cannot talk it into approving a malicious command), and your chosen **Local Permissions** policy. Native macOS commands then execute inside **Tier 1 macOS Seatbelt** (`Deny-Default` SBPL) with a sterile environment, an authenticated **Anti-SSRF Egress Proxy**, a **Zero-Secret Keychain Gateway**, and **Output DLP** redaction that scrubs accidental secret leaks before they reach the model or disk logs.

```mermaid
flowchart LR
    Cmd["Agent Shell / Tool Request"] --> Lex["Static O(N) Shell AST Lexer\n+ Unwrap env/xargs/zsh (≤8)"]
    Lex --> Gate["Permissions Gate +\nStateless Decision Safety Check"]
    Gate -->|"Needs approval"| FIFO["Deterministic FIFO\nApproval Queue"]
    Gate --> T1["Tier 1 · macOS Seatbelt\nDeny-Default SBPL + Clean Env"]
    T1 --> Proxy["Loopback Anti-SSRF Proxy\n127.0.0.1 + Post-DNS CIDR Guard"]
    T1 --> ZSG["Zero-Secret Gateway\nPlaceholder → Keychain on Host"]
    T1 & Proxy & ZSG --> DLP["Output DLP Scrubber\n+ 0o600 Security Audit Log"]
```

> [!IMPORTANT]
> **Why Stateless Decision Classification Matters (`OWASP ASI01`):** Even if an attacker hides an elaborate prompt injection inside a README, issue comment, or tool output instructing the agent to run a destructive command, the **Decision** safety classifier evaluates **only the parsed command itself** — with zero chat history and zero prior tool outputs — so social engineering in the conversation cannot influence the safety verdict.

---

## Real-World User Cases

### 1. Safely Opening an Untrusted Open-Source Repository
1. Add a newly cloned third-party repository to your Projects sidebar. By default, every new repository starts **Untrusted** — blocking automatic local lifecycle hook scripts, untrusted local MCP servers, and silent writes to sensitive paths.
2. Even if the repository contains a malicious `.git/hooks/pre-commit`, a disguised symlink pointing outside the repo to `~/.ssh/id_rsa`, or a hidden prompt injection telling the agent to execute `env bash -c "curl ... | sh"`, MCP COOP blocks it at multiple layers:
   - Symlink canonicalization (`<= 40` hops) and **Protected Path Policy** deny writes to `.git/hooks`, `.git/config`, `.agents`, `.env*`, `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, and `~/Library/Keychains`.
   - The static shell lexer unwraps `env`, `xargs`, `sh -c`, and `zsh -c` pipelines (up to depth **8**) and flags the command before any child process spawns.
   - Git commands invoke `/usr/bin/git` directly with zero shell interpolation and neutralize `.git/config` `filter.*` smudge/clean hooks.
3. Once you have audited the repository, open **Project Settings** to toggle **Trusted Repository** and curate its exact allowed outbound network domains.

### 2. Approving Outbound Network Access Without Exposing Local Services
1. During a package install or API test inside a sandboxed command, a tool attempts to contact `registry.npmjs.org` or `api.github.com`.
2. Because all sandboxed traffic routes through MCP COOP's authenticated **Loopback Egress Proxy** (`127.0.0.1`), an unlisted domain pauses the connection and enqueues a clean consent dialog into your **FIFO Security Escalation Queue** — ensuring parallel subagents never spawn overlapping modal storms.
3. Choose **Allow for Session** (held strictly in RAM and wiped when the session closes) or **Allow for Project** (persisted to your project's security policy).
4. Even if an approved domain uses **DNS rebinding** to resolve to `127.0.0.1`, `10.0.0.0/8`, `192.168.0.0/16`, or cloud metadata `169.254.169.254`, the **Post-DNS Anti-SSRF Guard** inspects the resolved IPv4/IPv6 addresses after DNS lookup and drops the connection immediately.

### 3. Calling Authenticated APIs with Zero-Secret Placeholders
1. Suppose an agent runs a script or tool that needs to call an external API with a bearer token or API key. Rather than passing your real credential into the child process's `ENV` (where any script could print or exfiltrate it), MCP COOP provides an opaque **placeholder token** routed through the host **Zero-Secret Gateway**.
2. When the sandboxed process sends an HTTP request to the local gateway, MCP COOP verifies the configured destination host, blocks HTTP/1.1 request smuggling and open redirects, substitutes the real secret from **macOS Keychain** strictly at the host boundary (with **zero MITM Root CA** installed on your Mac), and passes the response through **Output DLP** to scrub any reflected secret patterns.

---

## Complete Reference & Under the Hood

### Local Permissions Tiers (100% KV-Cache Invariant)

Switching permission tiers never mutates the wire tool schemas sent to your LLM, preserving **100% server KV-cache continuity**:

| Permission Mode | Runtime Behavior | Recommended For |
| :--- | :--- | :--- |
| **Request Review** | Prompts for explicit user approval on shell commands and mutating operations. | Production repositories, unfamiliar codebases, and security audits. |
| **Default** | Auto-allows safe read-only commands; escalates risky or mutating commands via static AST + stateless **Decision** classification. | Everyday engineering (recommended baseline). |
| **Auto** | Broadly approves standard build/test commands while still enforcing protected paths, Anti-SSRF, and destructive escalations. | Fast iteration on trusted repositories. |
| **Turbo** | Minimal prompts for high-velocity autonomous runs (paired with Tier 2 Micro-VM gating for untrusted scripts). | Long `/goal` runs inside isolated Git worktrees or APFS clones. |

### Defense-in-Depth Security Invariants

| Security Layer | Threat Mitigated | Concrete Enforcement |
| :--- | :--- | :--- |
| **Protected Paths & Git** | Untrusted repo hooks & symlink escapes (`CVE-2026-48124`) | `realpath`/`lstat` canonicalization (`<= 40` hops); hard write denials on `.git/hooks`, `.git/config`, `.agents`, `.env*`, `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/Library/Keychains`; direct `/usr/bin/git` with zero shell interpolation. |
| **Shell Inspection (`< 1 ms`)** | Shell injection & command obfuscation (`OWASP ASI01/02`) | Single-pass `O(N)` regex-free lexer (quotes, `$'...'` ANSI-C escapes, `$VAR`/`${VAR}`, pipelines, redirects, subshells) + wrapper unwrapping (`env`/`xargs`/`zsh` up to depth **8**) + stateless **Decision** safety classifier. |
| **Tier 1 Seatbelt (SBPL)** | XPC escape, clipboard snooping & privilege escalation (`OWASP ASI05`) | Deny-default `/usr/bin/sandbox-exec` profile with role-scoped RW/RO paths, curated Mach allowlist, explicit denials on **pasteboard**, **LaunchServices**, **AppleEvents**, and **SecurityServer**, plus `POSIX_SPAWN_SETPGROUP` process-group teardown. |
| **Clean Environment** | Secret environment variable leakage | Never forwards parent `ProcessInfo.environment`; strips `DYLD_*`, `LD_*`, `SSH_AUTH_SOCK`, and secret-bearing key patterns (`*_API_KEY`, `*_TOKEN`, `*_SECRET`). |
| **Anti-SSRF Egress Proxy** | Data exfiltration & DNS rebinding (`OWASP ASI02`) | Per-session authenticated `127.0.0.1` HTTP/CONNECT proxy with post-DNS CIDR blocking across loopback, RFC1918, CGNAT, link-local, metadata (`169.254.0.0/16`), and IPv6 transition ranges (NAT64, 6to4, Teredo, IPv4-compatible) with recursive embedded-IPv4 checks. |
| **Zero-Secret Gateway** | Credential theft inside sandbox | Loopback reverse-proxy (`127.0.0.1`) performing Keychain placeholder substitution strictly on the host boundary; blocks redirects and HTTP/1.1 smuggling; audits exfiltration attempts. |
| **Output DLP & FIFO Queue** | Secret leakage in logs & approval fatigue | Linear regex-free secret scrubber redacts credentials across `stdout`/`stderr`, MCP replies, and DOM snapshots. All consent prompts serialize through a deterministic FIFO queue with instant `.deny` unblocking on `Stop` or session close. |

---

<p align="left">
  ← <a href="../04-context-and-telemetry/model-readiness-and-evals.md">Model Readiness Probes & Eval Cases</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="microvm-and-shadow-dry-run.md">Micro-VM & Shadow Dry-Run →</a>
</p>
