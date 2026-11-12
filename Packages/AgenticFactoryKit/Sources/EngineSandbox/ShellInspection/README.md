# EngineSandbox / ShellInspection

Contains the sub-millisecond deterministic shell command lexer and AST risk analyzer used before process execution. It classifies pipelines, redirections, subshells, and destructive flags to drive the four-tier `Local Permissions` gate without LLM latency. Pure lexical and structural analysis lives here with zero external process spawning.
