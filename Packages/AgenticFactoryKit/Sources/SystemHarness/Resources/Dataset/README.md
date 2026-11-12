# SystemHarness / Resources / Dataset

Stores bundled Markdown system instructions and JSON manifest datasets for the main orchestrator (`[MA]`), resident subagents (`Explorer`, `Implementer`, `Reviewer`, `Browser`), and built-in slash commands. Keeping these artifacts as structured files preserves clean prompt auditing and deterministic KV-cache prefixes. Never embed user-mutable workspace overrides in this read-only dataset.
