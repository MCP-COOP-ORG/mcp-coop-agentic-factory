# EngineContext / GraphScanner

Implements multi-root `.context/` discovery, strict zero-fallback YAML frontmatter parsing, 4-contour graph integrity validation (`missingSourceFile`, `brokenRelation`, `untrackedProjectFile`, `indexDrift`), and token weight estimation. Produces immutable `ContextGraphSnapshot` models defined in `Domain`. No LLM calls or UI formatting belong here.
