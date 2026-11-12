# EngineSandbox / NetworkGuard

Implements the loopback `HTTP/CONNECT` domain allowlist proxy and `PrivateIPRangeGuard` anti-SSRF filter blocking RFC1918, loopback, link-local, and cloud metadata IP ranges. Sandboxed child processes and external web sessions route outbound traffic through this guard. Domain allowlists are scoped per project and enforced at connection time.
