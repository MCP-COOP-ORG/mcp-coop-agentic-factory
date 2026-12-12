# Keyboard Shortcuts, Cheat-Sheet & FAQ

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · **06. Settings** · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

MCP COOP is built for keyboard-first engineering on macOS 26. All **40 customizable global commands** follow Apple Human Interface Guidelines and modern developer IDE muscle memory — with zero conflicts against macOS system shortcuts, Services, `NSTextView` Emacs navigation, or `SwiftTerm` POSIX control keys.

Every shortcut can be inspected, searched, remapped, or extended directly inside **`⌘,` → Shortcuts**.

---

## Customizing Shortcuts (`⌘,` → Shortcuts)

Open **Unified Settings (`⌘,`) → Shortcuts** to tailor MCP COOP to your personal workflow:

- **Click-to-Record (Layout-Independent):** Click any keycap pill or **`+`** button and press your desired combination. Recording captures physical ANSI key codes, so shortcuts work identically on English and Russian keyboard layouts.
- **Up to 3 Shortcuts per Command:** Keep a primary binding (shown in the macOS menu bar) plus up to two secondary aliases for the same command.
- **Live Conflict & System Protection:** Duplicate bindings across commands display an instant warning badge, while protected macOS system shortcuts (`⌘Q`, `⌘H`, `⌘M`, `⌘C/V/X/A/Z`, `⌘Space`, `⌃⌘F`, `⌃⌘Q`, `⌥⌘D`, `⌥⌘M`, `⇧⌘3/4/5`) are safely blocked from accidental override.
- **Search & Instant Reset:** Filter commands by name or keycap (`⌘N`, `⇧`, `tab`), remove individual bindings, reset a single command, or click **Reset All** to restore defaults. All changes persist automatically to your local profile.

---

## Customizable Keyboard Shortcuts (40 Commands)

### Navigation & Sessions

| Shortcut | Command | Action |
| :---: | :--- | :--- |
| **`⌘N`** | **New Conversation** | Focus the `Conversations` tab, switch to `Chat`, and start a new chat draft |
| **`⇧⌘N`** | **New Project** | Open the folder picker to register a new local project workspace |
| **`⌘F`** | **Search Projects & Conversations** | Open the left sidebar and focus catalog search (filters at 3+ characters) |
| **`⌥⌘↑`** | **Previous Conversation** | Select the previous active conversation in the sidebar list |
| **`⌥⌘↓`** | **Next Conversation** | Select the next active conversation in the sidebar list |
| **`⌥⌘P`** | **Pin / Unpin Conversation** | Pin or unpin the active conversation at the top of its list |
| **`⌥⌘A`** | **Archive / Unarchive Conversation** | Archive the active conversation (auto-switches to the next active session) |
| **`⌥⇧⌘A`** | **Show / Hide Archived** | Toggle visibility of archived conversations in the catalog |
| **`⇧⌘E`** | **Switch Left Sidebar Tab** | Open the left sidebar and switch between `Projects` and `Conversations` |

### Window, Layout & Tabs

| Shortcut | Command | Action |
| :---: | :--- | :--- |
| **`⌘,`** | **Open Settings** | Open the **Unified Settings** modal |
| **`⇧⌘,`** | **Active Project Settings** | Jump straight to **Project Settings** for the active repository |
| **`⌘B`** | **Toggle Left Sidebar** | Show or hide the leading sidebar (`Projects` / `Conversations`) |
| **`⌥⌘B`** | **Toggle Right Inspector** | Show or hide the trailing inspector (`Changes` / `Artifacts` / `Logs`) |
| **`⌥⌘S`** | **Swap Sidebars** | Swap the left and right sidebar positions |
| **`⌘J`** | **Toggle Prompt / Terminal** | Flip the bottom dock between **Prompt Composer** and built-in **PTY Terminal** |
| **`⌘1`** | **Chat Tab** | Switch the main workspace to **Chat** |
| **`⌘2`** | **Pipeline Tab** | Switch the main workspace to **Pipeline Mission Control** |
| **`⌘3`** | **Harness Tab** | Switch the main workspace to **Harness Control Deck** |
| **`⌘4`** | **Context Graph Tab** | Switch the main workspace to **Context Graph** |
| **`⌘5`** | **Telemetry Tab** | Switch the main workspace to **Telemetry Observatory** |
| **`⌥⌘1`** | **Inspector: Changes** | Open the right inspector on the **Changes (Git)** tab |
| **`⌥⌘2`** | **Inspector: Artifacts** | Open the right inspector on the **Artifacts** tab |
| **`⌥⌘3`** | **Inspector: Logs** | Open the right inspector on the **Logs & Security Audit** tab |

