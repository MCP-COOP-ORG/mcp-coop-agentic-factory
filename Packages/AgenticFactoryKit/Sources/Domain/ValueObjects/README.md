# Domain / ValueObjects

Stores immutable `Sendable` value types modeling cognitive graph nodes (`[THK]`, `[DEC]`, `[EXC]`), ReAct tool schemas, unified file diffs, AST symbol descriptors, telemetry snapshots, and sandbox permissions. Value objects are compared structurally (`Equatable`, `Hashable`) and safely cross actor boundaries without copying mutable state. Do not place stateful managers or actors in this directory.
