# MCP Connectors & Live Tool Ecosystem

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · **03. Harness & MCP** · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

The **Model Context Protocol (MCP)** lets your agents read Linear issues, query Postgres schemas, inspect Sentry stack traces, pull GitHub pull requests, or call internal company tools directly. Yet connecting MCP servers in most desktop tools is either tedious (hand-editing JSON and pasting raw API tokens onto disk) or risky (giving local `Stdio` servers unrestricted access to `~/.ssh` and letting remote servers silently mutate tool schemas mid-session).

**MCP COOP** delivers a first-class, Zero-Trust MCP runtime built directly into the app. You can add curated presets or custom **`Stdio`** and **`Streamable HTTP`** servers in seconds from **Settings → Connectors** or the **`+ Add`** tile in the **Harness** ribbon. Local `Stdio` servers run inside a strict **macOS Seatbelt** sandbox scoped to your active workspace roots, remote HTTP servers authenticate with native **OAuth 2.1 + PKCE (`S256`)** backed exclusively by **macOS Keychain**, tool catalogs are **SHA-256 pinned** against rug-pull attacks, and **Progressive Disclosure** keeps your context window lean even when dozens of MCP tools are connected.

```mermaid
flowchart LR
    Config["Settings → Connectors\nCurated Presets & Custom Config"] --> Pool["MCP Session Pool\nPer-Workspace Isolation & LRU"]

    Pool -->|"Local Stdio"| STD["macOS Seatbelt Channel\nBidirectional Pipes · MCP Roots · Blocks ~/.ssh & .env"]
    Pool -->|"Remote HTTP"| HTTP["Streamable HTTP Transport\nOAuth 2.1 + PKCE (S256) · macOS Keychain · Anti-SSRF"]

    STD & HTTP --> Pin["SHA-256 Schema Pinning\n(Rug-Pull & Injection Defense)"]
    Pin --> PD{"Active Tool Count"}
    PD -->|"≤ 20 Tools"| Eager["Eager Mode\nFull Tool Schemas Registered"]
    PD -->|"> 20 Tools"| Lazy["Lazy Bridge Mode\nCompact Catalog + search/call_mcp_tool"]
```

> [!IMPORTANT]
> **Zero Plaintext Secrets on Disk:** Whether you authenticate via OAuth 2.1 or configure multi-key environment secrets for a local `Stdio` server, MCP COOP stores every token exclusively in **macOS Keychain**. Config files (`mcp_config.json` and `.mcp.json`) store placeholder references only.

---

## Real-World User Cases

### 1. Connecting a Curated Remote Server with OAuth 2.1 + PKCE
1. Click **`+ Add`** on the **MCP Servers** ribbon in **Orchestration Deck → Harness** (or open **Settings → Connectors**).
2. Choose a curated preset — **GitHub**, **Linear**, **Slack**, **Sentry**, **Postgres**, **Google Drive**, or **Filesystem** — or define a custom `Streamable HTTP` endpoint.
3. Click **Sign In** on a remote connector. MCP COOP launches a native **OAuth 2.1 + PKCE (`S256`)** browser flow and saves the resulting access and refresh tokens exclusively in **macOS Keychain**.
4. Return to the **Harness** ribbon to verify the green **Connected** badge. Click the server tile to open its full **MCP Passport Popover**:
   - View live status (`Connected`, `Auth Required`, `Error`) and ping latency,
   - Run a 1-click **Health Check**,
   - Inspect discovered **Tools** tagged with **`RO`** (Read-Only) or **`Destructive`** badges and browse **Resources**,
   - Jump straight to **Edit** or **Delete** without hunting through JSON files.

### 2. Running a Local `Stdio` MCP Server Safely Under Seatbelt
1. Open **Settings → Connectors**, select **Add Custom Server** (or a local preset such as **Postgres** or **Filesystem**), choose **`Stdio`**, and enter the command, arguments, and any required secret key names.
2. Enter your API keys in the secure Keychain fields. MCP COOP writes placeholders to disk while keeping the actual credentials inside **macOS Keychain**.
3. When the server launches, MCP COOP wraps its bidirectional POSIX stdio pipes inside a **macOS Seatbelt** profile scoped strictly to your active **`MCP Roots`** — blocking access to `~/.ssh`, `~/.aws`, `.git/hooks`, `.agents`, and `.env*`.
4. Switch Git branches, open a **Git Worktree**, or promote a **Scratch** session to a Project: MCP COOP automatically updates `roots/list` and notifies connected servers via `notifications/roots/list_changed`.

