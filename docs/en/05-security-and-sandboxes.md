# 05 · Zero-Trust Security & Multi-Tier Sandboxes

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/05-security-and-sandboxes.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · **5. Zero-Trust Security** · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Giving autonomous agents filesystem writes, shell execution, and web browsing creates the **OWASP Agentic "Lethal Trifecta"** — Indirect Prompt Injection (`ASI01`), Tool Misuse / Local SSRF (`ASI02`), Privilege Escalation (`ASI05`), and repository trust handoff (`CVE-2026-48124`). **Agentic Factory** isolates every process, network socket, file path, and DOM tree behind kernel- and hypervisor-enforced boundaries.

---

## 🛡️ Defense-in-Depth Execution Architecture

```mermaid
flowchart TD
    Req["Agent Tool / Shell Command / Web Action"] --> Trust["Workspace Trust Gate & PathCanonicalizer (realpath + lstat)"]
    Trust --> Gate["4-Tier Local Permissions + Sub-1ms Shell AST + Stateless [DEC] Safety Classifier"]

    Gate -->|"Native macOS SDKs (swift, xcodebuild, git)"| T1["Tier 1 · Seatbelt SBPL (Mach Allowlist, Credential Denials & Clean Env)"]
    Gate -->|"Untrusted Scripts (python, node/npx, pip, sh)"| T2["Tier 2 · Virtualization.framework Linux Micro-VM (RO VirtioFS + Warm Pool)"]
    Gate -->|"Risky Mutations"| CoW["APFS clonefile Shadow Dry-Run → Inspect Diff / Apply / Discard"]
    Gate -->|"[SA-4] Browser"| Web["Hardened Ephemeral WKWebView (Isolated ContentWorld & 0o600 Quarantine)"]

    T1 & T2 & Web --> Proxy["Loopback Egress Proxy (127.0.0.1 + PrivateIPRangeGuard Anti-SSRF)"]
```

---

## 🔒 Six Security Layers

| Security Contour | Threat Mitigated | Concrete Enforcement |
| :--- | :--- | :--- |
| **1. Workspace Trust Gate & Protected Paths** | Untrusted repo supply-chain hooks & `CVE-2026-48124` | New repositories open with `isTrusted = false` (skipping local `.mcp.json`, `hooks.json`, `AGENTS.md`/`SKILL.md` until approved). `PathCanonicalizer` + `ProtectedPathPolicy` block writes to `.git/hooks`, `.git/config`, `.agents`, `.env*`, and deny read/write to `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/Library/Keychains`. External hooks require `SHA-256` digest approval. |
| **2. Tier 1 `Seatbelt` Hardening (`sandbox-exec`)** | Host XPC escape, clipboard snooping & secret env leakage (`OWASP ASI05`) | Deny-default SBPL profiles replace global `(allow mach-lookup)` with a curated allowlist and explicit denials on `pasteboard`, `launchservicesd`, `appleevents`, and `SecurityServer`, paired with sterile `CleanEnvironmentBuilder` env stripping (`SSH_AUTH_SOCK`, `*_API_KEY`). |
| **3. Tier 2 Apple Silicon `Linux Micro-VM` Pool** | Untrusted polyglot interpreters & package postinstall scripts (`OWASP ASI05`) | On-demand `SHA-256`-verified guest image (`0 MB` app bundle bloat) booted via `Virtualization.framework` with `readOnly = true` `VirtioFS`, ephemeral `OverlayFS`, `VirtioSocket`, and a warm single-instance standby pool (`< 10 ms` command dispatch). |
| **4. Speculative `APFS CoW` Shadow Dry-Run** | Destructive or unintended multi-file workspace mutations | Executes risky commands inside instant zero-copy `Darwin.clonefile` shadow clones, presenting `+N created, ~M modified, -K deleted` in a review banner (`Inspect Diff` in `STTextView`, `Discard`, or atomic `Apply Changes`). |
| **5. 4-Tier `Local Permissions` & Anti-SSRF Proxy** | Shell injection, data exfiltration & DNS Rebinding (`OWASP ASI01/02`) | Modes (`Request Review`, `Default`, `Auto`, `Turbo`) keep wire tool schemas 100% invariant (preserving KV-cache), combining `< 1 ms` `ShellCommandRiskAnalyzer` + context-free `[DEC]` `StatelessCommandSafetyClassifier` (`0` chat history) + authenticated `127.0.0.1` `SandboxEgressProxyService` blocking RFC1918/loopback/cloud-metadata IPs (`169.254.0.0/16`) with per-project domain allowlists. |
| **6. Hardened `Split-Horizon` `[SA-4] Browser`** | Hidden DOM prompt injection, drive-by downloads & localhost SSRF | Dedicated `[SA-4] Browser` subagent (`filesystemWriteAllowed = false`, `mcpAccessPolicy = "none"`), `WKWebsiteDataStore.nonPersistent()`, mutually exclusive **External Web Shield** vs **Local Preview `:PORT`**, isolated `WKContentWorld` DOM sanitizer, `0o600` artifact quarantine (`<= 10 MB`), host-verified `<browser_host_facts>`, and human takeover pause on SSO/2FA/payment/CAPTCHA gates. |

---

<p align="left">
  ← <a href="04-context-caching-and-telemetry.md">04. Context, Caching & Telemetry</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="06-architecture-and-testing.md">06. Clean Architecture & Verification →</a>
</p>
