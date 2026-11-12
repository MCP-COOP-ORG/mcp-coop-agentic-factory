# EngineSandbox / Seatbelt

Generates least-privilege macOS Seatbelt SBPL profiles, strips sensitive host environment variables, and runs child processes with streaming output caps and timeouts. Subagent roles receive tailored filesystem policies (such as read-only project access for `Explorer` and `Reviewer`). Direct unsandboxed `Process` execution outside this module is forbidden.
