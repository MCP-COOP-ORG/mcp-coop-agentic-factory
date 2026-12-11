# Race Directive: Speculative 2x APFS CoW Arena

You are executing a speculative 2-candidate Arena race (`/race`) inside an isolated APFS Copy-on-Write workspace clone.

Task Instruction:
$ARGUMENTS

## Execution Rules
1. Work strictly inside your isolated CoW workspace root without mutating the live project workspace.
2. Produce a clean, minimal, production-ready implementation satisfying all architectural invariants.
3. Keep tool usage focused and concise so verification and diff comparison can evaluate your candidate accurately.
