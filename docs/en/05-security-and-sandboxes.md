# 05 · Zero-Trust Security & Multi-Tier Sandboxes (`EngineSandbox`)

<p align="left">
  <strong>🇺🇸 English</strong> · <a href="../ru/05-security-and-sandboxes.md">🇷🇺 Русский</a>
</p>

> **Presentation Deck:** [Overview](../../README.md) · [1. Workspace & UI](01-workspace-and-ui.md) · [2. AI Workflows & Squad](02-ai-workflows-and-squad.md) · [3. Harness & MCP](03-harness-and-mcp.md) · [4. Context & Caching](04-context-caching-and-telemetry.md) · **5. Zero-Trust Security** · [6. Architecture & Tests](06-architecture-and-testing.md)

---

> [!IMPORTANT]
> **Problem → Solution:** Giving autonomous agents filesystem writes, shell execution, and web browsing creates the **OWASP Agentic "Lethal Trifecta"** — Indirect Prompt Injection (`ASI01`), Tool Misuse / Local SSRF (`ASI02`), Privilege Escalation (`ASI05`), and repository trust handoff (`CVE-2026-48124`). **`EngineSandbox`** isolates every process, network socket, file path, persistence artifact (`0o600`), and DOM tree behind kernel- and hypervisor-enforced boundaries, routing user approvals through a **FIFO escalation queue in `ModalRouter`**.

---

## 🛡️ `EngineSandbox` Defense-in-Depth Architecture

```mermaid
flowchart TD
    Req["Agent Tool / Shell Command / Web Action"] --> Trust["Boundary/ — Workspace Trust Gate & PathCanonicalizer (realpath + lstat)"]
    Trust --> Gate["ShellInspection/ + Stateless [DEC] Safety Classifier + ModalRouter FIFO Queue"]

    Gate -->|"Native macOS SDKs (swift, xcodebuild, git)"| T1["Seatbelt/ — Tier 1 SBPL (Mach Allowlist, Credential Denials & Clean Env)"]
    Gate -->|"Untrusted Scripts (python, node/npx, pip, sh)"| T2["MicroVM/ — Tier 2 Virtualization.framework Linux Micro-VM (RO VirtioFS + Warm Pool)"]
    Gate -->|"Risky Mutations"| CoW["Boundary/ — APFS clonefile Shadow Dry-Run → Inspect Diff / Apply / Discard"]
    Gate -->|"[SA-4] Browser"| Web["BrowserSandbox/ — @MainActor HardenedWebViewSessionController (0o600 Quarantine)"]

    T1 & T2 & Web --> Proxy["NetworkGuard/ — Loopback Egress Proxy (127.0.0.1 + PrivateIPRangeGuard Anti-SSRF)"]
    Web & Gate --> Pers["Persistence/ — Crash-Safe JSONL & Blobs with Strict 0o600 Enforcement"]
```

---

## 🔒 Seven `EngineSandbox` Subsystems & Escalation Queue

| Subsystem / Contour | Threat Mitigated | Concrete Enforcement |
| :--- | :--- | :--- |
| **`EngineSandbox/Boundary`** | Untrusted repo hooks, symlink escapes & destructive mutations (`CVE-2026-48124`) | `PathCanonicalizer` (`realpath` + `lstat`) + `ProtectedPathPolicy` block writes to `.git/hooks`, `.git/config`, `.agents`, `.env*`, and deny `~/.ssh`, `~/.aws`, `~/.gnupg`, `~/.kube`, `~/Library/Keychains`. `APFS clonefile` Shadow Dry-Run previews `+N / ~M / -K` before atomic apply. |
| **`EngineSandbox/Seatbelt`** | Host XPC escape, clipboard snooping & secret env leakage (`OWASP ASI05`) | Deny-default SBPL profiles replace global `(allow mach-lookup)` with a curated allowlist and explicit denials on `pasteboard`, `launchservicesd`, `appleevents`, and `SecurityServer`, paired with `CleanEnvironmentBuilder` stripping (`SSH_AUTH_SOCK`, `*_API_KEY`). |
| **`EngineSandbox/MicroVM`** | Untrusted polyglot interpreters & package postinstall scripts (`OWASP ASI05`) | On-demand `SHA-256`-verified guest image (`0 MB` app bundle bloat) booted via `Virtualization.framework` with `readOnly = true` `VirtioFS`, ephemeral `OverlayFS`, `VirtioSocket`, and a warm single-instance standby pool (`< 10 ms` dispatch). |
| **`EngineSandbox/ShellInspection`** | Shell injection & unsafe command chains (`OWASP ASI01/02`) | 4-tier `Local Permissions` (`Request Review`, `Default`, `Auto`, `Turbo`) keep wire tool schemas 100% invariant (preserving KV-cache), combining `< 1 ms` `ShellCommandRiskAnalyzer` + context-free `[DEC]` `StatelessCommandSafetyClassifier`. |
| **`EngineSandbox/NetworkGuard`** | Data exfiltration & DNS Rebinding (`OWASP ASI02`) | Authenticated `127.0.0.1` `SandboxEgressProxyService` + `PrivateIPRangeGuard` blocking RFC1918, loopback, and cloud-metadata IPs (`169.254.0.0/16`) with per-project domain allowlists. |
| **`EngineSandbox/BrowserSandbox`** | Hidden DOM prompt injection, drive-by downloads & localhost SSRF | `@MainActor` `HardenedWebViewSessionController` with `WKWebsiteDataStore.nonPersistent()`, mutually exclusive **External Web Shield** vs **Local Preview `:PORT`**, isolated `WKContentWorld` DOM sanitizer, `0o600` quarantine (`<= 10 MB`), and host-verified `<browser_host_facts>`. |
| **`EngineSandbox/Persistence` & `ModalRouter` FIFO** | Sensitive log/artifact tampering & overlapping approval prompts | Enforces `0o700` session/artifact directories and `0o600` non-executable files (`JSONL`, blobs, quarantined artifacts). Security escalations (Trust Gate, Protected Path, Command Approval, Browser Takeover) enqueue into a **deterministic FIFO queue in `ModalRouter`**. |

---

<p align="left">
  ← <a href="04-context-caching-and-telemetry.md">04. Context, Caching & Telemetry</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="06-architecture-and-testing.md">06. Modular Architecture & Verification →</a>
</p>
