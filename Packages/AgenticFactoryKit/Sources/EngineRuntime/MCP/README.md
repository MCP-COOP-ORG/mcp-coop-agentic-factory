# EngineRuntime / MCP

Encapsulates `modelcontextprotocol/swift-sdk` (`internal import MCP`) behind `Domain` contracts, providing Seatbelt `Stdio` streaming transports, `Streamable HTTP` with `OAuth 2.1 + PKCE`, session pooling, and `Progressive Disclosure` (`<= 20` active tools). Maps `ToolAnnotations` to cognitive graph routing and workspace `MCP Roots`. Third-party `MCP` types must never leak into package signatures outside `EngineRuntime`.
