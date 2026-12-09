# Hardened Live Browser

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · **02. Agents** · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Giving an AI coding agent unrestricted web access creates one of the most dangerous attack surfaces in modern software engineering — the **OWASP Agentic "Lethal Trifecta"**. A single untrusted web page can hide invisible prompt-injection text to trick an agent into reading local `.env` secrets, probing internal `localhost` admin panels (SSRF), or dropping malicious executables into `~/Downloads`.

**MCP COOP** severs that trifecta completely by confining all web browsing to a dedicated, write-disabled specialist — **Browser** — powered by an ephemeral, non-persistent macOS WebKit sandbox and supervised through the **Live Browser Takeover** window. The **Browser** specialist has zero filesystem write access, zero shell access, and zero MCP access. Its network follows strict **Split-Horizon isolation** (mutually exclusive External Web vs Local Dev Preview), hidden DOM prompt injections are stripped before the agent ever reads a page, downloads are quarantined at `0o600`, and whenever a site requires SSO/2FA login, payment checkout, or a human check, **Browser** pauses cleanly so you can take over live and hand control back.

```mermaid
flowchart LR
    SA4["Browser Specialist\n0 Filesystem · 0 Shell · 0 MCP"] --> Split{"Split-Horizon Policy\n(Full Data Wipe on Switch)"}

    Split -->|"External Web"| Ext["Egress Proxy + Domain Allow/Block\nBlocks localhost & Private IPs"]
    Split -->|"Local Dev Preview"| Loc["Strict localhost:<port> Only\nBlocks All External Hosts"]

    Ext & Loc --> DOM["Isolated Content World\nStrips Hidden Prompt Injections"]
    DOM --> Modal["XL Live Browser Modal\nObserve (Read-Only Shield) ⇄ Takeover (Human Handoff)"]
    Modal --> Audit["Host-Verified Security Audit\n0o600 Quarantine (<= 10 MB)"]
```

> [!IMPORTANT]
> **Zero Automated Anti-Bot Bypass:** MCP COOP never attempts to solve, click through, or bypass CAPTCHAs, anti-bot gates, or SSO/2FA logins automatically. Whenever a protected boundary is reached, **Browser** pauses immediately and hands the live viewport to you.

---

## Real-World User Cases

### 1. Previewing Your Local Dev Server Safely Without Leaking to the Public Web
1. Start your local web server (for example, `localhost:3000`) inside the integrated PTY terminal (`⌘J`), then ask the **Coordinator** to test the signup form and capture screenshots.
2. The **Coordinator** delegates to the **Browser** specialist in **Local Dev Preview (`:3000`)** horizon mode. In this mode, all external internet hosts are blocked so the page cannot exfiltrate local state or call unauthorized third-party trackers.
3. Click the **Live Browser** action in the timeline operations strip to open the XL viewport modal and watch **Browser** navigate, click, and fill fields in real time.
4. Use the footer controls to switch between **Desktop**, **Tablet**, and **Mobile** responsive viewport presets or snap a manual PNG screenshot — saved straight into your session's artifact quarantine.

### 2. Handling SSO Login or Human Verification with Live Takeover
1. The **Browser** specialist navigates to a staging dashboard or documentation portal that presents an **SSO / 2FA sign-in**, payment confirmation, or CAPTCHA challenge.
2. **Browser** pauses immediately and displays a **Human Handoff** banner across the top of the **Live Browser** modal.
3. Toggle the footer switch from **Observe** (where a native read-only shield blocks accidental clicks and scrolls) to **Takeover**.
4. Complete the sign-in or verification directly inside the live viewport, then click **Resume Agent**. MCP COOP clears the handoff state, restores the Observe shield, and signals the active session to continue right where it paused.

### 3. Auditing Blocked Domains, Stripped Injections & Quarantined Downloads
1. Click the **Shield** icon in the Live Browser header bar at any time to open the host-verified **Security Audit Popover**.
2. Review the live ledger of:
   - **Visited origins** and **blocked origins** (including any horizon or domain-policy denials),
   - **Stripped hidden DOM prompt-injection signals** (such as invisible or zero-opacity instruction traps),
   - **Quarantined downloads** stored at `0o600` inside your session's artifact store (never touching `~/Downloads`).
