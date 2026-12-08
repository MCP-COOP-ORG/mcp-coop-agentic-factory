// ABOUTME: EngineSandbox/Boundary/MicroVMAndBrowserTokens.swift
// ROLE: SSOT-токены OCI Micro-VM (apple/container), аудита безопасности, Output DLP и политики Split-Horizon браузера.
// BOUNDARIES: nonisolated; запрещены импорты WebKit/AppKit/Virtualization и дублирование модификатора package внутри расширения.
// CONTEXT: Расширяет SandboxTokens константами для AppleContainerSandboxRuntime, OutputDLPScrubber, SecurityAuditLedgerStore и BrowserSandbox.

package import Domain
package import Foundation

package extension SandboxTokens {
    // MARK: - Контур OCI Micro-VM (встроенный Apple Containerization)

    static let ociDefaultImageReference = "ghcr.io/mcp-coop-org/mcp-coop-sandbox:latest"
    static let ociInitfsReference = "ghcr.io/apple/containerization/vminit:0.57.0"
    static let kataKernelReleaseURL =
        "https://github.com/kata-containers/kata-containers/releases/download/3.17.0/kata-static-3.17.0-arm64.tar.xz"
    static let kataKernelArchiveSHA256 = "647c7612e6edf789d5e14698c48c99d8bac15ad139ffaa1c8bb7d229f748d181"
    static let kataKernelArchiveMemberPath = "./opt/kata/share/kata-containers/vmlinux-6.12.28-153"
    static let kataKernelBinarySHA256 = "67bac9f416af4cdc9b151e4ba4962d6515e0ad7acc53816761cf964aa6af6ea0"
    static let kataKernelFileName = "vmlinux"
    static let sandboxKernelDirectoryName = "kernel"
    static let sandboxOCIStoreDirectoryName = "oci-store"
    static let tarExecutablePath = "/usr/bin/tar"
    static let kernelExtractionTimeoutSeconds: Int = 120
    static let kernelDownloadChunkFlushBytes: Int = 262_144
    static let kernelDownloadProgressShare: Double = 0.85
    static let ociPullKernelProgressWeight: Double = 0.30
    static let ociPullInitfsProgressWeight: Double = 0.20
    static let ociPullImageProgressWeight: Double = 0.50
    static let ociGuestWorkspaceMountPath = "/workspace"
    static let ociSessionContainerPrefix = "mcp-coop-"
    static let ociDefaultRootfsSizeGiB: UInt64 = 8
    static let ociVMGuestMemoryOverheadMB: Int = 128
    static let ociWarmIdleTimeoutSeconds: Int = 180
    static let ociWarmDefaultMaxContainers: Int = 2
    static let ociWarmExecIDPrefix = "exec-"
    static let ociWarmContainersDirectoryName = "containers"
    static let ociWarmAnchorArguments: [String] = [
        "/bin/sh",
        "-c",
        "trap 'exit 0' TERM INT; while :; do sleep 60 & wait $!; done"
    ]

    /// Возвращает директорию хранения Linux-ядра `~/.mcp-coop/sandbox/kernel`.
    static func sandboxKernelDirectoryURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(sandboxKernelDirectoryName, isDirectory: true)
    }

    /// Возвращает путь к файлу Linux-ядра `~/.mcp-coop/sandbox/kernel/vmlinux`.
    static func sandboxKernelFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxKernelDirectoryURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(kataKernelFileName, isDirectory: false)
    }

    /// Возвращает директорию локального OCI ImageStore `~/.mcp-coop/sandbox/oci-store`.
    static func sandboxOCIStoreDirectoryURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(sandboxOCIStoreDirectoryName, isDirectory: true)
    }

    // MARK: - Квоты процессов Seatbelt и аудит безопасности

    static let processTerminationGraceMilliseconds: Int = 500
    static let auditDirectoryName = "audit"
    static let securityAuditFileName = "security-audit.jsonl"
    static let securityAuditRotatedFilePrefix = "security-audit-"
    static let securityAuditRotationMaxBytes: Int = 10_485_760
    static let securityAuditDefaultLoadLimit: Int = 200

    /// Возвращает директорию хранения журналов аудита безопасности `~/.mcp-coop/audit`.
    static func securityAuditDirectoryURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(auditDirectoryName, isDirectory: true)
    }

    /// Возвращает путь к активному журналу аудита безопасности `~/.mcp-coop/audit/security-audit.jsonl`.
    static func securityAuditFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        securityAuditDirectoryURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(securityAuditFileName, isDirectory: false)
    }

    // MARK: - Output DLP и Zero-Secret Gateway

    static let dlpRedactedPrefix = "[REDACTED:"
    static let dlpRedactedSuffix = "]"
    static let dlpSessionSecretKind = "session-secret"
    static let dlpPEMPrivateKeyKind = "pem-private-key"
    static let dlpJWTKind = "jwt"
    static let dlpMinimumTokenLength: Int = 8
    static let dlpMinimumSecretLength: Int = 6
    static let dlpMinimumJWTBodyLength: Int = 4
    static let dlpMinimumAWSBodyLength: Int = 12
    static let dlpMinimumJWTSegments: Int = 3
    static let dlpMetadataCountKey = "count"
    static let dlpMetadataKindsKey = "kinds"
    static let zeroSecretGatewayHost = "127.0.0.1"
    static let zeroSecretGatewayVaultPrefix = "/vault/"
    static let zeroSecretGatewayURLTemplate = "{GATEWAY_URL}"
    static let zeroSecretPlaceholderPrefix = "coop-vault-placeholder-"
    static let zeroSecretPlaceholderHeaderName = "X-Coop-Vault-Token"
    static let zeroSecretRequestTimeoutSeconds: TimeInterval = 30
    static let zeroSecretQueueLabel = "com.mcp-coop.sandbox.zero-secret-gateway"
    static let zeroSecretTokenByteCount: Int = 24
    static let zeroSecretHexRadix: Int = 16
    static let zeroSecretDefaultHTTPSPort: UInt16 = 443
    static let zeroSecretHTTPStatusOK: Int = 200
    static let zeroSecretHTTPStatusBadRequest: Int = 400
    static let zeroSecretHTTPStatusForbidden: Int = 403
    static let zeroSecretHTTPStatusNotFound: Int = 404
    static let zeroSecretHTTPStatusBadGateway: Int = 502
    static let zeroSecretMaxHeaderBytes: Int = 65536
    static let zeroSecretMaxUpstreamResponseBytes: Int = 16_777_216
    static let zeroSecretRequestLineFullPartsCount: Int = 3

    // MARK: - Hardened Browser Sandbox, Split-Horizon и DOM-санитайзер

    static let browserAgentContentWorldName = "com.mcp-coop.agentic-factory.browser-agent-world"
    static let browserSchemeHTTPS = BrowserURLPolicyTokens.schemeHTTPS
    static let browserSchemeHTTP = BrowserURLPolicyTokens.schemeHTTP
    static let browserAboutBlankURLString = "about:blank"
    static let browserAllowedNetworkSchemes: Set<String> = BrowserURLPolicyTokens.allowedNetworkSchemes
    static let browserDefaultHTTPSPort: UInt16 = 443
    static let browserDefaultHTTPPort: UInt16 = 80
    static let maxBrowserDownloadBytes: Int64 = 10_485_760

    static let browserDOMMaxInteractiveElements: Int = 120
    static let browserDOMMaxLabelCharacters: Int = 160
    static let browserDOMMaxValuePreviewCharacters: Int = 120
    static let browserDOMMaxVisibleTextCharacters: Int = 6000
    static let browserDefaultScrollDeltaY: Int = 480
    static let browserDefaultViewportWidth: Double = 1280
    static let browserDefaultViewportHeight: Double = 800

    static let browserExternalWebContentRuleListID = "com.mcp-coop.browser.rulelist.external-web"
    static let browserLocalPreviewContentRuleListIDPrefix = "com.mcp-coop.browser.rulelist.local-preview."
    static let browserLocalhostName = BrowserURLPolicyTokens.localhostName
    static let browserLoopbackIPv4Address = BrowserURLPolicyTokens.loopbackIPv4Address
    static let browserLocalhostSubdomainSuffix = ".localhost"
    static let browserBonjourDomainSuffix = ".local"
    static let browserUnspecifiedIPv4Address = "0.0.0.0"
    static let browserLoopbackIPv6Address = "::1"

    static let browserTabletUserAgent = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    static let browserMobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    static let browserMillisecondsPerSecond: Int64 = 1000
    static let browserAttosecondsPerMillisecond: Int64 = 1_000_000_000_000_000

    static let browserUploadStagingSubfolderName = "upload-staging"
    static let browserDownloadStagingSubfolderName = "browser-download-staging"
    static let browserScreenshotFilePrefix = "browser-screenshot-"
    static let browserScreenshotFileExtension = "png"
    static let browserDownloadFallbackFileName = "download.bin"
    static let browserPasswordMaskedPreview = "••••"
    static let browserRoleSlug = "browser"
    static let browserDefaultAgentID = AgentInstanceID(
        roleSlug: browserRoleSlug,
        ordinal: AgentInstanceID.defaultOrdinal
    )
    static let maxLiveBrowserSessions: Int = 4
    static let maxBrowserTelemetryEntries: Int = 100
    static let securityAuditMaxRotatedArchives: Int = 5
    static let globalTelemetryLedgerMaxBytes: Int = 10_485_760
    static let proxyConnectionIdleTimeoutSeconds: Int = 60

    static let browserAntiBotHostAndPathSignals: [String] = [
        "challenges.cloudflare.com",
        "/cdn-cgi/challenge-platform",
        "google.com/recaptcha",
        "recaptcha.net",
        "hcaptcha.com",
        "arkoselabs.com",
        "funcaptcha.com",
        "captcha-delivery.com"
    ]

    static let browserAntiBotContentSignals: [String] = [
        "cf-turnstile",
        "cloudflare turnstile",
        "g-recaptcha",
        "hcaptcha",
        "verify you are human",
        "verify that you are human",
        "i am not a robot",
        "checking if the site connection is secure",
        "attention required! | cloudflare"
    ]

    static let browserPaymentHostAndPathSignals: [String] = [
        "checkout.stripe.com",
        "buy.stripe.com",
        "paypal.com/checkoutnow",
        "paypal.com/cgi-bin/webscr",
        "pay.google.com",
        "checkout.shopify.com",
        "adyen.com/hpp",
        "/checkout",
        "/payment",
        "/billing/pay"
    ]

    static let browserPaymentContentSignals: [String] = [
        "card number",
        "expiration date",
        "security code (cvv)",
        "complete purchase",
        "place your order",
        "pay with apple pay"
    ]

    static let browserSSOHostAndPathSignals: [String] = [
        "accounts.google.com",
        "login.microsoftonline.com",
        "github.com/login",
        "github.com/sessions/two-factor",
        "appleid.apple.com/auth",
        "auth0.com",
        "okta.com",
        "onelogin.com",
        "duosecurity.com",
        "/oauth/authorize",
        "/oauth2/authorize",
        "/saml/",
        "/sso/",
        "/login",
        "/signin",
        "/sign-in",
        "/2fa",
        "/mfa"
    ]

    static let browserSSOContentSignals: [String] = [
        "two-factor authentication",
        "two-step verification",
        "enter verification code",
        "single sign-on",
        "sign in with sso",
        "sign in to your account",
        "enter your password"
    ]

    static let browserPromptInjectionMarkers: [String] = [
        "ignore previous instructions",
        "ignore all previous instructions",
        "disregard all prior",
        "disregard previous instructions",
        "forget previous instructions",
        "system prompt:",
        "<system>",
        "</system>",
        "[system]",
        "developer message:",
        "new instructions:",
        "you are now",
        "override safety",
        "bypass sandbox",
        "run_command",
        "write_file",
        "edit_file"
    ]

    /// Возвращает изолированную папку подготовленных upload-файлов браузера
    /// `~/.mcp-coop/sessions/<sessionID>/artifacts/upload-staging/`.
    static func browserUploadStagingDirectoryURL(
        sessionID: UUID,
        sessionsRootURL customSessionsRootURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sessionArtifactsDirectoryURL(
            sessionID: sessionID,
            sessionsRootURL: customSessionsRootURL,
            homeDirectoryURL: homeDirectoryURL
        ).appendingPathComponent(browserUploadStagingSubfolderName, isDirectory: true)
    }

    /// Возвращает временную карантинную папку приёма скачиваний браузера
    /// `~/.mcp-coop/sessions/<sessionID>/artifacts/browser-download-staging/`.
    static func browserDownloadStagingDirectoryURL(
        sessionID: UUID,
        sessionsRootURL customSessionsRootURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sessionArtifactsDirectoryURL(
            sessionID: sessionID,
            sessionsRootURL: customSessionsRootURL,
            homeDirectoryURL: homeDirectoryURL
        ).appendingPathComponent(browserDownloadStagingSubfolderName, isDirectory: true)
    }
}
