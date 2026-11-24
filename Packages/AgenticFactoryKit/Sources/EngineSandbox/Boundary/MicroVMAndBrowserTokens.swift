// ABOUTME: EngineSandbox/Boundary/MicroVMAndBrowserTokens.swift
// ROLE: Константы образов Linux Micro-VM (VirtioFS/OverlayFS), политики Split-Horizon браузера, лимитов DOM-санитайзера и карантина скачиваний.
// BOUNDARIES: Запрещены импорты WebKit/AppKit/Virtualization и дублирование модификатора package внутри расширения.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Foundation
import Domain

package extension SandboxTokens {
    // MARK: - Ресурсы, пути и контрольные суммы контура Linux Micro-VM

    static let vmDirectoryName = "vm"
    static let microVMManifestFileName = "runtime-manifest.json"
    static let microVMKernelFileName = "vmlinuz"
    static let microVMInitramfsFileName = "initramfs.cpio.gz"
    static let microVMRootfsFileName = "rootfs.img"
    static let microVMOverlaysFolderName = "overlays"
    static let microVMOverlayUpperFolderName = "upper"
    static let microVMOverlaySnapshotPrefix = "snapshot-"
    static let microVMStagingFolderPrefix = ".staging-"
    static let microVMDownloadChunkBytes: Int = 65536
    static let microVMStatusStreamBufferCapacity: Int = 32
    static let microVMDefaultCPUCount: Int = 2
    static let microVMDefaultMemoryBytes: UInt64 = 536_870_912
    static let microVMGuestAgentVsockPort: UInt32 = 10240
    static let microVMDefaultIdleTimeoutSeconds: TimeInterval = 300
    static let microVMWorkspaceMountTag = "coop_workspace"
    static let microVMOverlayUpperMountTag = "coop_overlay_upper"
    static let microVMGuestWorkspaceMountPath = "/mnt/workspace"
    static let microVMKernelCommandLine = "console=hvc0 root=/dev/vda ro quiet panic=-1"
    static let microVMDispatchQueueLabelPrefix = "com.mcp-coop.sandbox.microvm."
    static let microVMFrameHeaderByteCount: Int = 4
    static let microVMMaxFramePayloadBytes: Int = 16_777_216
    static let microVMSocketPollSliceMilliseconds: Int32 = 50
    static let microVMDefaultImageVersion = "2026.11.1-alpine-arm64"
    static let microVMDefaultKernelDownloadURLString = "https://releases.mcp-coop.dev/microvm/2026.11.1-alpine-arm64/vmlinuz"
    static let microVMDefaultInitramfsDownloadURLString = "https://releases.mcp-coop.dev/microvm/2026.11.1-alpine-arm64/initramfs.cpio.gz"
    static let microVMDefaultRootfsDownloadURLString = "https://releases.mcp-coop.dev/microvm/2026.11.1-alpine-arm64/rootfs.img"
    static let microVMDefaultKernelExpectedSHA256 = "7f83b1657ff1fc53b92dc18148a1d65dfc2d4b1fa3d677284addd200126d9069"
    static let microVMDefaultInitramfsExpectedSHA256 = "3a6eb0790f39ac87c94f3856b2dd2c5d110e6811602261a9a923d3bb23adc8b7"
    static let microVMDefaultRootfsExpectedSHA256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"

    /// Возвращает директорию хранения образов и манифеста гостевой микро-VM `~/.mcp-coop/sandbox/vm`.
    static func microVMRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(vmDirectoryName, isDirectory: true)
    }

    /// Возвращает директорию эфемерных `OverlayFS`-слоёв тёплого пула `~/.mcp-coop/sandbox/vm/overlays`.
    static func microVMOverlaysRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        microVMRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(microVMOverlaysFolderName, isDirectory: true)
    }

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
    static let browserDefaultSubagentIndex: Int = 4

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
