# Unified Settings Reference

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context, Telemetry & Evals](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · **06. Settings** · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

In many AI tools, preferences are scattered across environment variables, hidden dotfiles, per-project JSON configs, and modal popups. **MCP COOP's Unified Settings** (`⌘,`) gathers every global and per-project control into one spacious, two-column macOS window — organized into eight clear sections: **General**, **Appearance**, **Shortcuts**, **Models**, **Connectors**, **Conversations**, **Eval Cases**, and **Project Settings** (one entry per registered project).

Every change saves atomically off the main UI thread so the workbench never freezes, and sensitive credentials (LLM API keys, MCP OAuth 2.1 tokens, and Zero-Secret service keys) are stored exclusively in **macOS Keychain** — never written to plaintext JSON or rendered back in plain text in the interface.

```mermaid
flowchart LR
    Modal["Unified Settings (⌘,)"]
    Modal --> S1["General\nEngineering Mode · Context Graph · Rate Limits · Sandbox & Micro-VM · Quotas · Network & Browser"]
    Modal --> S2["Appearance\nTheme (System/Light/Warm Graphite) · Language (EN/RU) · External IDE"]
    Modal --> S3["Shortcuts\n40 Global Commands · ANSI Key Recorder · Up to 3 Chords · Conflict Detection"]
    Modal --> S4["Models\nProviders · Keychain Keys · Readiness Probes · RPM/TPM/RPD Quotas · $/1M Rates"]
    Modal --> S5["Connectors\nCurated Presets · Custom Stdio / Streamable HTTP · OAuth 2.1 & Multi-Key Env"]
    Modal --> S6["Conversations\nAuto-Clean Empty Scratch Sessions"]
    Modal --> S7["Eval Cases\nLocal Golden Dataset · Filter, Inspect, Delete & Export"]
    Modal --> S8["Project Settings (per Project)\nTrusted Repository · Max Delegation Depth · Allowed Outbound Domains"]
```

---

## Real-World User Cases

### 1. Configuring & Verifying a New Model with Quotas & Pricing
1. Press **`⌘,`** and open **Models** in the left sidebar.
2. Expand a provider group (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`, or custom OpenAI-compatible endpoint) and click **Add Model** (or edit an existing one inline).
3. Paste your API key (saved straight to macOS Keychain) and expand **Model Metadata** to enter the model's **Context Window**, **`RPM`**, **`TPM`**, **`RPD`**, and **`$/1M`** input/output/cached token rates.
4. Click **Save**. MCP COOP runs a fast role-specific **Model Readiness Probe** (with a soft-gate review so offline local models can still be saved via **Apply Anyway**) and publishes the new quota baselines to the **Telemetry Observatory**.

### 2. Preparing Your Mac for Tier-2 Linux Micro-VM Execution
1. Open **`⌘,` → General** and scroll to the **Micro-VM Guest Image** card.
2. Click **Download Image** to fetch the SHA-256-verified Linux kernel and OCI container image on demand. Once the status turns **Ready**, the **Prefer Micro-VM** routing policy automatically unlocks in the **Sandbox Policy** card above.
3. Tune the **Sandbox Resource Quotas** steppers (`vCPU`, `RAM`, `Command Timeout`, `Max Output`, and `Max Concurrent Sandboxes`) to match your machine's hardware and workload.

### 3. Hardening a Repository's Perimeter & Delegation Depth
1. Click a project name under the Projects list in the Settings sidebar (or choose **Project Settings** from a project's menu in the main left sidebar).
2. Review the **Trusted Repository** toggle — keep it **Off** for unfamiliar third-party repos so local workspace hooks, `.mcp.json` servers, and automatic browser downloads stay locked down.
3. Adjust **Max Delegation Depth** (default **`1`**) if you want hired specialists in this repository to be able to delegate sub-tasks further down the agent tree.
4. Add approved domains under **Allowed Network Domains** (for example `registry.npmjs.org` or `api.github.com`), then jump to **General → Network & Browser Policy** to set the **Browser** download policy (`Deny All`, `Quarantine with Approval`, or `Quarantine Auto`) and explicit browser allowed/blocked domain lists.

---

## Complete Settings Reference

### 1. General (Runtime, Sandbox, Micro-VM, Quotas, Network & Browser)

| Card / Control | Options & Behavior |
| :--- | :--- |
| **Engineering Mode** | **`Loop`** (low-latency single-stream execution) vs **`Graph`** (isolated **Thinking** planning, stateless **Decision** arbitration, and **Execution** branch). |
| **Context Graph Mode** | **`Enabled`** (default: 12-contour architectural graph & progressive retrieval) vs **`Disabled`** (A/B comparison mode). |
| **API Rate-Limit Mode** | **`Unlimited`** (respects explicit per-model quotas if configured) vs **`Rate-Limited`** (60s sliding `RPM`/`TPM` pacing, `8,000`-token observation compaction, and automatic `429` model rotation). |
| **Sandbox Routing Policy** | **`Auto Hybrid`** (Seatbelt for native macOS tools, Micro-VM for untrusted scripts) · **`Seatbelt Only`** · **`Prefer Micro-VM`** (requires downloaded Micro-VM image; fail-closed). |
| **Micro-VM Guest Image** | Shows OCI image readiness, digest, and disk size; 1-click **Download** or **Delete** with SHA-256 verification. |
| **Sandbox Resource Quotas** | Steppers for **CPU** (`1 vCPU` step), **Memory** (`256 MB` step), **Command Timeout** (`10s` step), **Max Output Size** (`64 KB` step), and **Max Concurrent Sandboxes** (`1` step). |
| **Allowed Egress Domains** | View and revoke active project egress domains approved for the loopback Anti-SSRF proxy. |
| **Zero-Secret Bindings** | Read-only status list of host-boundary services showing allowed host and `Configured` / `Missing` Keychain badge (never reveals secret values). |
| **Browser Policy** | **Download Policy** (`Deny All` / `Quarantine with Approval` / `Quarantine Auto`), **Allowed Browser Domains**, and **Blocked Browser Domains** (blocked domains take precedence). |

### 2. Appearance

| Control | Options & Behavior |
| :--- | :--- |
| **Theme** | **`System`** (tracks macOS appearance live via KVO), **`Light`** (`#FAF9F6`), or **`Warm Graphite`** (`#191919`) across all 24 semantic palette slots. |
| **Language** | **`English`** or **`Russian`** — switches the entire app interface immediately without restarting. |
| **External IDE** | Popover listing auto-detected macOS editors (*Xcode, Cursor, VS Code, Windsurf, Zed, Antigravity*), **Refresh Installed IDEs**, **Choose Custom App…**, or **None**. Used by one-click "Open in IDE" actions in the Changes inspector. |

### 3. Shortcuts

| Control | Options & Behavior |
| :--- | :--- |
| **Search & Categories** | Instant filter by command title or keycap across 5 categories (`Navigation`, `Window & Tabs`, `Agent & Prompt`, `Code & Terminal`, `Tools` — 40 global commands). |
| **ANSI Keycap Recorder** | Click any pill to replace a shortcut or **`+`** to bind up to **3 chords** per command; captures physical ANSI key codes so shortcuts work identically across EN/RU keyboard layouts. |
| **Safety & Reset** | Live warning badge on duplicate bindings, automatic protection against reserved macOS system shortcuts, plus per-command **Reset** and global **Reset All**. See the [Keyboard Shortcuts Reference](keyboard-shortcuts-and-faq.md) for the full table. |

### 4. Models

| Control | Options & Behavior |
| :--- | :--- |
| **Provider Catalog** | Accordion grouped by provider (`OpenRouter`, `OpenAI`, `Anthropic`, `Google Gemini`, `DeepSeek`, custom endpoints) with inline add/edit/delete forms. |
| **API Key Storage** | Stored exclusively in **macOS Keychain**; never persisted to `models.json`. |
| **Model Readiness Probes** | Automatically runs role-specific capability checks (`Thinking` / `Decision` / `Execution`) when saving a new or significantly modified model, with soft-gate approval (`Apply Model`, `Apply Anyway`, `Retry`, `Cancel`) and persisted passport badges. |
| **Model Metadata** | Optional per-model **Context Window**, **`RPM`**, **`TPM`**, **`RPD`** (with automatic `00:00 UTC` reset), and **`$/1M`** pricing. Unconfigured fields display an honest `—` in Telemetry. |

### 5. Connectors (MCP Servers)

| Control | Options & Behavior |
| :--- | :--- |
| **Curated Presets** | One-click setup templates for `GitHub`, `Linear`, `Slack`, `Postgres`, `Sentry`, `Google Drive`, and `Filesystem`. |
| **Custom Servers** | Add `Stdio` (sandboxed subprocess with multi-key Keychain env vars) or `Streamable HTTP` (remote URL with optional `OAuth 2.1 + PKCE`) servers. |
| **Health & Reset** | Live status indicator, **Connect / Reconnect**, **Reset OAuth Session**, and **Remove** actions. |

### 6. Conversations

| Control | Options & Behavior |
| :--- | :--- |
| **Auto-Clean Empty Scratch Sessions** | Automatically removes unused empty Scratch chats on cleanup so your Conversations list stays clutter-free. |

### 7. Eval Cases (Golden Dataset)

| Control | Options & Behavior |
| :--- | :--- |
| **Captured Cases List** | Browse secret-redacted local regression cases captured automatically from `Undo`, `Foreman Loop`, `Tool Schema Error`, or manually flagged in **Diagnostics → Logs**. |
| **Manage & Export** | Inspect case details, remove unwanted entries, export your Golden Dataset for headless `make eval`, or run **Quick A/B Check** and **Set as Baseline** (`~/.mcp-coop/evals/<project-hash>/baseline.json`, synced live with the Telemetry Observatory). |

### 8. Project Settings (Per Registered Project)

| Control | Options & Behavior |
| :--- | :--- |
| **Trusted Repository** | Default **`Off`** for newly added projects. Enabling unlocks local `.agents/` rules/skills, `.mcp.json`, and local `hooks.json` (still subject to SHA-256 hook verification). |
| **Max Delegation Depth** | Controls how deeply hired specialists can delegate sub-tasks within this project (default **`1`**). |
| **Allowed Network Domains** | Per-project domain allowlist for the Anti-SSRF egress proxy (e.g., package registries or internal APIs). |
| **Context Drift Routine (Opt-In)** | Default **`Off`**. When enabled with a configurable `ContinuousClock` cooldown (`60s` / `300s` / `900s`), runs a `0`-token background `.context/` drift check (`max 1` concurrent routine), automatically pauses while a user turn is active, and surfaces a quiet status badge in the Telemetry Observatory. |

---

<p align="left">
  ← <a href="../05-security-and-sandboxes/audit-and-storage.md">Audit & Local Storage</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="keyboard-shortcuts-and-faq.md">Keyboard Shortcuts & FAQ →</a>
</p>