### 3. Scaling to 30+ MCP Tools Without Blowing Up Your Context Window
1. Connect several rich MCP servers (such as GitHub + Linear + Postgres + Slack) whose combined catalog exceeds **20 active tools**.
2. Instead of dumping tens of thousands of tokens of JSON schemas into every LLM request, MCP COOP automatically switches from **Eager Mode** to **Lazy Progressive Disclosure** — sending a compact XML tool index plus lightweight `search_mcp_tools` and `call_mcp_tool` bridge tools.
3. In **Graph Mode**, **Thinking** automatically receives only read-only MCP tools (`readOnlyHint == true`), **Decision** remains 100% tool-free, and any mutating or destructive MCP call routes through **Execution** (or surfaces an interactive confirmation dialog: **Allow Once**, **Sign In**, or **Deny**).
4. Need to attach a specific MCP resource (like a Linear spec or database schema) directly to a prompt? Type `@` in the composer to pick from the **`[MCP]`** mention contour, or use **`+ Add Context → Connectors`** to ingest it into session quarantine.

---

## Complete Reference & Under the Hood

### Supported Transports & Curated Presets

| Category | Details & Security Model |
| :--- | :--- |
| **Curated Presets** | **GitHub**, **Linear**, **Slack**, **Postgres**, **Sentry**, **Google Drive**, **Filesystem** — complete with dynamic multi-key `envKeyNames` Keychain templates in **Settings → Connectors**. |
| **Local `Stdio` Transport** | Bidirectional POSIX pipes running under macOS Seatbelt (`/usr/bin/sandbox-exec`) with `MCP Roots` filesystem scoping and hard credential denials (`~/.ssh`, `~/.aws`, `.git/hooks`, `.agents`, `.env*`). |
| **Remote `Streamable HTTP`** | Modern MCP Streamable HTTP transport with native **OAuth 2.1 + PKCE (`S256`)**, Keychain token persistence, and Anti-SSRF loopback guards. |
| **Trusted Loopback Guard** | Loopback HTTP MCP endpoints (`127.0.0.1` / `localhost`) are permitted only for Global connectors or projects marked **Trusted Repository** — blocking untrusted repos from probing local services. |
| **Zero-Plaintext Storage** | All OAuth tokens and custom server environment keys live exclusively in **macOS Keychain** (`com.mcp-coop.agentic-factory.vault`). |

### Discovery, Pinning & Runtime Guarantees

| Mechanism | Behavior & Hard Limits |
| :--- | :--- |
| **SHA-256 Rug-Pull Pinning** | Discovered tool catalogs are canonically hashed with SHA-256 and pinned per session; tool descriptions are sanitized against embedded prompt injection before reaching the model. |
| **Progressive Disclosure Threshold** | **`<= 20` active tools:** **Eager** (full JSON schemas registered directly as `mcp__*`). **`> 20` active tools:** **Lazy** (compact `<available_mcp_tools>` catalog + `search_mcp_tools` / `call_mcp_tool` bridge). |
| **Cognitive `ToolAnnotations` Routing** | In `Graph` mode, **Thinking** sees read-only MCP tools (`readOnlyHint == true`) only; **Decision** stays 100% tool-free; mutating or destructive tools route to **Execution** or user approval (`Allow Once`, `Sign In`, `Deny`). |
| **Automatic `MCP Roots` Sync** | Switching between Scratch, Project, or Git Worktree checkouts updates `roots/list` and emits `notifications/roots/list_changed` automatically. |
| **Per-Workspace Pool Isolation** | Sessions are keyed by `(workspaceRootPath, serverID)` with monotonic connection epochs (preventing stale connect races), handshake/call timeouts, and automatic LRU eviction of idle project sessions. |
| **Specialist Role MCP Policies** | **Coordinator** uses full active bindings; read-only roles (**Explorer**, **Architect**, **Reviewer**, **Security**, **Perf**, **QA**) are restricted to **read-only MCP**; coding roles (**Implementer**, **Debugger**, **Docs**) inherit active coding MCP bindings; **Browser** has **`none`** (`0` MCP access). |

---

<p align="left">
  ← <a href="harness-control-deck.md">Harness Control Deck</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="../04-context-and-telemetry/context-graph-mission-map.md">Context Graph Mission Map →</a>
</p>