### Agent & Prompt Composer

| Shortcut | Command | Action |
| :---: | :--- | :--- |
| **`⌘L`** | **Focus Prompt Input** | Switch the bottom dock to Prompt and focus the text editor without leaving your current main tab |
| **`⌘.`** | **Stop Agent Generation** | Safely cancel the active agent turn without interfering with `Esc` in popovers or autocomplete |
| **`⇧⌘.`** | **Cascade Stop All Agents** | Emergency-stop the Coordinator and all active hired subagents |
| **`⌘U`** | **Attach Files** | Open the file picker to attach files as prompt context |
| **`⌃⌘M`** | **Toggle Voice Input** | Start or stop speech-to-text dictation in the prompt composer |
| **`⇧⌘M`** | **Cycle Permission Mode** | Cycle local agent permission mode (`Safe` / `Plan` / `Auto`, skipping `Turbo` if Micro-VM is not ready) |
| **`⌥⌘R`** | **Toggle Race Mode** | Toggle speculative multi-candidate execution (`Race 2x`) in project workspaces |

### Code, Git & Terminal

| Shortcut | Command | Action |
| :---: | :--- | :--- |
| **`⌘D`** | **Open Diff Viewer** | Open the multi-file **Diff Viewer** for the active session's uncommitted changes |
| **`⇧⌘G`** | **Open Git Commit Dialog** | Open **Inspector → Changes** and focus the quick commit popover |
| **`⌘K`** | **Clear Terminal Buffer** | Clear the built-in PTY terminal scrollback buffer when the terminal tab is active |
| **`⇧⌘O`** | **Open in External IDE** | Open the active project or session directory in your configured external IDE |

### Tools, Context Graph & Appearance

| Shortcut | Command | Action |
| :---: | :--- | :--- |
| **`⌘R`** | **Refresh Active Panel** | Context-aware non-destructive refresh (Git changes, Context Graph, MCP connectors, or Live Browser reload) |
| **`⇧⌘B`** | **Open Live Browser** | Open the interactive **Browser Takeover** modal for the active session |
| **`⌘=`** | **Context Graph: Zoom In** | Zoom into the Context Graph canvas |
| **`⌘-`** | **Context Graph: Zoom Out** | Zoom out of the Context Graph canvas |
| **`⌘0`** | **Context Graph: Fit to Screen** | Reset camera zoom and fit the Context Graph to the viewport |
| **`⌃⌘T`** | **Toggle Light / Dark Theme** | Quickly toggle between Light and Dark appearance themes |

---

## Native Composer & System Shortcuts (Fixed)

These bindings are handled natively by macOS AppKit, `NSTextView`, or the prompt autocomplete responder chain:

| Shortcut | Scope | Action |
| :---: | :--- | :--- |
| **`↩` / `⇧↩`** | Prompt Composer | Send prompt / insert newline |
| **`⌘V`** | Prompt Composer | Paste text or up to **3 clipboard images** directly as multimodal attachments |
| **`/`** | Prompt Composer | Open the floating **Slash Command Palette** (`/plan`, `/grill-me`, `/goal`, `/compact`, `/learn`, and AAIF skills) |
| **`@`** | Prompt Composer | Open the floating **7-Contour `@`-Mention Palette** (`FILE`/`DIR`, `SYM`, `CTX`, `GIT`, `AGENT`, `ART`, `MCP`) |
| **`↑` / `↓` / `⇥` / `Esc`** | Composer & Modals | Navigate/confirm autocomplete menus or dismiss active popovers and modals |
| **`⌘Q`** | Global | Graceful shutdown (cleanly terminates active Micro-VMs, Seatbelt sandboxes, PTY shells, MCP pools, and browser sessions within 4 seconds) |

---

## Daily Workflow Cheat-Sheet

