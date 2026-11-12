# EngineSandbox / Boundary

Enforces filesystem confinement via `realpath` canonicalization (`PathCanonicalizer`), protected path policies (`.git/hooks`, `.agents`, `.env*`), sterile `/usr/bin/git` runners, Git worktrees, and APFS Copy-on-Write (`clonefile`) shadow snapshots. Every file or diff operation requested by an agent must pass through this boundary first. Symlink escapes and path traversals are deterministically rejected here.
