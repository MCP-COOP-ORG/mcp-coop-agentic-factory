# Keyboard Shortcuts, Cheat-Sheet & FAQ

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · **06. Settings** · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

MCP COOP is designed to feel effortless under your fingers on macOS 26. Global window commands, sidebar navigation, bottom-dock switching, and inline composer triggers follow familiar macOS conventions so you can search sessions, toggle the terminal, paste screenshots, or invoke slash workflows without lifting your hands from the keyboard.

This page collects every keyboard shortcut, a quick daily-workflow cheat-sheet, and direct answers to the most common questions and troubleshooting scenarios.

---

## Complete Keyboard Shortcuts

| Shortcut | Scope | Action |
| :---: | :--- | :--- |
| **`⌘,`** | Global | Open **Unified Settings** |
| **`⌘S`** | Global | Toggle the **Leading Navigation Sidebar** (`Projects` / `Conversations`) |
| **`⌘F`** | Global | Focus **Catalog Search** in the leading sidebar (filters at 3+ characters and auto-expands matching projects & archives) |
| **`⌘N`** | Global | Create a **New Session** in the active project or Scratch conversations list |
| **`⌘⇧N`** | Global | Create a **New Project / Workspace** |
| **`⌥⌘P`** | Navigation | **Pin / Unpin** the selected session |
| **`⌥⌘A`** | Navigation | **Archive** the selected session (automatically switches to the next active session) |
| **`⌘J`** | Center Bottom | Toggle the bottom dock between **Prompt Composer** and the built-in **PTY Terminal** |
| **`⌘V`** | Prompt Composer | Paste text or up to **3 clipboard images** directly as multimodal attachments |
| **`/`** | Prompt Composer | Open the floating **Slash Command Palette** (`/plan`, `/grill-me`, `/goal`, `/compact`, `/learn`, and AAIF skills) |
| **`@`** | Prompt Composer | Open the floating **7-Contour `@`-Mention Palette** (`FILE`/`DIR`, `SYM`, `CTX`, `GIT`, `AGENT`, `ART`, `MCP`) |
| **`⌘Q`** | Global | Graceful shutdown (cleanly terminates active Micro-VMs, Seatbelt sandboxes, PTY shells, MCP pools, and browser sessions within 4 seconds) |

---

## Daily Workflow Cheat-Sheet

| Goal | Fastest Path |
| :--- | :--- |
| **Clarify a vague task before editing code** | Type `/grill-me <topic>` → answer 1-question interactive cards → run `/plan` → click **Proceed**. |
| **Queue follow-up prompts while an agent works** | Keep typing in the composer while streaming → click **Queue** → use inline `Edit`, `Remove`, or `Run now` on queued bubbles. |
| **Rewind a bad turn safely** | Click **Undo** in the user bubble's footer → leave *Revert file changes* unchecked to edit only the prompt, or check it to rewind files too. |
| **Attach exact code without burning tokens** | Type `@` → pick `[SYM]` (Swift symbol `#L` range), `[CTX]` (Context Graph node), or `@git:diff`. |
| **Test a risky command safely** | Let **APFS Shadow Dry-Run** run in an instant clone → inspect command output and `+N / ~M / -K` diff → click **Apply** or **Discard**. |
| **Stop or dismiss a specialist** | Open **Orchestration Deck → Pipeline** → hover the specialist node and click **Stop** or **Dismiss** (or stop the **Coordinator** for a cascade stop). |
| **Save a team convention permanently** | Run `/learn` → review the proposed rule or skill in the bottom overlay → choose **Local** or **Global** and confirm. |
| **Inspect cost, cache hits & rate limits** | Open **Orchestration Deck → Telemetry** → click any model ring card to filter analytics, or click its details icon to view `RPM`/`TPM`/`RPD` bars and **Reset RPD**. |

---

## Frequently Asked Questions & Troubleshooting

### Why is **Prefer Micro-VM** disabled in Settings → General?
Tier-2 Linux Micro-VM execution is **fail-closed** and requires the SHA-256-verified guest image to be downloaded first (keeping the base macOS `.app` lightweight). Open **`⌘,` → General → Micro-VM Guest Image** and click **Download Image**. Once the status shows **Ready**, **Prefer Micro-VM** unlocks automatically. *(Apple Silicon macOS 26.0+ is required for `Virtualization.framework` Micro-VMs.)*

### Why does Telemetry show `—` for Cost or Context Window on a model?
MCP COOP never fabricates pricing or quota numbers. If a model shows `—`, open **`⌘,` → Models**, edit that model, and fill in its **Model Metadata** (`Context Window`, `RPM`, `TPM`, `RPD`, and `$/1M` rates). As soon as you save, the Telemetry Observatory updates immediately.

### Why did my local `.agents/` hooks or `.mcp.json` servers not run automatically?
For Zero-Trust protection against untrusted repositories, local workspace hooks, local `.mcp.json` servers, and loopback HTTP MCP endpoints are gated behind the **Trusted Repository** flag. Open **`⌘,` → [Your Project]** and enable **Trusted Repository** only for codebases you trust. External hook scripts also require explicit **SHA-256 trust confirmation**.

### Why did the Browser specialist pause and ask me to take over?
When the isolated browser encounters an SSO/2FA login, payment checkout, or CAPTCHA/anti-bot check, MCP COOP strictly refuses to automate or bypass it. Open the **Browser Takeover** modal, switch to **Takeover**, complete the step yourself, and click **Resume Agent** to return to **Observe** mode.

### Why can't an agent write directly to `.git/hooks`, `.env`, or `.agents/`?
MCP COOP enforces a hard **Protected Path Policy** at the filesystem and sandbox boundary to stop prompt-injection attacks from hijacking Git hooks, leaking secrets, or tampering with your agent instructions. To update rules or skills safely, use **`/learn`**, which lets you review and confirm every write from the host UI.

### Why does Catalog Search (`⌘F`) not filter after typing 1 or 2 letters?
Sidebar search intentionally activates at **3 or more characters** so short prefixes do not abruptly collapse or expand your entire project tree while you are still typing. At 3+ characters, matching projects and archived groups expand automatically.

### Where are my API keys, session logs, and downloaded files stored?
- **API keys & OAuth tokens:** Stored exclusively in **macOS Keychain** (`com.mcp-coop.agentic-factory.vault`), never in JSON files.
- **Sessions, telemetry & audit logs:** Stored locally under `~/.mcp-coop/` with `0o700` directory and `0o600` file permissions.
- **Browser downloads:** Never saved to `~/Downloads`; approved downloads (`<= 10 MB`) are isolated in `~/.mcp-coop/sessions/<UUID>/artifacts/` (`0o600`) and visible in the right sidebar's **Artifacts** tab.

---

<p align="left">
  ← <a href="unified-settings.md">Unified Settings Reference</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../07-developers/architecture-and-building.md">Architecture, Building & Verification →</a>
</p>
