# Security Policy

Security is a core design principle of **MCP COOP** — including its macOS Seatbelt profiles, Tier-2 Linux Micro-VM isolation, Anti-SSRF egress proxy, Zero-Secret gateway, Split-Horizon browser, and Keychain/DLP boundaries.

We appreciate responsible disclosure from security researchers and users.

---

## Supported Versions

Security fixes are applied to the latest `main` branch and the most recent Release build.

| Version | Supported |
| :--- | :---: |
| `main` / Latest Release | Yes |
| Older snapshots | No |

---

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub Issues or Discussions.**

Instead, report vulnerabilities privately using **GitHub Private Vulnerability Reporting**:

1. Navigate to the repository's **Security** tab on GitHub.
2. Click **Advisories** → **Report a vulnerability**.
3. Provide a clear description of the issue, impact, and minimal reproduction steps.

### What to Include
- Affected component (e.g., Seatbelt SBPL profile, Micro-VM boundary, Anti-SSRF proxy, Zero-Secret gateway, Browser sandbox, MCP transport, DLP/Keychain).
- macOS version and architecture (Apple Silicon / Intel).
- Proof-of-concept steps, commands, or minimal test case.
- Any suggested mitigation (optional).

---

## In-Scope Security Boundaries

We are particularly interested in reports affecting:
- **Sandbox Escapes:** Bypassing Tier-1 Seatbelt filesystem/network restrictions or Tier-2 Linux Micro-VM isolation.
- **Secret & Credential Leaks:** Exposing macOS Keychain keys, Zero-Secret bindings, or secrets bypassing `EvalSecretRedactor` / `OutputDLPScrubber`.
- **Network & Browser Isolation:** Bypassing Anti-SSRF loopback/private-IP blocks, egress domain allowlists, or Split-Horizon browser download/scheme restrictions.
- **Workspace Trust & Hooks:** Executing untrusted local `.mcp.json`, `hooks.json`, or unsigned hooks when a repository is marked untrusted.
- **Prompt Injection Escalation:** Indirect prompt injection leading to unauthorized tool execution or bypassing command permission gates.

---

## Disclosure & Response Process

- We aim to acknowledge new reports within **72 hours** and provide a status update once triaged.
- Please allow reasonable time to develop, verify, and ship a fix before any public disclosure.
- Credit will be given in release notes or the GitHub Security Advisory unless you prefer to remain anonymous.