| Goal | Fastest Path |
| :--- | :--- |
| **Clarify a vague task before editing code** | Press `⌘L` → type `/grill-me <topic>` → answer 1-question interactive cards → run `/plan` → click **Proceed**. |
| **Queue follow-up prompts while an agent works** | Keep typing in the composer while streaming → click **Queue** → use inline `Edit`, `Remove`, or `Run now` on queued bubbles. |
| **Stop a runaway turn or whole agent squad** | Press **`⌘.`** to cancel the active turn, or **`⇧⌘.`** for an immediate cascade stop across all subagents. |
| **Review agent diffs & commit without touching the mouse** | Press **`⌘D`** to inspect multi-file diffs → press **`⇧⌘G`** to open the commit dialog → or **`⇧⌘O`** to jump to your external IDE. |
| **Rewind a bad turn safely** | Click **Undo** in the user bubble's footer → leave *Revert file changes* unchecked to edit only the prompt, or check it to rewind files too. |
| **Attach exact code without burning tokens** | Press `⌘L` → type `@` → pick `[SYM]` (Swift symbol `#L` range), `[CTX]` (Context Graph node), or `@git:diff`. |
| **Test a risky command safely** | Let **APFS Shadow Dry-Run** run in an instant clone → inspect command output and `+N / ~M / -K` diff → click **Apply** or **Discard**. |
| **Inspect cost, cache hits & rate limits** | Press **`⌘5`** to open **Telemetry** → click any model ring card to filter analytics, or click its details icon to view `RPM`/`TPM`/`RPD` bars and **Reset RPD**. |

---

## Frequently Asked Questions & Troubleshooting

### Can I remap shortcuts or bind multiple shortcuts to the same command?
Yes. Open **`⌘,` → Shortcuts**, click any keycap pill to record a replacement, or click **`+`** to add up to **3 shortcuts** per command. Shortcuts are recorded using physical ANSI key codes so they behave consistently regardless of active keyboard layout (EN/RU).

### Why is **Prefer Micro-VM** disabled in Settings → General?
Tier-2 Linux Micro-VM execution is **fail-closed** and requires the SHA-256-verified guest image to be downloaded first (keeping the base macOS `.app` lightweight). Open **`⌘,` → General → Micro-VM Guest Image** and click **Download Image**. Once the status shows **Ready**, **Prefer Micro-VM** unlocks automatically. *(Apple Silicon macOS 26.0+ is required for `Virtualization.framework` Micro-VMs.)*

### Why does Telemetry show `—` for Cost or Context Window on a model?
MCP COOP never fabricates pricing or quota numbers. If a model shows `—`, open **`⌘,` → Models**, edit that model, and fill in its **Model Metadata** (`Context Window`, `RPM`, `TPM`, `RPD`, and `$/1M` rates). As soon as you save, the Telemetry Observatory updates immediately.

### Why did my local `.agents/` hooks or `.mcp.json` servers not run automatically?
For Zero-Trust protection against untrusted repositories, local workspace hooks, local `.mcp.json` servers, and loopback HTTP MCP endpoints are gated behind the **Trusted Repository** flag. Open **`⇧⌘,`** (or **`⌘,` → [Your Project]**) and enable **Trusted Repository** only for codebases you trust. External hook scripts also require explicit **SHA-256 trust confirmation**.

### Why did the Browser specialist pause and ask me to take over?
When the isolated browser encounters an SSO/2FA login, payment checkout, or CAPTCHA/anti-bot check, MCP COOP strictly refuses to automate or bypass it. Open the **Browser Takeover** modal (`⇧⌘B`), switch to **Takeover**, complete the step yourself, and click **Resume Agent** to return to **Observe** mode.

### Why can't an agent write directly to `.git/hooks`, `.env`, or `.agents/`?
MCP COOP enforces a hard **Protected Path Policy** at the filesystem and sandbox boundary to stop prompt-injection attacks from hijacking Git hooks, leaking secrets, or tampering with your agent instructions. To update rules or skills safely, use **`/learn`**, which lets you review and confirm every write from the host UI.

### Why does Catalog Search (`⌘F`) not filter after typing 1 or 2 letters?
Sidebar search intentionally activates at **3 or more characters** so short prefixes do not abruptly collapse or expand your entire project tree while you are still typing. At 3+ characters, matching projects and archived groups expand automatically.

### Where are my API keys, session logs, and downloaded files stored?
- **API keys & OAuth tokens:** Stored exclusively in **macOS Keychain** (`com.mcp-coop.agentic-factory.vault`), never in JSON files.
- **Sessions, telemetry & audit logs:** Stored locally under `~/.mcp-coop/` with `0o700` directory and `0o600` file permissions.
- **Browser downloads:** Never saved to `~/Downloads`; approved downloads (`<= 10 MB`) are isolated in `~/.mcp-coop/sessions/<UUID>/artifacts/` (`0o600`) and visible in the right sidebar's **Artifacts** tab (`⌥⌘2`).

---

<p align="left">
  ← <a href="unified-settings.md">Unified Settings Reference</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../07-developers/architecture-and-building.md">Architecture, Building & Verification →</a>
</p>
