# Conveyor Group Chat & Prompt Queue

> **Docs:** [Home](../index.md) · **01. Workspace** · [02. Agents](../02-agents-and-orchestration/cognitive-engine-loop-vs-graph.md) · [03. Harness & MCP](../03-harness-and-mcp/harness-control-deck.md) · [04. Context & Telemetry](../04-context-and-telemetry/context-graph-mission-map.md) · [05. Security](../05-security-and-sandboxes/zero-trust-and-seatbelt.md) · [06. Settings](../06-settings-and-reference/unified-settings.md) · [07. Developers](../07-developers/architecture-and-building.md)

---

## What It Does & Why It Matters

In most AI chat interfaces, sending a prompt locks your input box until the model finishes. If you think of a follow-up instruction, spot a typo, or want to scroll back through a long session while tools are running, the UI either blocks you or jumps around as tokens stream in. **MCP COOP's Conveyor Group Chat** works like a modern multi-agent messenger built on a smooth, non-blocking conveyor belt.

Your input composer **never locks**. While `[MA]` and its specialist subagents stream responses and execute tool calls in real time, you can queue follow-up prompts into a **per-session FIFO queue**, attach screenshots via drag-and-drop or `⌘V`, jump to any earlier turn with the **16-bucket Anchor Rail**, or rewind both the conversation and workspace files atomically with **Safe-Default Undo**. Every session runs in strict isolation — switching from Session A to Session B mid-stream never mixes tokens, drops events, or loses your unsent draft.

```mermaid
flowchart TD
    Compose["Always-Active Composer\nText · Voice Dictation · Up to 3 Images · / & @"] -->|"Idle"| Run["Active Turn\nThinking Pill → Live Operations Strip → Agent Bubble"]
    Compose -->|"Turn In Flight"| Queue["Per-Session FIFO Prompt Queue\nEdit · Remove · Run Now"]
    Queue -->|"Auto-advance on completion"| Run
    Run -->|"Error or Stop"| Pause["Queue Paused Card\nRetry · Resume Queue · Clear Queue"]
    Run --> Rail["16-Bucket Anchor Rail & Safe-Default Undo"]
```

---

## Real-World User Cases

### 1. Visual Debugging with Image Paste & Queued Follow-Ups
1. Capture a UI bug screenshot to your clipboard and press **`⌘V`** directly inside the prompt composer — or drag-and-drop up to **3 images** onto the editor. Thumbnails appear immediately in the attachment strip above the text box.
2. Describe the visual issue and send the prompt. As the agent begins reasoning, a centered **Thinking** pill appears (click it to expand live reasoning traces), followed by the **Live Operations Strip** showing each file read, search, edit (`+N / -M`), or command as it executes.
3. Before the agent finishes, type your next instruction (*"Now add unit tests covering this edge case"*) and click **Queue**. Your message appears as a queued bubble at the bottom of the timeline with inline **Edit**, **Remove**, and **Run now** controls.
4. Once the current turn completes, MCP COOP automatically launches the next queued prompt. If an error occurs or you click **Stop**, the queue pauses safely and shows centered **Retry**, **Resume queue**, and **Clear queue** actions so nothing fires unexpectedly.

### 2. Navigating a 60-Turn Session with the Anchor Rail
1. Look at the slim vertical **Anchor Rail** along the left edge of the chat card. Every prompt you have sent is represented as an interactive bead — and in long sessions, older turns fold automatically into slim **16-turn capsules** so the rail stays clean and scannable.
2. Hover over any bead to see a floating **Liquid Glass preview card** with the first two lines of your prompt, its turn number, and timestamp (`HH:mm`). Hover over a folded capsule to browse a scrollable list of all turns inside that group.
3. Click any bead or list entry to glide smoothly (`0.48s`) straight to that turn. When you are ready to return to live streaming, click the floating **Scroll to Bottom** button in the lower corner.

### 3. Rewinding a Bad Turn Safely with Undo & Draft Restoration
1. Suppose an agent misunderstood your requirements two turns ago. Look at the always-visible **Copy** and **Undo** action bar directly beneath your original user bubble.
2. Click **Undo** to open the destructive confirmation popover. Notice the **Revert file changes** checkbox **always defaults to unchecked (`false`)** so you never accidentally discard manual edits you made in your IDE.
3. Check **Revert file changes** if you want MCP COOP to restore the workspace snapshot from that turn, then confirm. The timeline truncates cleanly from that turn onward, and your original prompt text, image attachments, and `@`-mentions are automatically restored into the composer so you can refine and resend immediately.

---

## Complete Reference & Under the Hood

### Message Bubbles & Editorial Reading Experience

