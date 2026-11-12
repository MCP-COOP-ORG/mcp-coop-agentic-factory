# SystemHarness / Compiler

Houses pure topology and system-prompt compilers that assemble declarative `[THK] ⇄ [DEC] → [EXC]` state graphs and role-scoped subagent instructions from loaded datasets. Output structures are deterministic to preserve server-side prefix KV caching across turns. Runtime session state and network calls are strictly excluded from this folder.
