//
//  SandboxTokens.swift
//  MCP Coop: Agentic Factory
//  Core/Sandbox/Boundary
//  Единый реестр системных констант, лимитов, путей и ключей окружения для песочницы, границ файловой системы и хранилища сессий (Zero Magic Numbers & Strings / Sendable / DRY)
//

import CryptoKit
import Foundation

/// Централизованный реестр непереводимых системных констант, числовых порогов и общих инфраструктурных утилит песочницы (`AC-1 .. AC-10` / 100% DRY).
nonisolated public enum SandboxTokens: Sendable {
    // MARK: - Иерархия скрытого профиля ~/.mcp-coop/ по отраслевому стандарту (AC-1, AC-4, AC-7)

    public static let pathSeparator = "/"
    public static let userProfileRootFolderName = ".mcp-coop"
    public static let configFolderName = "config"
    public static let projectsFolderName = "projects"
    public static let pluginsFolderName = "plugins"
    public static let logsFolderName = "logs"
    public static let sandboxFolderName = "sandbox"
    public static let vmDirectoryName = "vm"
    public static let shadowFolderName = "shadow"
    public static let profilesFolderName = "profiles"
    public static let scratchFolderName = "scratch"
    public static let worktreesFolderName = "worktrees"
    public static let sessionsFolderName = "sessions"
    public static let blobsFolderName = "blobs"
    public static let artifactsFolderName = "artifacts"
    public static let checkpointsFolderName = "checkpoints"
    public static let checkpointsManifestFileName = "checkpoints.json"
    public static let sandboxHomeSubfolderName = ".sandbox-home"
    public static let contextDirectoryName = ".context"
    public static let contextIndexFileName = "index.md"
    public static let configFileName = "config.json"
    public static let mcpConfigFileName = "mcp_config.json"
    public static let dotMCPConfigFileName = ".mcp.json"
    public static let hooksConfigFileName = "hooks.json"
    public static let pluginManifestFileName = "plugin.json"
    public static let modelsConfigFileName = "models.json"
    public static let agentsConfigFileName = "agents.json"
    public static let defaultSceneStateConfigFileName = "workspace-scene-state.json"
    public static let keychainLLMServiceName = "com.mcp-coop.agentic-factory.llm-keys"
    public static let keychainMCPServiceName = "com.mcp-coop.agentic-factory.mcp-secrets"
    public static let keychainMCPAccountSeparator = "::"
    public static let oauthAccessTokenSecretKey = "__oauth_access_token__"
    public static let oauthRefreshTokenSecretKey = "__oauth_refresh_token__"

    // MARK: - Пороги и таймауты живого MCP-рантайма (SDD AC-1, AC-2, AC-6)

    /// Максимальное число MCP-инструментов для прямой (`Eager`) инжекции полных JSON-схем (`<= 20` — `AC-6`).
    public static let mcpEagerToolsLimit: Int = 20
    /// Таймаут установки соединения и `initialize` рукопожатия MCP-сервера (`15 000 мс`).
    public static let mcpHandshakeTimeoutMilliseconds: Int = 15_000
    /// Таймаут вызова `tools/call` или чтения `resources/read` (`30 000 мс`).
    public static let mcpToolCallTimeoutMilliseconds: Int = 30_000
    /// Максимальное число хранимых строк диагностики `stderr` для одного локального `Stdio` MCP-сервера.
    public static let mcpStderrRingBufferMaxLines: Int = 40
    /// Грейс-период в миллисекундах между `SIGTERM` и `SIGKILL` при остановке долгоживущего MCP-подпроцесса.
    public static let mcpProcessShutdownGraceMilliseconds: Int = 400
    /// Интервал опроса завершения MCP-подпроцесса в миллисекундах перед принудительным `SIGKILL`.
    public static let mcpProcessTerminationPollMilliseconds: Int = 25
    /// Wildcard-токен разрешения исходящих сетевых хостов в профиле Seatbelt для MCP-серверов.
    public static let wildcardHostname = "*"

    // MARK: - Каталоги и файлы обнаружения харнеса (`Global` + `Local` — AC-1, AC-2, AC-3, AC-4)

    public static let agentsHiddenFolderName = ".agents"
    public static let agentSingularHiddenFolderName = ".agent"
    public static let claudeHiddenFolderName = ".claude"
    public static let claudePluginFolderName = ".claude-plugin"
    public static let rulesFolderName = "rules"
    public static let skillsFolderName = "skills"
    public static let scriptsFolderName = "scripts"
    public static let referencesFolderName = "references"
    public static let hooksFolderName = "hooks"
    public static let agentsMarkdownFileName = "AGENTS.md"
    public static let claudeMarkdownFileName = "CLAUDE.md"
    public static let geminiMarkdownFileName = "GEMINI.md"
    public static let skillMarkdownFileName = "SKILL.md"
    public static let markdownFileExtension = "md"
    public static let appBundlePathExtension = "app"

    // MARK: - Форматы имён файлов сессий и блобов (AC-7)

    public static let sessionManifestFileName = "manifest.json"
    public static let agentEventsFilePrefix = "events-"
    public static let jsonFileExtension = "json"
    public static let jsonlFileExtension = "jsonl"
    public static let blobFileExtension = "blob"
    public static let newlineByte: UInt8 = 0x0A
    public static let tempDirectoryPrefix = "mcp-coop-session-"
    public static let telemetryDirectoryName = "telemetry"
    public static let telemetryGlobalLedgerFileName = "token-ledger.jsonl"
    public static let sessionTelemetryFilePrefix = "telemetry-"
    public static let sessionTelemetryFileExtension = ".jsonl"

    // MARK: - Права доступа и числовые лимиты (Zero Magic Numbers)

    /// Строгие POSIX-права `0o700` (`rwx------`) для `Scratch` и сессионных папок (`AC-1`).
    public static let ownerOnlyDirectoryPermissions: Int = 0o700
    /// Строгие POSIX-права `0o600` (`rw-------` без бита исполнения `+x`) для файлов в карантине `artifacts/` (`AC-3`, `AC-4`).
    public static let ownerOnlyFilePermissions: Int = 0o600
    /// Максимальный допустимый размер одного прикрепляемого или инжестируемого файла артефакта (`10 MB` — `AC-4`).
    public static let maxArtifactAttachmentBytes: Int = 10_485_760
    /// Максимальный размер текстового вложения (`64 KB`), включаемого inline в контекст промпта к LLM (`AC-6`).
    public static let maxInlineAttachmentPromptBytes: Int = 65_536
    /// Порог размера текста (`64 KB`), свыше которого данные выносятся в `blobs/<sha256>.blob` (`AC-7`).
    public static let inlineBlobThresholdBytes: Int = 65_536
    /// Максимальная длина текстового превью при выносе крупного блоба.
    public static let previewMaxCharacters: Int = 256
    /// Интервал в символах (`512`) для инкрементального сохранения потокового ответа в `events-<agentCode>.jsonl` (`AC-9`).
    public static let streamingPersistenceCheckpointCharacterInterval: Int = 512
    /// Максимальная длина автоматически формируемого заголовка сессии по первому промпту (`AC-6`).
    public static let sessionAutoTitleMaxCharacters: Int = 48
    /// Количество миллисекунд в одной секунде для расчёта длительности процессов (`AC-5`).
    public static let millisecondsPerSecondCount: Int = 1_000
    /// Количество миллисекунд в одной минуте для расчёта длительности процессов (`AC-5`).
    public static let millisecondsPerMinuteCount: Int = 60_000
    /// Порог в миллисекундах (`10 000 мс`), до которого отображаются десятые доли секунды (`1.4s` — `AC-5`).
    public static let fractionalDurationThresholdMilliseconds: Int = 10_000
    /// Количество миллисекунд в одной десятой доли секунды (`100 мс` — `AC-5`).
    public static let millisecondsPerTenthOfSecond: Int = 100
    /// Минимальная длительность шага процесса в миллисекундах (`1 мс` — `AC-5`).
    public static let minimumDurationMilliseconds: Int = 1
    /// Количество секунд в одной минуте для расчёта компактного относительного времени (`AC-6`).
    public static let secondsPerMinute: Int = 60
    /// Количество минут в одном часе для расчёта компактного относительного времени (`AC-6`).
    public static let minutesPerHour: Int = 60
    /// Количество часов в одних сутках для расчёта компактного относительного времени (`AC-6`).
    public static let hoursPerDay: Int = 24
    /// Количество суток в одной неделе для расчёта компактного относительного времени (`AC-6`).
    public static let daysPerWeek: Int = 7
    /// Таймаут по умолчанию для изолированного процесса или хука (`10 000 мс`).
    public static let defaultProcessTimeoutMilliseconds: Int = SandboxCommandSpec.defaultTimeoutMilliseconds
    /// Ёмкость кольцевого буфера подписчиков `AgentEventBus` (`256` событий — `AC-8`).
    public static let eventBusBufferCapacity: Int = 256
    /// Максимальный размер файла (`1 MB`) для подсчёта строк диффа в памяти без риска зависания (`AC-4`).
    public static let maxDiffableFileBytes: Int = 1_048_576
    /// Размер префикса файла (`8 KB`) для быстрой проверки на бинарность по `NUL`-байту (`AC-4`).
    public static let binaryCheckSampleBytes: Int = 8_192
    /// Нулевой байт (`0x00`) для детекции бинарных файлов и парсинга `git -z` вывода (`AC-4`).
    public static let nulByte: UInt8 = 0x00

    // MARK: - Безопасные аргументы и ключи окружения Git (2026 Safe Git Scanner — AC-4)

    public static let gitDirectoryName = ".git"
    public static let globalGitConfigFileName = ".gitconfig"
    public static let xdgGitConfigSubpath = ".config/git/config"
    public static let envKeyGitTerminalPrompt = "GIT_TERMINAL_PROMPT"
    public static let envKeyGitConfigNoSystem = "GIT_CONFIG_NOSYSTEM"
    public static let envKeyGitAuthorName = "GIT_AUTHOR_NAME"
    public static let envKeyGitAuthorEmail = "GIT_AUTHOR_EMAIL"
    public static let envKeyGitCommitterName = "GIT_COMMITTER_NAME"
    public static let envKeyGitCommitterEmail = "GIT_COMMITTER_EMAIL"
    public static let gitDisabledFlagValue = "0"
    public static let gitEnabledFlagValue = "1"
    public static let gitFlagNoOptionalLocks = "--no-optional-locks"
    public static let gitFlagConfigOverride = "-c"
    public static let gitConfigDisableFSMonitor = "core.fsmonitor=false"
    public static let gitConfigDisableExternalDiff = "diff.external="
    public static let gitConfigCatPager = "core.pager=cat"
    public static let gitFlagRepositoryPath = "-C"
    public static let gitSubcommandWorktree = "worktree"
    public static let gitWorktreeActionAdd = "add"
    public static let gitWorktreeActionRemove = "remove"
    public static let gitWorktreeActionPrune = "prune"
    public static let gitWorktreeFlagDetach = "--detach"
    public static let gitWorktreeFlagForce = "--force"
    public static let gitSubcommandRevParse = "rev-parse"
    public static let gitFlagAbbrevRef = "--abbrev-ref"
    public static let gitSubcommandSymbolicRef = "symbolic-ref"
    public static let gitFlagShortRef = "--short"
    public static let gitHeadRefLiteral = "HEAD"
    public static let gitFallbackDefaultBranchName = "main"
    public static let gitSubcommandStatus = "status"
    public static let gitFlagPorcelainV1 = "--porcelain=v1"
    public static let gitFlagNullTerminated = "-z"
    public static let gitFlagUntrackedAll = "-uall"
    public static let gitSubcommandDiff = "diff"
    public static let gitSubcommandShow = "show"
    public static let gitSubcommandCheckout = "checkout"
    public static let gitSubcommandRm = "rm"
    public static let gitFlagNumstat = "--numstat"
    public static let gitFlagCached = "--cached"
    public static let gitFlagForceShort = "-f"
    public static let gitFlagIgnoreUnmatch = "--ignore-unmatch"
    public static let gitFlagUnifiedZero = "--unified=0"
    public static let gitPathspecSeparator = "--"
    public static let gitRevisionSeparator = ":"
    public static let gitIndexObjectPrefix = ":"
    public static let gitUnifiedHunkHeaderPrefix = "@@"
    public static let gitUnifiedOldRangePrefix: Character = "-"
    public static let gitUnifiedNewRangePrefix: Character = "+"
    public static let gitUnifiedRangeCountSeparator: Character = ","
    public static let newlineCharacter: Character = "\n"
    public static let carriageReturnCharacter: Character = "\r"
    public static let spaceCharacter: Character = " "
    public static let gitBinaryNumstatMarker = "-"
    public static let gitStatusUntrackedCode = "??"
    public static let gitStatusIgnoredCode = "!!"
    public static let gitStatusAddedChar: Character = "A"
    public static let gitStatusDeletedChar: Character = "D"
    public static let gitStatusRenamedChar: Character = "R"
    public static let gitStatusCopiedChar: Character = "C"
    public static let gitPorcelainEntryMinLength: Int = 3
    public static let gitPorcelainPathOffset: Int = 3
    public static let gitNumstatColumnsCount: Int = 3
    public static let gitSubcommandLog = "log"
    public static let gitSubcommandForEachRef = "for-each-ref"
    public static let gitFlagSymbolicFullName = "--symbolic-full-name"
    public static let gitFlagVerify = "--verify"
    public static let gitFlagNot = "--not"
    public static let gitFlagRemotes = "--remotes"
    public static let gitFlagCountOne = "--count=1"
    public static let gitRefsRemotesPrefix = "refs/remotes"
    public static let gitUpstreamRefExpression = "@{u}"
    public static let gitUpstreamRangeToHead = "@{u}..HEAD"
    public static let gitUnpushedCommitsMaxCountFlag = "--max-count=50"
    public static let gitUnpushedLogFormatFlag = "--format=%x1e%H%x1f%h%x1f%ct%x1f%s"
    public static let gitLogRecordSeparator: Character = "\u{001E}"
    public static let gitLogFieldSeparator: Character = "\u{001F}"
    public static let gitLogHeaderFieldsCount: Int = 4
    public static let gitSubcommandPush = "push"
    public static let gitFlagPorcelain = "--porcelain"
    public static let gitFlagSetUpstream = "--set-upstream"
    public static let gitDefaultRemoteOrigin = "origin"
    public static let gitDisallowedOptionPrefix = "-"
    public static let gitConfigProtocolAllowUser = "protocol.allow=user"
    public static let gitConfigSafeBatchSSHCommand = "core.sshCommand=/usr/bin/ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
    public static let envKeySSHAuthSock = "SSH_AUTH_SOCK"
    public static let snapshotNameSeparator = "-"

    private static let millisecondsPerSecond: Int64 = 1_000
    private static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000
    private static let hexDigits: [Character] = Array("0123456789abcdef")
    private static let highNibbleShift: UInt8 = 4
    private static let lowNibbleMask: UInt8 = 0x0F
    private static let hexCharactersPerByte: Int = 2

    // MARK: - Системные бинарники и Seatbelt (AC-4, AC-5)

    public static let sandboxExecBinaryPath = "/usr/bin/sandbox-exec"
    public static let gitBinaryPath = "/usr/bin/git"
    public static let seatbeltProfileFlag = "-p"

    /// Разрешённые системные директории только для чтения (`file-read*`) внутри `Seatbelt`-профиля (`AC-5`).
    public static let seatbeltReadOnlySystemSubpaths: [String] = [
        "/System",
        "/usr/lib",
        "/usr/bin",
        "/bin",
        "/sbin",
        "/usr/share",
        "/private/var/db/timezone",
        "/private/etc",
        "/private/var/select",
        "/Library/Preferences",
        "/Library/Developer",
        "/Applications/Xcode.app",
        "/opt/homebrew",
        "/usr/local",
        "/dev"
    ]

    /// Курируемый минимальный белый список системных Mach-сервисов для работы `zsh`, `git`, `swift`, `xcodebuild` и резолвинга DNS внутри Seatbelt (`AC-11` / `OWASP ASI05`).
    public static let seatbeltAllowedMachServiceNames: [String] = [
        "com.apple.system.logger",
        "com.apple.system.notification_center",
        "com.apple.trustd",
        "com.apple.trustd.agent",
        "com.apple.system.opendirectoryd.libinfo",
        "com.apple.system.opendirectoryd.membership",
        "com.apple.system.DirectoryService.libinfo_v1",
        "com.apple.bsd.dirhelper",
        "com.apple.CoreServices.coreservicesd",
        "com.apple.FSEvents",
        "com.apple.distributed_notifications@Uv3",
        "com.apple.SystemConfiguration.configd",
        "com.apple.SystemConfiguration.DNSConfiguration",
        "com.apple.dnssd.service"
    ]

    /// Явно заблокированные высокорисковые XPC и Mach-сервисы macOS (буфер обмена `pbpaste`/`pbcopy`, `LaunchServices`/`open`, `AppleEvents` и демоны связки ключей — `AC-11` / `OWASP ASI05`).
    public static let seatbeltDeniedMachServiceNames: [String] = [
        "com.apple.pasteboard.1",
        "com.apple.coreservices.launchservicesd",
        "com.apple.coreservices.appleevents",
        "com.apple.SecurityServer",
        "com.apple.securityd.xpc"
    ]

    // MARK: - Ресурсы, пути и контрольные суммы контура Micro-VM (AC-1, AC-2, AC-3, AC-4)

    public static let microVMManifestFileName = "runtime-manifest.json"
    public static let microVMKernelFileName = "vmlinuz"
    public static let microVMInitramfsFileName = "initramfs.cpio.gz"
    public static let microVMRootfsFileName = "rootfs.img"
    public static let microVMOverlaysFolderName = "overlays"
    public static let microVMOverlayUpperFolderName = "upper"
    public static let microVMOverlaySnapshotPrefix = "snapshot-"
    public static let microVMStagingFolderPrefix = ".staging-"
    public static let microVMDownloadChunkBytes: Int = 65_536
    public static let microVMStatusStreamBufferCapacity: Int = 32
    public static let microVMDefaultCPUCount: Int = 2
    public static let microVMDefaultMemoryBytes: UInt64 = 536_870_912
    public static let microVMGuestAgentVsockPort: UInt32 = 10_240
    public static let microVMDefaultIdleTimeoutSeconds: TimeInterval = 300
    public static let microVMWorkspaceMountTag = "coop_workspace"
    public static let microVMOverlayUpperMountTag = "coop_overlay_upper"
    public static let microVMGuestWorkspaceMountPath = "/mnt/workspace"
    public static let microVMGuestOverlayUpperMountPath = "/mnt/overlay-upper"
    public static let microVMKernelCommandLine = "console=hvc0 root=/dev/vda ro quiet panic=-1"
    public static let microVMDispatchQueueLabelPrefix = "com.mcp-coop.sandbox.microvm."
    public static let microVMFrameHeaderByteCount: Int = 4
    public static let microVMMaxFramePayloadBytes: Int = 16_777_216
    public static let microVMSocketPollSliceMilliseconds: Int32 = 50
    public static let microVMDefaultImageVersion = "2026.11.1-alpine-arm64"
    public static let microVMDefaultKernelDownloadURLString = "https://releases.mcp-coop.dev/microvm/2026.11.1-alpine-arm64/vmlinuz"
    public static let microVMDefaultInitramfsDownloadURLString = "https://releases.mcp-coop.dev/microvm/2026.11.1-alpine-arm64/initramfs.cpio.gz"
    public static let microVMDefaultRootfsDownloadURLString = "https://releases.mcp-coop.dev/microvm/2026.11.1-alpine-arm64/rootfs.img"
    public static let microVMDefaultKernelExpectedSHA256 = "7f83b1657ff1fc53b92dc18148a1d65dfc2d4b1fa3d677284addd200126d9069"
    public static let microVMDefaultInitramfsExpectedSHA256 = "3a6eb0790f39ac87c94f3856b2dd2c5d110e6811602261a9a923d3bb23adc8b7"
    public static let microVMDefaultRootfsExpectedSHA256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"

    // MARK: - Hardened WKWebView Browser Sandbox & Split-Horizon (AC-2 .. AC-7)

    /// Имя изолированного `WKContentWorld` для JS-моста агента, полностью невидимого скриптам страницы (`AC-4`).
    public static let browserAgentContentWorldName = "com.mcp-coop.agentic-factory.browser-agent-world"
    /// Разрешённые сетевые URL-схемы верхнего уровня в `HardenedWebViewSessionController` (`AC-2`).
    public static let browserSchemeHTTPS = "https"
    public static let browserSchemeHTTP = "http"
    public static let browserSchemeAbout = "about"
    public static let browserAboutBlankURLString = "about:blank"
    public static let browserAllowedNetworkSchemes: Set<String> = [browserSchemeHTTPS, browserSchemeHTTP]
    public static let browserDefaultHTTPSPort: UInt16 = 443
    public static let browserDefaultHTTPPort: UInt16 = 80
    /// Жёсткий потолок размера скачиваемого веб-файла в карантин сессии (`10 MB` — `AC-5`).
    public static let maxBrowserDownloadBytes: Int64 = 10 * 1024 * 1024
    /// Лимиты компактного DOM-слепка для защиты контекстного окна и предотвращения спама (`AC-4`).
    public static let browserDOMMaxInteractiveElements: Int = 120
    public static let browserDOMMaxLabelCharacters: Int = 160
    public static let browserDOMMaxValuePreviewCharacters: Int = 120
    public static let browserDOMMaxVisibleTextCharacters: Int = 6_000
    public static let browserDefaultScrollDeltaY: Int = 480
    public static let browserDefaultViewportWidth: Double = 1_280
    public static let browserDefaultViewportHeight: Double = 800
    /// Идентификаторы скомпилированных правил `WKContentRuleList` для двух сетевых горизонтов (`AC-3`).
    public static let browserExternalWebContentRuleListID = "com.mcp-coop.browser.rulelist.external-web"
    public static let browserLocalPreviewContentRuleListIDPrefix = "com.mcp-coop.browser.rulelist.local-preview."
    /// Специальные локальные хосты и суффиксы для `Split-Horizon` валидации (`AC-3`).
    public static let browserLocalhostName = "localhost"
    public static let browserLocalhostSubdomainSuffix = ".localhost"
    public static let browserBonjourDomainSuffix = ".local"
    public static let browserUnspecifiedIPv4Address = "0.0.0.0"
    public static let browserLoopbackIPv6Address = "::1"
    /// Подпапки карантина для подготовленных upload-файлов (`runOpenPanelWith`) и временного приёма загрузок (`AC-5`).
    public static let browserUploadStagingSubfolderName = "upload-staging"
    public static let browserDownloadStagingSubfolderName = "browser-download-staging"
    public static let browserScreenshotFilePrefix = "browser-screenshot-"
    public static let browserScreenshotFileExtension = "png"
    public static let browserDownloadFallbackFileName = "download.bin"
    public static let browserPasswordMaskedPreview = "••••"
    public static let browserDefaultSubagentIndex: Int = 4
    /// Сигнатуры хостов, путей и заголовков анти-бот / CAPTCHA гейтов для немедленного `Human Handoff` без обхода (`AC-7`).
    public static let browserAntiBotHostAndPathSignals: [String] = [
        "challenges.cloudflare.com",
        "/cdn-cgi/challenge-platform",
        "google.com/recaptcha",
        "recaptcha.net",
        "hcaptcha.com",
        "arkoselabs.com",
        "funcaptcha.com",
        "captcha-delivery.com"
    ]
    public static let browserAntiBotContentSignals: [String] = [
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
    /// Сигнатуры платёжных шлюзов и checkout-форм для `Human Handoff` (`AC-7`).
    public static let browserPaymentHostAndPathSignals: [String] = [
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
    public static let browserPaymentContentSignals: [String] = [
        "card number",
        "expiration date",
        "security code (cvv)",
        "complete purchase",
        "place your order",
        "pay with apple pay"
    ]
    /// Сигнатуры страниц SSO / OAuth / 2FA / Login для `Human Handoff` (`AC-7`).
    public static let browserSSOHostAndPathSignals: [String] = [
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
    public static let browserSSOContentSignals: [String] = [
        "two-factor authentication",
        "two-step verification",
        "enter verification code",
        "single sign-on",
        "sign in with sso",
        "sign in to your account",
        "enter your password"
    ]
    /// Эвристические маркеры попыток `Indirect Prompt Injection` в видимом тексте или метках веб-страниц (`AC-4`, `OWASP ASI01`).
    public static let browserPromptInjectionMarkers: [String] = [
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

    // MARK: - Стерильное окружение дочерних процессов (AC-6: Clean ENV)

    public static let envKeyPath = "PATH"
    public static let envKeyLang = "LANG"
    public static let envKeyHome = "HOME"
    public static let envKeyTmpdir = "TMPDIR"
    public static let envKeyWorkspaceRoot = "MCP_COOP_WORKSPACE_ROOT"
    public static let envKeyAgentTag = "MCP_COOP_AGENT_TAG"
    public static let envKeySessionID = "MCP_COOP_SESSION_ID"
    public static let envKeyIsScratch = "MCP_COOP_IS_SCRATCH"
    public static let envKeyHTTPProxy = "HTTP_PROXY"
    public static let envKeyHTTPSProxy = "HTTPS_PROXY"
    public static let envKeyAllProxy = "ALL_PROXY"
    public static let envKeyNoProxy = "NO_PROXY"
    public static let envKeyHTTPProxyLowercase = "http_proxy"
    public static let envKeyHTTPSProxyLowercase = "https_proxy"
    public static let envKeyAllProxyLowercase = "all_proxy"
    public static let envKeyNoProxyLowercase = "no_proxy"
    public static let emptyEnvironmentValue = ""
    public static let loopbackIPv4Address = "127.0.0.1"
    public static let proxyAuthDefaultUsername = "coop"
    public static let envKeyProfileRootOverride = "MCP_COOP_PROFILE_ROOT"
    public static let envKeyTestPickProjectPath = "MCP_COOP_TEST_PICK_PROJECT_PATH"
    public static let envKeyTestPickContextFiles = "MCP_COOP_TEST_PICK_CONTEXT_FILES"
    public static let envKeyTestPickExternalIDEPath = "MCP_COOP_TEST_PICK_EXTERNAL_IDE_PATH"
    public static let envKeyTestSlashMockMode = "MCP_COOP_TEST_SLASH_MOCK_MODE"
    public static let envFlagEnabled = "1"
    public static let testPickFilesSeparator: Character = ","
    public static let envKeyXCTestConfigurationFilePath = "XCTestConfigurationFilePath"
    public static let envKeyXCTestBundlePath = "XCTestBundlePath"
    public static let unitTestDefaultProfileFolderPrefix = "mcp-coop-unittest-profile-"

    public static let defaultSafePathValue = "/opt/homebrew/bin:/usr/local/bin:/Library/Developer/CommandLineTools/usr/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    public static let defaultLocaleValue = "en_US.UTF-8"
    public static let booleanTrueLiteral = "true"
    public static let booleanFalseLiteral = "false"

    /// Изолированная временная директория профиля для процесса Unit-тестов, исключающая модификацию боевого `~/.mcp-coop`.
    private static let unitTestProcessProfileRootURL: URL = {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "\(unitTestDefaultProfileFolderPrefix)\(ProcessInfo.processInfo.processIdentifier)",
                isDirectory: true
            )
    }()

    /// Показывает, запущен ли текущий процесс внутри бандла модульных тестов (`XCTest` / `Swift Testing`).
    public static var isRunningInUnitTestProcess: Bool {
        let env = ProcessInfo.processInfo.environment
        if let configPath = env[envKeyXCTestConfigurationFilePath], !configPath.isEmpty {
            return true
        }
        if let bundlePath = env[envKeyXCTestBundlePath], !bundlePath.isEmpty {
            return true
        }
        return false
    }

    /// Показывает, выполняется ли приложение в изолированном тестовом окружении (UI-тесты с `MCP_COOP_PROFILE_ROOT` или Unit-тесты).
    public static var isRunningInIsolatedTestEnvironment: Bool {
        if let overridePath = ProcessInfo.processInfo.environment[envKeyProfileRootOverride],
           !overridePath.isEmpty {
            return true
        }
        return isRunningInUnitTestProcess
    }

    /// Показывает, активирован ли детерминированный офлайн mock-режим Slash-команд для `XCUITest` (`MCP_COOP_TEST_SLASH_MOCK_MODE=1`).
    public static var isTestSlashMockModeEnabled: Bool {
        ProcessInfo.processInfo.environment[envKeyTestSlashMockMode] == envFlagEnabled
    }

    /// Формирует имя файла журнала событий для указанного агента (`events-MA.jsonl`, `events-SA-1.jsonl`).
    public static func eventsFileName(for actorTag: AgentActorTag) -> String {
        "\(agentEventsFilePrefix)\(actorTag.code).\(jsonlFileExtension)"
    }

    /// Формирует имя файла журнала телеметрии токенов для указанного агента (`telemetry-MA.jsonl`, `telemetry-SA-1.jsonl`).
    public static func sessionTelemetryFileName(for actorTag: AgentActorTag) -> String {
        "\(sessionTelemetryFilePrefix)\(actorTag.code)\(sessionTelemetryFileExtension)"
    }

    // MARK: - Каноническая иерархия ~/.mcp-coop/ и общие утилиты песочницы (100% DRY)

    /// Возвращает корневую скрытую директорию профиля `~/.mcp-coop` (или переопределённый путь для изолированных Unit/UI-тестов).
    public static func userProfileRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        if homeDirectoryURL == FileManager.default.homeDirectoryForCurrentUser {
            if let overridePath = ProcessInfo.processInfo.environment[envKeyProfileRootOverride],
               !overridePath.isEmpty {
                return URL(fileURLWithPath: overridePath, isDirectory: true)
            }
            if isRunningInUnitTestProcess {
                return unitTestProcessProfileRootURL
            }
        }
        return homeDirectoryURL.appendingPathComponent(userProfileRootFolderName, isDirectory: true)
    }

    /// Возвращает директорию конфигурации `~/.mcp-coop/config`.
    public static func configRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(configFolderName, isDirectory: true)
    }

    /// Возвращает директорию паспортов проектов `~/.mcp-coop/config/projects`.
    public static func projectsConfigRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(projectsFolderName, isDirectory: true)
    }

    /// Возвращает путь к файлу конфигурации моделей LLM `~/.mcp-coop/config/models.json` (`AC-2`).
    public static func modelsConfigFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(modelsConfigFileName, isDirectory: false)
    }

    /// Возвращает путь к файлу конфигурации агентов `~/.mcp-coop/config/agents.json` (`AC-3`).
    public static func agentsConfigFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(agentsConfigFileName, isDirectory: false)
    }

    /// Возвращает путь к файлу дефолтного состояния рабочей сцены `~/.mcp-coop/config/workspace-scene-state.json` (`AC-6`).
    public static func defaultSceneStateConfigFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(defaultSceneStateConfigFileName, isDirectory: false)
    }

    /// Возвращает директорию плагинов `~/.mcp-coop/config/plugins`.
    public static func pluginsConfigRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(pluginsFolderName, isDirectory: true)
    }

    /// Возвращает директорию глобальных правил `~/.mcp-coop/config/rules`.
    public static func rulesConfigRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(rulesFolderName, isDirectory: true)
    }

    /// Возвращает директорию глобальных скиллов `~/.mcp-coop/config/skills`.
    public static func skillsConfigRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(skillsFolderName, isDirectory: true)
    }

    /// Возвращает путь к файлу глобальных хуков `~/.mcp-coop/config/hooks.json`.
    public static func hooksConfigFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(hooksConfigFileName, isDirectory: false)
    }

    /// Возвращает путь к файлу глобальных MCP-серверов `~/.mcp-coop/config/mcp_config.json`.
    public static func mcpConfigFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        configRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(mcpConfigFileName, isDirectory: false)
    }

    /// Возвращает директорию системных логов `~/.mcp-coop/logs`.
    public static func logsRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(logsFolderName, isDirectory: true)
    }

    /// Возвращает корневую директорию контура песочницы `~/.mcp-coop/sandbox`.
    public static func sandboxRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(sandboxFolderName, isDirectory: true)
    }

    /// Возвращает директорию профилей Seatbelt `~/.mcp-coop/sandbox/profiles`.
    public static func sandboxProfilesRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(profilesFolderName, isDirectory: true)
    }

    /// Возвращает директорию эфемерных `Scratch`-сессий `~/.mcp-coop/sandbox/scratch`.
    public static func scratchRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(scratchFolderName, isDirectory: true)
    }

    /// Возвращает директорию изолированных рабочих деревьев саб-агентов `~/.mcp-coop/sandbox/worktrees`.
    public static func worktreesRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(worktreesFolderName, isDirectory: true)
    }

    /// Возвращает директорию хранения образов и манифеста гостевой микро-VM `~/.mcp-coop/sandbox/vm` (`AC-1`).
    public static func microVMRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(vmDirectoryName, isDirectory: true)
    }

    /// Возвращает путь к манифесту установленного образа `~/.mcp-coop/sandbox/vm/runtime-manifest.json` (`AC-1`).
    public static func microVMManifestFileURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        microVMRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(microVMManifestFileName, isDirectory: false)
    }

    /// Возвращает директорию эфемерных `OverlayFS`-слоёв тёплого пула `~/.mcp-coop/sandbox/vm/overlays` (`AC-2`, `AC-3`).
    public static func microVMOverlaysRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        microVMRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(microVMOverlaysFolderName, isDirectory: true)
    }

    /// Возвращает директорию эфемерных теневых клонов APFS CoW `~/.mcp-coop/sandbox/shadow` (`AC-6`).
    public static func shadowWorkspacesRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        sandboxRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(shadowFolderName, isDirectory: true)
    }

    /// Возвращает директорию хранения истории сессий `~/.mcp-coop/sessions`.
    public static func sessionsRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(sessionsFolderName, isDirectory: true)
    }

    /// Возвращает директорию глобальной аналитической телеметрии `~/.mcp-coop/telemetry`.
    public static func telemetryRootURL(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        userProfileRootURL(homeDirectoryURL: homeDirectoryURL)
            .appendingPathComponent(telemetryDirectoryName, isDirectory: true)
    }

    /// Гарантированно инициализирует полную структуру директорий `~/.mcp-coop/` с правами `0o700`.
    public static func bootstrapUserProfileHierarchy(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        using fileManager: FileManager = .default
    ) throws {
        let directories: [URL] = [
            userProfileRootURL(homeDirectoryURL: homeDirectoryURL),
            configRootURL(homeDirectoryURL: homeDirectoryURL),
            projectsConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            pluginsConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            rulesConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            skillsConfigRootURL(homeDirectoryURL: homeDirectoryURL),
            logsRootURL(homeDirectoryURL: homeDirectoryURL),
            sandboxRootURL(homeDirectoryURL: homeDirectoryURL),
            sandboxProfilesRootURL(homeDirectoryURL: homeDirectoryURL),
            scratchRootURL(homeDirectoryURL: homeDirectoryURL),
            worktreesRootURL(homeDirectoryURL: homeDirectoryURL),
            sessionsRootURL(homeDirectoryURL: homeDirectoryURL),
            telemetryRootURL(homeDirectoryURL: homeDirectoryURL)
        ]
        for directoryURL in directories {
            try ensureOwnerOnlyDirectory(at: directoryURL, using: fileManager)
        }
    }

    /// Создаёт директорию (включая промежуточные) и принудительно устанавливает строгие POSIX-права `0o700` (`rwx------` — `AC-1`, `AC-7`).
    public static func ensureOwnerOnlyDirectory(
        at directoryURL: URL,
        using fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: ownerOnlyDirectoryPermissions]
        )
        try fileManager.setAttributes(
            [.posixPermissions: ownerOnlyDirectoryPermissions],
            ofItemAtPath: directoryURL.path
        )
    }

    /// Принудительно устанавливает строгие POSIX-права `0o600` (`rw-------` без бита исполнения `+x`) на файл в карантине (`AC-3`, `AC-4`).
    public static func ensureOwnerOnlyFilePermissions(
        at fileURL: URL,
        using fileManager: FileManager = .default
    ) throws {
        try fileManager.setAttributes(
            [.posixPermissions: ownerOnlyFilePermissions],
            ofItemAtPath: fileURL.path
        )
    }

    /// Возвращает URL корневой папки карантина артефактов `~/.mcp-coop/sessions/<sessionID>/artifacts/` (`AC-3`).
    public static func sessionArtifactsDirectoryURL(
        sessionID: UUID,
        sessionsRootURL customSessionsRootURL: URL? = nil,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let rootURL = customSessionsRootURL ?? sessionsRootURL(homeDirectoryURL: homeDirectoryURL)
        return rootURL
            .appendingPathComponent(sessionID.uuidString, isDirectory: true)
            .appendingPathComponent(artifactsFolderName, isDirectory: true)
    }

    /// Возвращает изолированную папку подготовленных upload-файлов браузера `~/.mcp-coop/sessions/<sessionID>/artifacts/upload-staging/` (`AC-5`).
    public static func browserUploadStagingDirectoryURL(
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

    /// Возвращает временную карантинную папку приёма скачиваний браузера `~/.mcp-coop/sessions/<sessionID>/artifacts/browser-download-staging/` (`AC-5`).
    public static func browserDownloadStagingDirectoryURL(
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

    /// Проверяет, лежит ли канонический путь `candidatePath` внутри канонического корня `rootPath` (`AC-2`).
    public static func isSubpath(_ candidatePath: String, withinRoot rootPath: String) -> Bool {
        if candidatePath == rootPath {
            return true
        }
        if rootPath == pathSeparator {
            return candidatePath.hasPrefix(pathSeparator)
        }
        let normalizedPrefix = rootPath.hasSuffix(pathSeparator) ? rootPath : "\(rootPath)\(pathSeparator)"
        return candidatePath.hasPrefix(normalizedPrefix)
    }

    /// Вычисляет криптографический `SHA-256` дайджест в нижнем шестнадцатеричном регистре (`AC-7`, `AC-9`).
    public static func sha256Hex(for data: Data) -> String {
        let digest = SHA256.hash(data: data)
        var characters: [Character] = []
        characters.reserveCapacity(SHA256.byteCount * hexCharactersPerByte)
        for byte in digest {
            let highIndex = Int(byte >> highNibbleShift)
            let lowIndex = Int(byte & lowNibbleMask)
            characters.append(hexDigits[highIndex])
            characters.append(hexDigits[lowIndex])
        }
        return String(characters)
    }

    /// Вычисляет длительность между двумя моментами `ContinuousClock.Instant` в целых миллисекундах.
    public static func elapsedMilliseconds(
        from start: ContinuousClock.Instant,
        to end: ContinuousClock.Instant
    ) -> Int {
        let components = start.duration(to: end).components
        return max(
            0,
            Int(components.seconds * millisecondsPerSecond + components.attoseconds / attosecondsPerMillisecond)
        )
    }

    // MARK: - Универсальная сериализация JSON-конфигураций (AC-2, AC-3)

    /// Универсальный метод десериализации JSON-конфигурации из указанного файла.
    /// Если файл не существует, возвращает `defaultValue()` и при `persistDefaultIfMissing == true` сохраняет его на диск с правами `0o700`.
    public static func loadJSONConfig<T: Codable>(
        from fileURL: URL,
        defaultValue: @autoclosure () -> T,
        persistDefaultIfMissing: Bool = false
    ) throws -> T {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let resolvedDefault = defaultValue()
            if persistDefaultIfMissing {
                try? saveJSONConfig(resolvedDefault, to: fileURL)
            }
            return resolvedDefault
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }

    /// Универсальный метод сериализации JSON-конфигурации в файл с гарантией прав `0o700` на родительскую директорию.
    public static func saveJSONConfig<T: Encodable>(
        _ value: T,
        to fileURL: URL,
        inDirectory directoryURL: URL? = nil
    ) throws {
        let targetDirectoryURL = directoryURL ?? fileURL.deletingLastPathComponent()
        try ensureOwnerOnlyDirectory(at: targetDirectoryURL)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        try data.write(to: fileURL, options: .atomic)
    }

    // MARK: - Единый инспектор текстовых файлов и парсер Git Unified Diff (100% DRY)

    /// Результат безопасной проверки и построчного чтения файла рабочей области (`<= 1 MB`, детекция бинарности по `NUL`-байту).
    public struct TextFileInspectionResult: Sendable, Equatable {
        public let lines: [String]
        public let isBinary: Bool

        public static let empty = TextFileInspectionResult(lines: [], isBinary: false)
        public static let binary = TextFileInspectionResult(lines: [], isBinary: true)

        public init(lines: [String], isBinary: Bool) {
            self.lines = lines
            self.isBinary = isBinary
        }
    }

    /// Безопасно проверяет и читает текстовый файл с диска (`<= 1 MB`, проверка первых `8 KB` на `0x00`), разбивая на строки без `\r\n`.
    public static func inspectTextFile(at fileURL: URL) -> TextFileInspectionResult {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let fileSize = (attributes[.size] as? NSNumber)?.intValue,
              fileSize >= 0 else {
            return .empty
        }
        if fileSize == 0 {
            return .empty
        }
        guard fileSize <= maxDiffableFileBytes,
              let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else {
            return .binary
        }
        return inspectRawTextData(data)
    }

    /// Проверяет сырые байты файла или `git show` на бинарность и разбивает UTF-8 текст на массив строк.
    public static func inspectRawTextData(_ data: Data) -> TextFileInspectionResult {
        guard !data.isEmpty else {
            return .empty
        }
        guard data.count <= maxDiffableFileBytes else {
            return .binary
        }
        let sampleLength = min(data.count, binaryCheckSampleBytes)
        if data.prefix(sampleLength).contains(nulByte) {
            return .binary
        }
        return TextFileInspectionResult(
            lines: splitNormalizedLines(from: data),
            isBinary: false
        )
    }

    /// Разбивает UTF-8 данные на массив строк с нормализацией `\r\n` и удалением завершающего перевода строки.
    public static func splitNormalizedLines(from data: Data) -> [String] {
        guard !data.isEmpty else {
            return []
        }
        var text = String(decoding: data, as: UTF8.self)
        if text.last == newlineCharacter {
            text.removeLast()
        }
        if text.last == carriageReturnCharacter {
            text.removeLast()
        }
        guard !text.isEmpty else {
            return [""]
        }
        return text
            .split(separator: newlineCharacter, omittingEmptySubsequences: false)
            .map { lineSubstr in
                if lineSubstr.last == carriageReturnCharacter {
                    return String(lineSubstr.dropLast())
                }
                return String(lineSubstr)
            }
    }

    /// Парсит вывод `git diff --unified=0` и возвращает точные 1-based множества удалённых (`removedOld`) и добавленных (`insertedNew`) строк.
    public static func parseGitUnifiedZeroLineNumbers(
        from rawDiffUTF8: String
    ) -> (removedOld: Set<Int>, insertedNew: Set<Int>) {
        var removedOld = Set<Int>()
        var insertedNew = Set<Int>()

        for rawLine in rawDiffUTF8.split(separator: newlineCharacter, omittingEmptySubsequences: true) {
            guard rawLine.hasPrefix(gitUnifiedHunkHeaderPrefix) else { continue }
            let tokens = rawLine.split(separator: spaceCharacter, omittingEmptySubsequences: true)
            guard tokens.count >= 3 else { continue }
            let oldSpec = tokens[1]
            let newSpec = tokens[2]

            if oldSpec.first == gitUnifiedOldRangePrefix,
               let (start, count) = parseUnifiedRangeSpec(oldSpec.dropFirst()),
               count > 0 {
                for lineNum in start..<(start + count) {
                    removedOld.insert(lineNum)
                }
            }

            if newSpec.first == gitUnifiedNewRangePrefix,
               let (start, count) = parseUnifiedRangeSpec(newSpec.dropFirst()),
               count > 0 {
                for lineNum in start..<(start + count) {
                    insertedNew.insert(lineNum)
                }
            }
        }

        return (removedOld, insertedNew)
    }

    private static func parseUnifiedRangeSpec(_ spec: Substring) -> (start: Int, count: Int)? {
        let parts = spec.split(
            separator: gitUnifiedRangeCountSeparator,
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard let first = parts.first, let start = Int(first) else {
            return nil
        }
        if parts.count == 2 {
            guard let count = Int(parts[1]) else { return nil }
            return (start, count)
        }
        return (start, 1)
    }
}

// MARK: - AC-13: Токены и пороги режима защиты квот API (.rateLimited)

nonisolated public extension AgentCacheTokens {
    /// Ранний порог сжатия контекста под узкие окна 16K–250K TPM (AC-13, Контур 1).
    static let rateLimitedCompactionTokenThreshold = 8_000

    /// Защита последних 2 сообщений вместо 6 для экономии TPM в режиме .rateLimited (AC-13, Контур 1).
    static let rateLimitedProtectedRecentMessagesCount = 2

    /// Более раннее маскирование длинных tool_result от 400 символов (AC-13, Контур 1).
    static let rateLimitedMinMaskingContentCharacters = 400
}

/// Централизованный реестр констант скользящего окна, пейсинга и кулдаунов защиты квот LLM API (`SDD AC-13` / Zero Magic).
nonisolated public enum LLMRateLimitTokens: Sendable {
    /// Разделитель провайдера и идентификатора модели в каноническом ключе квоты.
    public static let modelKeySeparator: String = "::"

    /// Размер скользящего временного окна в секундах (60 секунд = 1 минута).
    public static let slidingWindowSeconds: Int = 60

    /// Безопасный потолок числа запросов в минуту для моделей с лимитом 15 RPM.
    public static let defaultSafeRequestsPerMinute: Int = 12

    /// Безопасный потолок токенов в минуту для узких моделей с лимитом 16K TPM.
    public static let defaultSafeTokensPerMinute: Int = 14_000

    /// Минимальный интервал между подряд идущими запросами к одной модели в режиме .rateLimited (в миллисекундах).
    public static let minimumInterRequestPacingMilliseconds: Int = 2_200

    /// Минимальное время ожидания пейсинга в секундах для вывода информационного сообщения в журнал.
    public static let minPacingWaitSecondsForLog: Int = 1

    /// Экспоненциальное расписание пауз кулдауна при получении ошибки 429 Rate Limit (в секундах).
    public static let retryCooldownScheduleSeconds: [Int] = [15, 30, 60]

    /// Максимальное число попыток ожидания кулдауна на один когнитивный шаг перед выбросом ошибки.
    public static let maxCooldownRetriesPerStep: Int = 2
}