| Element | Design & Interactive Behavior |
| :--- | :--- |
| **Agent Bubbles (`[MA]`, `[SA-1..N]`)** | Left-aligned elevated cards with circular pulsing agent avatars, consecutive-message grouping, readable `740pt` max width, structured Markdown (`H1–H3`, hanging-indent lists, accented blockquotes, copyable code cards), timestamp, full-message **Copy**, and toggleable **`👍` / `👎` task rating**. |
| **User Bubbles** | Right-aligned elevated cards (up to `72%` width) clamped to 4 lines with a soft bottom gradient fade in compact view — click to expand to `80%` width. Highlights inline `@`-mentions (with Finder/Copy context menus), shows delivery status glyphs (`queued`, `inProgress`, `completed`, `failed`, `cancelled`), and keeps **Copy** / **Undo** always visible. |
| **Conveyor Operations & Thinking Pills** | Centered status pills track Thinking phases, active parallel tool calls, and error/stop cards. When an agent emits a text bubble, still-running operations stay anchored below it in true conveyor order; finished steps auto-collapse into compact `N operations · Xs` summaries with expandable logs, `+N / -M` diff badges, and 1-click Live Browser launch. |
| **Non-Blocking Interactive Overlays** | Interactive workflows (`/grill-me`, `/plan`, `/learn`) float at the bottom of the timeline without dimming or locking scrollback above — and include a **collapse-to-strip** toggle so you can inspect earlier code freely before answering. |

### Always-Active Prompt Composer & Attachments

| Capability | Details & Limits |
| :--- | :--- |
| **Per-Session Draft Preservation** | Switching between sessions preserves your unsent text, attachments, and `@`-mentions in memory per session. Typing in the composer never re-renders the chat timeline. |
| **Image Attachments** | Drag-and-drop or paste (`⌘V`) up to **3 images** per prompt with off-thread thumbnail previews and 1-click removal. |
| **On-Device Voice Dictation** | Click the microphone control in the composer bar to dictate prompts locally using **macOS 26 SpeechAnalyzer** — no external audio upload required. |
| **Control Bar Accessories** | Paperclip attachment picker, active **Read-Only** mode chip, **Local Permissions** tier selector, **Workspace Checkout / Isolation** pill, Voice Dictation, and separate **Stop** + **Queue** controls while a turn is running. |
| **Welcome Splash** | Fresh sessions open with a clean welcome view ready for immediate input, `/` commands, or `@`-mentions — switching seamlessly to the conveyor timeline on your first message. |

### Multi-Session Isolation & Streaming Guarantees

| Guarantee | How It Works |
| :--- | :--- |
| **Zero Cross-Session Bleed** | Every session maintains independent streaming state, FIFO queue, and event hydration. Switching from `Session A` to `Session B` buffers in-flight events cleanly and discards stale async responses from previous sessions. |
| **Smooth 60fps Streaming** | Finished message history is rendered independently from the live streaming buffer, and high-frequency token chunks are batched cleanly before structural updates. |
| **Subagent Independence** | When a specialist subagent (`[SA-1..4]`) completes a delegated step, only that subagent's thinking pill clears — your main orchestrator's active stream continues uninterrupted. |
| **Undo & Telemetry Consistency** | Confirming an Undo checkpoint truncates both the session event log and per-session telemetry from that turn onward, keeping your timeline and Telemetry Observatory 100% aligned. |

---

## Practical Tips & Best Practices

> [!TIP]
> **Steer Without Canceling:** If you realize mid-turn that you want a follow-up check or an extra test, add it to the **FIFO Queue** instead of hitting **Stop**. If you decide it is urgent, click **Run now** on the queued bubble to prioritize it.

> [!IMPORTANT]
> **Safe-Default Undo Protects Manual Edits:** Because **Revert file changes** always resets to unchecked when you open the Undo popover, you can safely rewind a conversation branch without accidentally wiping changes you just made in Xcode or VS Code.

### Queue States at a Glance

| Queue State | What You See | Available Actions |
| :--- | :--- | :--- |
| **Queued (Waiting)** | Dimmed elevated user bubble at the bottom of the timeline with a queued glyph. | **Edit** (modify text before it runs), **Remove**, or **Run now**. |
| **Running (In Flight)** | Active thinking pill + live operations strip; composer shows separate **Stop** and **Queue** buttons. | Queue more prompts or click **Stop** to halt the active turn. |
| **Paused (After Error or Stop)** | Centered **Queue Paused** pill protecting remaining queued prompts from firing on a broken state. | **Retry** failed turn, **Resume queue**, or **Clear queue**. |

---

<p align="left">
  ← <a href="workbench-and-themes.md">Workbench & Themes</a> &nbsp;|&nbsp; <strong>Next:</strong> <a href="slash-commands-and-mentions.md">Slash Commands & @-Mentions →</a>
</p>
