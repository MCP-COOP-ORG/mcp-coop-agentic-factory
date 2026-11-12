# Domain / Entities

Defines core `Sendable` business entities with stable identities, including projects, agent sessions, orchestrator/subagent manifests, LLM model descriptors, and quarantined artifacts. Types here expose `package` initializers and enforce domain invariants without persistence or serialization boilerplate leaking from storage layers. Keep view-specific presentation formatting out of entity definitions.
