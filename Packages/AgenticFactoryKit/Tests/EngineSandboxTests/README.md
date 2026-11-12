# EngineSandboxTests

Tests `PathCanonicalizer` symlink/traversal defenses, Seatbelt SBPL profile generation, shell AST risk classification, anti-SSRF IP guards, sterile Git worktree diffs, and isolated `JSONL`/quarantine stores. Uses temporary `0o700` scratch directories per test instance to guarantee parallel test safety. Never mutates real user `~/.mcp-coop/` state during test runs.
