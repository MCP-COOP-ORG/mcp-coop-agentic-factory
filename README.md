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

## 📋 Engineering Rules

- **Plan-First**: Propose architectural plans before implementing changes.
- **Audit-Before-Test**: Mandatory code review (SOLID, KISS, DRY, Zero-Magic) before writing tests.
- **Unified Naming**: Consistency across domain prefixes (`workspace.*`, `sidebar.*`) and accessibility identifiers.

---
*Built with precision for the Agentic Era.*
