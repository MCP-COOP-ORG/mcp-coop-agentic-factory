# PlatformServices / Keychain

Implements `MacOSKeychainService` using the macOS `Security` framework to store and retrieve LLM API keys and MCP OAuth 2.1 tokens securely. Credentials never touch `UserDefaults`, plaintext JSON configs, or agent-accessible files. All operations conform to credential storage contracts in `Domain`.
