# SystemHarness

Self-contained `nonisolated` target encapsulating the built-in system prompts, default AAIF orchestrator/subagent manifests, slash command definitions, and topology compilers. It bundles static markdown and JSON assets via SwiftPM `Bundle.module` so zero raw prompt strings are hardcoded in Swift source files. Higher-level runtime modules consume compiled topologies through contracts defined in `Domain`.
