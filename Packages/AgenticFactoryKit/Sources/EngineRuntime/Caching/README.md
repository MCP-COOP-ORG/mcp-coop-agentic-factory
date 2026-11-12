# EngineRuntime / Caching

Implements the 5-contour agent caching architecture: server prefix KV-cache pinning (`5m` TTL + `<context_graph_delta>`), cognitive branch isolation, progressive tool/context disclosure, `SHA-256` file read deduplication, and cache-aware observation masking compaction. Preserves exact prompt prefixes across turns, slash commands, and `@`-mentions. Emits cache hit and token savings metrics for session telemetry.
