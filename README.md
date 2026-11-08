# MCP Coop: Agentic Factory

The **Agentic Factory** is a high-performance, strictly architected macOS application designed for orchestrating software engineering workflows. Built with Swift 6, modern SwiftUI, and a clean separation of concerns, it serves as the central cognitive hub for agentic automation and development orchestration.

## 🏗️ Architecture Philosophy

The project adheres to the **Agentic Factory Architectural Standards**:

- **Layer Boundaries**: Strict separation between `Core` (reusable primitives, UI components, themes) and `Features` (domain-specific business logic).
- **Zero Magic**: No hardcoded UI metrics, colors, or strings. Everything is centralized in `Theme*` tokens and `Localizable.xcstrings`.
- **Open-Closed Principle**: Extensible navigation and state models that allow adding features without modifying existing core view logic.
- **Dependency Inversion**: Clean data flow via specialized stores (`AppProfileStore`) and protocols.

## 🛠️ Tech Stack

- **Language**: Swift 6.0+
- **Platform**: macOS 15.0+
- **UI**: SwiftUI (Observation framework)
- **Architecture**: Clean Architecture / MVVM-C
- **Testing**: Swift Testing (Next-gen native testing)

## 📂 Project Structure

```text
├── .context/           # Architectural graph (modules, contracts, decision logs)
├── .agents/            # Agent-specific plugins, skills, and orchestrator configs
├── Sources/
│   ├── Core/           # Shared UI components, Theme system, AppSymbols
│   ├── Features/       # Isolated feature modules (Sidebar, Inspector, etc.)
│   └── App/            # Main entry point and composition root
└── Tests/              # Unit and UI tests
```

## 🚀 Getting Started

1. **Prerequisites**: Xcode 16+, Swift 6.0 compiler.
2. **Setup**: The project uses local Swift packages for modularity. Ensure the workspace is opened via `AgenticFactory.xcworkspace`.
3. **Context-Aware Development**: Always reference the `.context/` directory when introducing new features to maintain architectural integrity.

## ⚙️ Runtime Engineering Modes & Cognitive Graph

The runtime supports two distinct agent engineering modes (**Loop Engineering** vs **Graph Engineering**):

- **Loop Engineering (`.loop`)**:
  - *Mechanism*: Classical linear `ReAct` loop (`AgentReActLoopRunner`).
  - *Characteristics*: Single agent event stream, sequential tool execution without explicit multi-module cognitive branching.
- **Graph Engineering (`.graph`)**:
  - *Mechanism*: Stateful multi-node cognitive graph (`AgentCognitiveGraphRunner`) executing the `[THK] ⇄ [DEC] → [EXC]` state machine.
  - *Graph Nodes*:
    1. **`[THK]` (Thinking / Мышление)**: Pinned mandatory entry/exit node. Owns user communication, context graph discovery (`query_context`, `read_file`, `search_codebase`), and trivial single-file edits (`write_file`, `edit_file`).
    2. **`[DEC]` (Decision / Решения)**: Configurable decision arbitrator node. Evaluates `consult_decision` to resolve ambiguities or escalate to the user (`ESCALATE_TO_USER`).
    3. **`[EXC]` (Execution / Исполнение)**: Autonomous coding sub-loop node (`delegate_execution`). Handles multi-file refactoring, code generation, and verification (`run_command`) with dedicated loop iterations and blocker return.
  - *Memory Isolation*: Maintains 3 independent persistent conversation histories per agent (`.thinking`, `.decision`, `.execution`) persisted in `events-<agentCode>.jsonl` with synchronous multi-branch `Undo` rollback.

## 📋 Engineering Rules

- **Plan-First**: Propose architectural plans before implementing changes.
- **Audit-Before-Test**: Mandatory code review (SOLID, KISS, DRY, Zero-Magic) before writing tests.
- **Unified Naming**: Consistency across domain prefixes (`workspace.*`, `sidebar.*`) and accessibility identifiers.

---
*Built with precision for the Agentic Era.*
