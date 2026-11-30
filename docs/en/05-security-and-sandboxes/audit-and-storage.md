# Audit Ledgers, Artifact Quarantine & Local Storage

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · **05. Security** · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

Cloud-hosted AI coding tools scatter your conversation transcripts, tool outputs, and credentials across remote servers you cannot inspect, back up, or audit. **MCP COOP** is 100% local-first: every session transcript, security audit record, telemetry ledger, sandbox workspace, and downloaded artifact lives right on your Mac under **`~/.mcp-coop/`** in open, human-inspectable JSON and JSONL formats — while all API keys, OAuth 2.1 tokens, and Zero-Secret credentials stay locked exclusively inside **macOS Keychain**.

Every directory and file MCP COOP writes enforces strict owner-only POSIX permissions (`0o700` for directories, `0o600` non-executable for files). Oversized tool outputs automatically offload to SHA-256 content-addressed blobs so your chat timeline stays instant, agent-generated plans and browser downloads land in a strict **Artifact Quarantine** (never polluting `~/Downloads`), and every security verdict is recorded in a tamper-resistant, append-only audit log that automatically rotates at `10 MB` and never stores plaintext secrets.

```mermaid
flowchart TD
    Root["~/.mcp-coop/ (0o700 Owner-Only)"]
    Cfg["config/\nmodels.json · agents.json · mcp_config.json · projects/<ID>.json\n(Zero plaintext secrets — Keychain only)"]
    Ses["sessions/<UUID>/\nmanifest.json · events-<agent>.jsonl · blobs/<sha256>.blob\ntelemetry-*.jsonl · artifacts/ (0o600 Quarantine)"]
    Sbx["sandbox/\nscratch/<UUID>/ · worktrees/ · shadow/<UUID>/ · vm/"]
    Tel["telemetry/\ntoken-ledger.jsonl (OTel GenAI) · daily-model-quotas.json (UTC RPD)\nsecurity-audit.jsonl (≤10 MB Rotation)"]

    Root --> Cfg & Ses & Sbx & Tel
```

> [!IMPORTANT]
> **Zero Plaintext Secrets on Disk:** Configuration files under `~/.mcp-coop/config/` store only structural metadata and placeholder references. Real LLM API keys, MCP OAuth 2.1 tokens, and Zero-Secret credentials are stored exclusively in a unified **macOS Keychain** vault (`com.mcp-coop.agentic-factory.vault`).

---

## Real-World User Cases

### 1. Auditing Security Events in the Trailing Sidebar & on Disk
1. Open the right sidebar's **Logs** tab and click the **Security** shield icon in the 5-kind filter bar (`Success`, `Info`, `Warning`, `Error`, `Security`) to isolate every Zero-Trust event — including blocked egress domains, Anti-SSRF triggers, DLP secret redactions, Seatbelt/Micro-VM verdicts, and stripped `[SA-4]` browser prompt injections.
2. Sort entries by **Newest**, **Oldest**, **Severity**, or **Actor** to trace exactly what happened during a parallel subagent run.
3. Click **Clear Logs** (confirmed via popover) whenever you want a clean UI feed. Clearing logs writes a `logsClearedAt` cursor to the session manifest — **never deleting or mutating** the underlying append-only `events-*.jsonl` or `security-audit.jsonl` files on disk.
4. For compliance audits or incident reviews, inspect `security-audit.jsonl` directly: every line is structured JSONL with `0o600` permissions and zero raw credentials.

