# Tier 2 Linux Micro-VM & APFS Shadow Dry-Run

> **Docs:** [Home](../index.md) · [01. Workspace](../01-workspace/workbench-and-themes.md) · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · **05. Security** · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

macOS Seatbelt (Tier 1) is fast and ideal for native Apple toolchains like `swift`, `xcodebuild`, and `git` — but running untrusted polyglot scripts (`python`, `node`/`npx`, `pip`, `npm postinstall`, or arbitrary `sh` scripts) calls for hardware-level hypervisor isolation. At the same time, even a legitimate refactoring command can touch dozens of files in ways you want to verify *before* your real working tree changes.

**MCP COOP** solves both challenges natively on Apple Silicon with **zero Docker Desktop or external daemons**:
1. **Tier 2 · 1-Click Linux Micro-VM:** Boots a lightweight, hypervisor-isolated Linux container on demand using Apple's native virtualization stack and a **SHA-256-verified Kata Linux kernel**. Your workspace mounts read-only with an ephemeral overlay, a warm standby pool dispatches subsequent commands in milliseconds, and execution is strictly **fail-closed** (never silently downgrading to a weaker sandbox).
2. **APFS Copy-on-Write Shadow Dry-Run:** Executes risky mutating commands speculatively inside an instant, near-zero-cost APFS clone of your repository. You review the exact command output and syntax-highlighted `+N / ~M / -K` file diff in a dedicated modal, then choose **Apply** (atomic commit to your workspace) or **Discard** (leaving your repository completely untouched).

```mermaid
flowchart TD
    Router["Sandbox Tier Router\n(Auto Hybrid · Seatbelt Only · Prefer Micro-VM)"]
    Router -->|"Native macOS SDKs\n(swift, xcodebuild, git)"| T1["Tier 1 · macOS Seatbelt"]
    Router -->|"Untrusted scripts\n(python, node, pip, sh)"| T2["Tier 2 · Linux Micro-VM\nRO VirtioFS + Ephemeral Overlay + Warm Pool"]
    Router -->|"Risky workspace mutation"| Shadow["APFS CoW Shadow Dry-Run\nInstant Clone → Diff Review Modal"]

    Shadow -->|"Apply"| Commit["Atomic Commit to Workspace"]
    Shadow -->|"Discard"| Clean["Zero Changes to Repo"]
```

> [!WARNING]
> **Strict Fail-Closed Policy:** When a command requires Tier 2 isolation (or **Prefer Micro-VM** is selected) and the Linux Micro-VM image or hardware virtualization is unavailable, MCP COOP halts and notifies you rather than silently falling back to Tier 1 Seatbelt.

---

## Real-World User Cases

### 1. Setting Up the 1-Click Linux Micro-VM & Tuning Resource Quotas
1. Open **Settings → General** and scroll to the **Micro-VM Guest Image** card. Because the guest image is downloaded on demand, `MCP COOP.app` ships with `0 MB` of bundled VM overhead.
2. Click **Download Image**. MCP COOP downloads the Kata Containers Linux kernel and OCI container image, verifies its **SHA-256 digest**, and displays the image size, digest, and **Ready** badge. (You can click **Delete Image** from the same card at any time to reclaim disk space.)
3. Directly below, adjust your anti-DoS **Resource Quotas** using the steppers:
   - **vCPU** (`1` vCPU step) and **RAM** (`256 MB` step)
   - **Command Timeout** (`10s` step)
   - **Max Output Size** (`64 KB` step)
   - **Max Concurrent Sandboxes** (`1` step)
4. Choose your **Sandbox Routing Policy**:
   - **Auto Hybrid** *(recommended)*: Routes native Apple toolchains (`swift`, `xcodebuild`, `git`) to Tier 1 Seatbelt and untrusted polyglot scripts (`python`, `node`, `pip`, `sh`) to Tier 2 Micro-VM.
   - **Prefer Micro-VM** *(enabled once the guest image is Ready)*: Routes eligible commands into the Linux Micro-VM whenever possible, failing closed if unavailable.
   - **Seatbelt Only**: Keeps all execution on Tier 1 macOS Seatbelt (ideal on Intel Macs or offline without a guest image).

### 2. Previewing a Risky Refactor or Migration with APFS Shadow Dry-Run
1. An agent proposes running a bulk codemod, `sed` sweep, formatter migration, or code-generation script across your repository.
2. MCP COOP detects the broad mutation risk and executes the command speculatively inside an instant **APFS Copy-on-Write shadow clone** (`~/.mcp-coop/sandbox/shadow/<UUID>`). Your real working tree remains 100% untouched during execution.
3. The **Shadow Dry-Run Review** modal opens automatically, showing:
   - The command's exit status and DLP-scrubbed `stdout`/`stderr` output.
   - Every **Added**, **Modified**, and **Deleted** file (`+N / ~M / -K`) in a syntax-highlighted unified diff viewer.
