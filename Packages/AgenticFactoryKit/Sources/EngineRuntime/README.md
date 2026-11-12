# EngineRuntime

Core `nonisolated` agent execution and orchestration target driving `AgentKernel`, subagent squads, cognitive state graphs, LLM streaming, 5-contour KV caching, harness discovery, and MCP connectors. This is the only target in the workspace permitted to link the external `modelcontextprotocol/swift-sdk` (`MCP`) package. It exposes async runtime APIs and event streams without importing `SwiftUI` or `DesignSystem`.
