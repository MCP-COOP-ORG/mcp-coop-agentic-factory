# EngineRuntime / Execution

Implements the autonomous ReAct loop runner, the `[THK] ⇄ [DEC] → [EXC]` cognitive state-graph executor, the `Foreman` loop-regression gate, and all sandboxed coding/context/browser tool executors. Tool argument decoding, smart path fallbacks, and permission gates are enforced before touching `EngineSandbox`. Keep wire-level HTTP codecs out of this folder.
