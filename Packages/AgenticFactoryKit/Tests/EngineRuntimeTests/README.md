# EngineRuntimeTests

Exercises `AgentKernel` actor reentrancy, `[THK] ⇄ [DEC] → [EXC]` state-graph transitions, subagent orchestration, 5-contour KV-cache invariance, slash/`@`-mention resolvers, and mocked SSE/Decisions/MCP transports. Injects deterministic struct witnesses and mock transports defined via `Domain` contracts. Zero live external LLM network requests are allowed in unit tests.
