# EngineRuntime / LLM

Provides native `URLSession` SSE streaming clients, non-generative System One `Decisions API` clients (`0` output tokens), bidirectional OpenAI/Anthropic wire codecs, and the 3-contour `Rate-Limit Mode` throttle coordinator. Handles automatic primary-to-fallback model failover per cognitive slot (`[THK]`, `[DEC]`, `[EXC]`). All network parsing runs off the main thread.