4. Click **Apply** to verify SHA-256 deltas (confirming your workspace hasn't drifted) and commit the changes atomically, or click **Discard** to delete the shadow clone cleanly.

### 3. High-Velocity Autonomous Runs with Turbo Mode & Worktree Isolation
1. Before launching a long `/goal` refactor, select a dedicated **Git Worktree** or **APFS Shadow** isolation mode from the composer's checkout selector, set **Sandbox Routing** to **Auto Hybrid** (or **Prefer Micro-VM**), and switch **Local Permissions** to **Turbo**.
2. Untrusted scripts stay trapped inside the hypervisor-isolated Linux Micro-VM with your [Anti-SSRF Egress Proxy](zero-trust-and-seatbelt.md) active, while warm standby containers keep repeated script invocations responsive.
3. When you close a session or quit MCP COOP (`⌘Q`), all warm Micro-VM containers and temporary shadow clones are shut down cleanly — and startup garbage collection automatically sweeps any orphaned directories left by unexpected crashes.

---

## Complete Reference & Under the Hood

### Sandbox Routing Policies Comparison

| Routing Policy | Native macOS Tools (`swift`, `git`) | Polyglot Scripts (`python`, `node`, `sh`) | Requires Guest Image |
| :--- | :--- | :--- | :---: |
| **Auto Hybrid** | Tier 1 Seatbelt | Tier 2 Linux Micro-VM | Recommended (fail-closed for Tier 2) |
| **Prefer Micro-VM** | Tier 2 Micro-VM (when Linux-compatible) | Tier 2 Linux Micro-VM | Required (button disabled until Ready) |
| **Seatbelt Only** | Tier 1 Seatbelt | Tier 1 Seatbelt | No |

### Tier 2 Linux Micro-VM Technical Specifications

| Component | Technical Specification |
| :--- | :--- |
| **Virtualization Stack** | Native Apple Silicon `Virtualization.framework` + embedded Apple `Containerization` — zero Docker Desktop and zero external `container` CLI calls. |
| **Kernel & Image Verification** | On-demand Kata Containers Linux kernel (`vminit` + OCI rootfs) verified via mandatory **SHA-256** digest before boot. |
| **Filesystem Isolation** | Host workspace mounted via `VirtioFS` with `readOnly = true` plus an ephemeral `OverlayFS` layer; host home directory (`~`) and credentials are never mounted. |
| **Warm Standby Pool** | Maintains warm Linux containers keyed by workspace/policy with fast `exec` dispatch, idle TTL expiration, LRU eviction, slot waiters, and bounded output writers. |
| **Resource Quotas** | Configurable in **Settings → General**: vCPU (`+1`), RAM (`+256 MB`), command timeout (`+10s`), output cap (`+64 KB`), and max concurrent sandboxes (`+1`). |
| **Fail-Closed Enforcement** | Never silently downgrades a Tier 2 execution request to Tier 1 Seatbelt if the image is missing or hardware virtualization is unavailable. |

### APFS Copy-on-Write Shadow Dry-Run Specifications

| Stage | Behavior & Safety Guarantee |
| :--- | :--- |
| **Instant CoW Clone** | Uses native macOS APFS `clonefile` into `~/.mcp-coop/sandbox/shadow/<UUID>` (`0o700`), cloning large repositories in milliseconds without duplicating disk blocks. |
| **Delta Verification & Diff** | Computes SHA-256 deltas between the shadow clone and original workspace, enforces protected-path rules, and renders exact `+N / ~M / -K` hunks in the **Shadow Dry-Run Review** modal. |
| **Atomic Apply / Discard & GC** | **Apply** checks for workspace drift before committing changes atomically; **Discard** deletes the clone immediately. Startup GC automatically removes orphaned shadow clones after crashes. |
| **Speculative Arena / Race (`Race 2x` / `/race`)** | Project-session mode that forks **2 disjoint APFS CoW clones** (`~/.mcp-coop/sandbox/shadow/<raceID>/<candidateID>`), runs both candidates in parallel (allowing parallel builds strictly across disjoint CoW roots), scores them with optional verification + `EvalJudgeGrader`, and opens **Arena Comparison** (`Candidate A | Candidate B`, **Apply Winner** / **Discard Both**) with guaranteed zero-leak cleanup on Stop, session deletion, and `⌘Q` shutdown. |

---

<p align="left">
  ← <a href="zero-trust-and-seatbelt.md">Zero-Trust & Seatbelt</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="audit-and-storage.md">Audit & Local Storage →</a>
</p>