3. Need a clean browser state before switching tasks? Click **Reset Ephemeral Data** inside the audit popover to wipe all website cookies, caches, and storage immediately and reset the viewport to `about:blank`.

---

## Complete Reference & Under the Hood

### Split-Horizon Isolation & Network Policies

| Horizon Mode | Allowed Destinations | Blocked Destinations | Cross-Horizon Protection |
| :--- | :--- | :--- | :--- |
| **External Web** | Public `https://` / `http://` domains authorized by per-project and session egress policies. | All `localhost`, `127.0.0.1`, RFC1918 private IPs, and cloud-metadata ranges (enforced by content rules + proxy). | Switching to Local Dev Preview wipes the entire non-persistent website data store first. |
| **Local Dev Preview (`:PORT`)** | Strictly `127.0.0.1:<port>` and `localhost:<port>`. | All external internet hosts and non-matching local ports. | Switching back to External Web wipes all local cookies, `localStorage`, and session data first. |

### Per-Project Domain & Download Policies (Settings → General)

| Setting | Options & Enforcement |
| :--- | :--- |
| **Allowed Domains** | Explicit whitelist of external domains the **Browser** specialist may visit without prompting. |
| **Blocked Domains** | Explicit deny list — **always takes priority** over allowed domains and session rules. |
| **Download Policy** | **`Deny All`** (default for untrusted projects) · **`Quarantine with Approval`** (default for trusted projects; prompts before saving) · **`Quarantine Auto`** (saves directly to `0o600` session quarantine). |
| **Download Size & Path Cap** | All approved downloads are capped at **`10 MB`** and written strictly as non-executable `0o600` session artifacts — never to `~/Downloads`. |
| **URL Scheme Lockdown** | Permits strictly `https://`, `http://`, and `about:blank`. Hard-blocks `file://`, `javascript:`, `data:`, `ssh://`, `vscode://`, `mailto:`, and custom app schemes. |
| **File-Chooser Isolation** | Web file-upload inputs resolve strictly from explicitly staged session upload files without ever opening macOS Finder. |

### Hardened Viewport, Sanitization & Header/Footer Controls

| Contour | Concrete Behavior & Guarantees |
| :--- | :--- |
| **Ephemeral & Hardware Lockdown** | Non-persistent website data store, Web Inspector disabled, auto-popups disabled, camera and microphone capture unconditionally denied, element fullscreen disabled, and blocking JS `alert`/`confirm`/`prompt` dialogs safely dismissed. |
| **Isolated DOM Sanitization** | Accessibility `[ref=N]` snapshots and `click`/`fill`/`select`/`scroll` actions run in an isolated script world invisible to page JS, stripping hidden, zero-opacity, and `aria-hidden` nodes, logging every incident to the security audit ledger, and wrapping output as untrusted web content. |
| **Host-Verified Facts & Telemetry** | Every browser tool call appends tamper-proof host facts (`visitedOrigins`, `blockedOrigins`, `currentURL`, `horizonMode`, quarantined downloads, latest screenshot, and injection signals) alongside live header telemetry (TLS indicator, horizon badge, HTTP status code, and page load duration). |
| **Observe vs Takeover Shield** | **Observe** blocks all user pointer and scroll input over the web viewport while preserving live visual updates. **Takeover** unlocks direct interaction, responsive **Desktop / Tablet / Mobile** presets, screenshot capture, external browser open (validated `http`/`https` only), and **Resume Agent**. |
| **Non-Bypassable Manual Navigation** | Typing a URL into the Live Browser address bar passes through the exact same Split-Horizon wipe and egress domain authorization pipeline as the **Browser** specialist. |

---

<p align="left">
  ← <a href="pipeline-and-subagents.md">Pipeline, Roles & Workflows</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../03-harness-and-mcp/harness-control-deck.md">Harness Control Deck →</a>
</p>
