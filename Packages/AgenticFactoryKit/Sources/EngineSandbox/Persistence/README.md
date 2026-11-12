# EngineSandbox / Persistence

Manages local persistence under `~/.mcp-coop/`, including per-agent append-only `JSONL` session event ledgers, OTel token telemetry logs, `SHA-256` large-blob stores, `0o600` quarantined artifacts, and profile/project/model JSON catalogs. Stores use actor isolation or `Synchronization.Mutex` for crash-safe concurrent access. Keychain secrets are delegated to `PlatformServices/Keychain`.
