# FeatureOrchestration

Standalone `@MainActor` widget module for inspecting and configuring multi-agent pipelines (`[MA]` + subagent squad), `[THK]/[DEC]/[EXC]` model routing, interactive `Harness -> Pipeline` bindings, MCP server popovers, 3-level `.context/` trees, and token telemetry. Separating orchestration from `FeatureChat` lets future UI redesigns render these controls as header pills, tabbed decks, drawers, or modal wizards. Consumes `OrchestrationStore` and `DesignSystem` with zero direct `EngineRuntime` coupling.