### 2. Reviewing & Cleaning Up Quarantined Artifacts Safely
1. Whenever an agent produces a `/plan` document, captures a `[SA-4]` browser screenshot, or downloads a file (up to **10 MB**, governed by your project's Browser Download Policy), MCP COOP stores it strictly inside `sessions/<UUID>/artifacts/` with `0o600` non-executable permissions and `lstat` symlink protection — **never** in `~/Downloads`.
2. Open the right sidebar's **Artifacts** tab to filter by category or actor, spot file types via color-coded extensions, preview safe text/image artifacts, or delete unneeded files through a mandatory confirmation popover.
3. When you delete a session from the left sidebar, MCP COOP executes a **cascading teardown**: it cancels any in-flight tasks, clears pending escalations, shuts down associated Egress proxies, Micro-VM containers, embedded browsers, and PTY terminals, and removes the session directory, blobs, and quarantined artifacts cleanly.

### 3. Running Cross-Project Cost Analytics & Isolated Test Profiles
1. Because every LLM call and `Decisions API` evaluation is dual-written to `~/.mcp-coop/telemetry/token-ledger.jsonl` in standard OpenTelemetry GenAI `snake_case` JSONL, you can run SQL queries directly with `DuckDB` (or load into `Polars` / `Pandas`) to track monthly spend, cache hit ratios, and latency across all projects.
2. Need a completely isolated profile for demos, workshops, or automated testing? Launch `MCP COOP.app` with `MCP_COOP_PROFILE_ROOT=/path/to/temp-profile` to redirect the entire `~/.mcp-coop/` hierarchy without touching your main configuration or sessions.

---

## Complete Reference & Under the Hood

### Complete `~/.mcp-coop/` Directory Layout

| Path | Permissions | Contents & Retention Behavior |
| :--- | :---: | :--- |
| `~/.mcp-coop/config/` | `0o700` / `0o600` | `models.json` (model catalog & quota/pricing metadata), `agents.json` (Harness Role Defaults), `mcp_config.json` (MCP server configs with placeholders only), `projects/<ID>.json` (trust flag, allowed egress & browser domains). |
| `~/.mcp-coop/sessions/<UUID>/manifest.json` | `0o600` | Session metadata, cognitive model slot overrides, per-agent harness overrides, `logsClearedAt` cursor, and atomic Undo checkpoints. |
| `~/.mcp-coop/sessions/<UUID>/events-<agent>.jsonl` | `0o600` | Append-only event-sourced transcript separated per actor (`MA`, `SA-1..4`) for crash-safe replay and instant `Undo`. |
| `~/.mcp-coop/sessions/<UUID>/blobs/<sha256>.blob` | `0o600` | Content-addressed storage (CAS) automatically offloading individual event payloads larger than **`64 KB`**, verified by SHA-256. |
| `~/.mcp-coop/sessions/<UUID>/artifacts/` | `0o700` / `0o600` | Zero-Trust artifact quarantine (**`<= 10 MB`** per file, `lstat` symlink guard, secret filter, non-executable `0o600`) for plans, reports, screenshots, and approved browser downloads. |
| `~/.mcp-coop/sessions/<UUID>/telemetry-<agent>.jsonl` | `0o600` | Per-session OpenTelemetry GenAI records — truncated cleanly alongside events whenever you trigger `Undo to this point`. |
| `~/.mcp-coop/sandbox/` | `0o700` | `scratch/<UUID>/` (ephemeral Scratch sessions), `worktrees/` (detached Git worktrees), `shadow/<UUID>/` (APFS CoW dry-run clones), `vm/` (SHA-256 Linux Micro-VM image & kernel). |
| `~/.mcp-coop/telemetry/token-ledger.jsonl` | `0o600` | Global cross-project OpenTelemetry GenAI append-only ledger ready for `DuckDB`, `Polars`, or `Pandas`. |
| `~/.mcp-coop/telemetry/daily-model-quotas.json` | `0o600` | Persistent per-model `RPD` counters with automatic `00:00 UTC` rollover and manual `Reset RPD` support. |
| `security-audit.jsonl` | `0o600` | Append-only Zero-Trust security audit ledger with automatic rotation at **`<= 10 MB`**; scrubbed of all plaintext secrets. |
| **macOS Keychain Vault** | OS Keychain | Unified JSON vault (`com.mcp-coop.agentic-factory.vault`) storing all LLM API keys, OAuth 2.1 tokens, and Zero-Secret credentials — never written to disk in plaintext. |

### Runtime Persistence, Rotation & Lifecycle Guarantees

| Guarantee | Details |
| :--- | :--- |
| **Zero Sync I/O on Launch (`Frame 0`)** | All config loading, JSONL session replay, and Keychain reads execute asynchronously off the main thread so the window renders instantaneously. |
| **Log Rotation (`<= 10 MB`)** | `security-audit.jsonl` automatically rotates when reaching `10 MB` to prevent unbounded disk growth while preserving audit continuity. |
| **Graceful Shutdown (`⌘Q`)** | Quitting MCP COOP runs a bounded (`4.0s` timeout) coordinated teardown across active agents, speech capture, PTY terminals, embedded browsers, MCP pools, Egress proxies, and Linux Micro-VMs — flushing logs cleanly with zero orphan processes. |
| **Empty Scratch Auto-Cleanup** | Controlled via **Settings → Conversations → Auto-clean empty scratch sessions**, automatically removing unused empty Scratch directories when switching chats. |

---

<p align="left">
  ← <a href="microvm-and-shadow-dry-run.md">Micro-VM & Shadow Dry-Run</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../06-settings-and-reference/unified-settings.md">Unified Settings Reference →</a>
</p>
