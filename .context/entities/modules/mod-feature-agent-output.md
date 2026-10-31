---
id: "module:feature.agent-output"
entityType: "Module"
title: "Features.AgentOutput — Borderless Agent Conversation Output Stream & Scroll Edge Fade"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-10-31"
superseded_by: null
tags: ["macos", "swift", "swiftui", "agent-output", "scroll-fade", "stream", "view-model", "observable", "clean-architecture"]
source_files:
  - "agentic-factory/Domain/Models/ConversationMessageModels.swift"
  - "agentic-factory/Core/Components/AppScrollEdgeFadeModifier.swift"
  - "agentic-factory/Features/AgentOutput/ViewModels/AgentOutputViewModel.swift"
  - "agentic-factory/Features/AgentOutput/Views/AgentOutputView.swift"
  - "agentic-factoryTests/Features/AgentOutput/ViewModels/AgentOutputViewModelTests.swift"
  - "agentic-factoryUITests/Features/AgentOutput/AgentOutputUITests.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.accessibility"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.AgentOutput` (`module:feature.agent-output`)

## Responsibility
Provides the classic borderless agent text output stream (`AgentOutputView` & `AgentOutputViewModel`) occupying the remaining vertical space inside the bottom 70% area of `WorkspaceView` between the upper `AppDivider` and bottom `PromptComposerView`, with `30pt` (`workspaceOutputVerticalSpacing`) top and bottom vertical spacing and a unified alpha-gradient scroll edge fade mask (`AppScrollEdgeFadeModifier`).

## Clean Architecture Breakdown (`Domain` / `Core` / `Features`)
* **`Domain` Layer (`ConversationMessageModels.swift`):**
  * `enum ConversationMessageRole: String, Sendable, Equatable, Codable, CaseIterable` (`.user`, `.agent`).
  * `struct ConversationMessage: Identifiable, Sendable, Equatable` (`id: UUID`, `role: ConversationMessageRole`, `text: String`, `isStreaming: Bool`).
* **`Core` Layer (`AppScrollEdgeFadeModifier.swift`):**
  * `struct ScrollEdgeFadeState: Sendable, Equatable` (`showTopFade: Bool`, `showBottomFade: Bool`, `calculate(contentOffsetY:contentHeight:viewportHeight:threshold:)`).
  * `struct AppScrollEdgeFadeModifier: ViewModifier` & `View.appScrollEdgeFade(state:fadeHeight:)` — applies a theme-independent alpha `LinearGradient` mask (`Color.clear` <-> `Color.black`) on scrolling edges, shared (`DRY`) between `AgentOutputView` and `PromptComposerView`.
* **`Features` Layer (`AgentOutputViewModel.swift`, `AgentOutputView.swift`):**
  * `@Observable @MainActor final class AgentOutputViewModel`: manages `messages`, `scrollFadeState`, `appendUserPrompt(_:)`, `appendAgentMessage(_:isStreaming:)`, `appendStreamingChunk(_:)`, `finishStreaming()`, `clearMessages()`, and `updateScrollFadeState(_:)`.
  * `struct AgentOutputView: View`: borderless scrollable message stream with `.textSelection(.enabled)`, `.onScrollGeometryChange` driving `.appScrollEdgeFade(...)`, automatic bottom scroll on new messages, and `30pt` vertical spacing from adjacent components.
