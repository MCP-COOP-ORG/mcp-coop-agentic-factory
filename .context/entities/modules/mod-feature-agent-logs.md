---
id: "module:feature.agent-logs"
entityType: "Module"
title: "AgentLogs Inspector Stream Feature"
layer: "Features"
status: "active"
valid_from: "2026-10-31"
updated_at: "2026-10-31"
superseded_by: null
tags: ["macos", "swiftui", "inspector", "logs", "agent-logs"]
source_files:
  - "agentic-factory/Domain/Models/AgentLogModels.swift"
  - "agentic-factory/Features/AgentLogs/Models/AgentLogsSortCriteria.swift"
  - "agentic-factory/Features/AgentLogs/ViewModels/AgentLogsViewModel.swift"
  - "agentic-factory/Features/AgentLogs/Views/AgentLogsView.swift"
  - "agentic-factory/Features/AgentLogs/Components/AgentLogRowView.swift"
relations:
  - type: "DEPENDS_ON"
    target: "module:domain"
  - type: "DEPENDS_ON"
    target: "module:core.theme"
  - type: "DEPENDS_ON"
    target: "module:core.localization"
  - type: "DEPENDS_ON"
    target: "module:core.components"
  - type: "GOVERNED_BY"
    target: "decision:2026-10-29.foundation-architecture"
---

# Module: `Features.AgentLogs` (`module:feature.agent-logs`)

## Summary
Isolated feature powering the first Inspector tab (`Logs`). Displays the real-time top-to-bottom stream of agent activity cards (`[MA]:` and `[SA-N]:` actor badges) with semantic status borders (`Success`, `Info`, `Warning`, `Error`), consistent `textSecondary -> textPrimary` hover text styling, single-line tail truncation with conditional tooltips via `AppTruncatedTextView` (shown only when text is truncated), and capsule status filtering via `InspectorTabFeatureViewModel<AgentLogLevel>`.
