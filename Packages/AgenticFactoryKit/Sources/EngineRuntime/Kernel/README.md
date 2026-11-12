# EngineRuntime / Kernel

Houses the reentrancy-safe `AgentKernel` actor, granular turn cancellation registry, and resident subagent squad orchestrator (`Explorer`, `Implementer`, `Reviewer`, `Browser`). Manages session lifecycles (`Sleep`, `Working`, `Standby`, `Stopped`), checkpoint undo rollbacks, and deterministic `<subagent_memory_footprint>` synthesis. Bridges background execution events upward through `Domain` contracts.
