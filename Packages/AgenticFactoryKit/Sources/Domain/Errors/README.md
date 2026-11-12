# Domain / Errors

Declares exhaustive `Sendable` error enums for sandbox violations, tool execution failures, context graph validation issues, and LLM transport errors (`throws(DomainError)`). Errors carry structured diagnostic codes and metadata rather than hardcoded UI strings so `EngineRuntime` never depends on localization bundles. Human-readable translation of these error codes happens strictly inside `DesignSystem/Localization`.
