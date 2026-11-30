// ABOUTME: EngineSandbox/Boundary/SeatbeltProfileTokens.swift
// ROLE: Директивы профиля macOS Seatbelt (SBPL), ключи стерильного окружения Clean ENV и лимиты таймаутов подпроцессов.
// BOUNDARIES: nonisolated; запрещены генерация динамических SBPL-строк, запуск процессов и дублирование модификатора package внутри расширения.
// CONTEXT: Расширяет SandboxTokens константами для SeatbeltProfileBuilder, CleanEnvironmentBuilder и SandboxProcessRunner.

package import Foundation
import Domain

extension SandboxTokens {
    /// Изолированная временная директория профиля для процесса модульных тестов, исключающая модификацию боевого
    /// `~/.mcp-coop`.
    static let unitTestProcessProfileRootURL: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent(
            "\(unitTestDefaultProfileFolderPrefix)\(ProcessInfo.processInfo.processIdentifier)",
            isDirectory: true
        )
}

package extension SandboxTokens {
    // MARK: - Системные бинарники, белые/чёрные списки путей и Mach-сервисов Seatbelt

    static let sandboxExecBinaryPath = "/usr/bin/sandbox-exec"
    static let seatbeltProfileFlag = "-p"

    /// Разрешённые системные директории только для чтения (`file-read*`) внутри `Seatbelt`-профиля.
    static let seatbeltReadOnlySystemSubpaths: [String] = [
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

    /// Курируемый минимальный белый список системных Mach-сервисов для работы `zsh`, `git`, `swift`, `xcodebuild` и DNS
    /// внутри Seatbelt.
    static let seatbeltAllowedMachServiceNames: [String] = [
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

    /// Явно заблокированные высокорисковые XPC и Mach-сервисы macOS (буфер обмена, LaunchServices, AppleEvents, связка
    /// ключей).
    static let seatbeltDeniedMachServiceNames: [String] = [
        "com.apple.pasteboard.1",
        "com.apple.coreservices.launchservicesd",
        "com.apple.coreservices.appleevents",
        "com.apple.SecurityServer",
        "com.apple.securityd.xpc"
    ]

    // MARK: - Стерильное окружение дочерних процессов (Clean ENV)

    static let envKeyPath = "PATH"
    static let envKeyLang = "LANG"
    static let envKeyHome = "HOME"
    static let envKeyTmpdir = "TMPDIR"
    static let envKeyWorkspaceRoot = "MCP_COOP_WORKSPACE_ROOT"
    static let envKeyAgentTag = "MCP_COOP_AGENT_TAG"
    static let envKeySessionID = "MCP_COOP_SESSION_ID"
    static let envKeyIsScratch = "MCP_COOP_IS_SCRATCH"
    static let envKeyHTTPProxy = "HTTP_PROXY"
    static let envKeyHTTPSProxy = "HTTPS_PROXY"
    static let envKeyAllProxy = "ALL_PROXY"
    static let envKeyNoProxy = "NO_PROXY"
    static let envKeyHTTPProxyLowercase = "http_proxy"
    static let envKeyHTTPSProxyLowercase = "https_proxy"
    static let envKeyAllProxyLowercase = "all_proxy"
    static let envKeyNoProxyLowercase = "no_proxy"
    static let emptyEnvironmentValue = ""
    static let loopbackIPv4Address = SandboxEgressProxyEndpoint.defaultLoopbackHost

    static let envKeyProfileRootOverride = SandboxSecurityTokens.envKeyProfileRootOverride
    static let envKeyXCTestConfigurationFilePath = SandboxSecurityTokens.envKeyXCTestConfigurationFilePath
    static let envKeyXCTestBundlePath = SandboxSecurityTokens.envKeyXCTestBundlePath
    static let unitTestDefaultProfileFolderPrefix = "mcp-coop-unittest-profile-"

    static let defaultSafePathValue = "/opt/homebrew/bin:/usr/local/bin:/Library/Developer/CommandLineTools/usr/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    static let defaultLocaleValue = "en_US.UTF-8"
    static let booleanTrueLiteral = "true"
    static let booleanFalseLiteral = "false"

    // MARK: - Пороги, таймауты и индикаторы окружения изолированных процессов и MCP-транспорта

    static let defaultProcessTimeoutMilliseconds: Int = SandboxCommandSpec.defaultTimeoutMilliseconds
    static let mcpEagerToolsLimit: Int = HarnessControlDeckTokens.mcpEagerToolsLimit
    static let mcpHandshakeTimeoutMilliseconds: Int = 15000
    static let mcpToolCallTimeoutMilliseconds: Int = 30000
    static let mcpStderrRingBufferMaxLines: Int = 40
    static let mcpStderrRingBufferMaxBytes: Int = 65536
    static let mcpStderrRemainderMaxBytes: Int = 65536
    static let mcpProcessShutdownGraceMilliseconds: Int = 400
    static let mcpProcessTerminationPollMilliseconds: Int = 25
    static let wildcardHostname = "*"

    static let posixWaitStatusMask: Int32 = 0x7F
    static let posixWaitExitByteMask: Int32 = 0xFF
    static let posixWaitExitShiftBits: Int32 = 8
    static let posixWaitSignalExitBase: Int32 = 128
    static let pipeDrainChunkBytes: Int = 4096
    static let pipeDrainGraceMilliseconds: Int32 = 25
    static let processMonitorQueueLabel = "com.mcp-coop.agentic-factory.sandbox-process-monitor"
    static let pipeDrainQueueLabel = "com.mcp-coop.agentic-factory.sandbox-pipe-drain"
    static let devNullPath = "/dev/null"

    static let minimumDurationMilliseconds: Int = 1

    /// Показывает, запущен ли текущий процесс внутри бандла модульных тестов (`XCTest` / `Swift Testing`).
    static var isRunningInUnitTestProcess: Bool {
        let env = ProcessInfo.processInfo.environment
        if let configPath = env[envKeyXCTestConfigurationFilePath], !configPath.isEmpty {
            return true
        }
        if let bundlePath = env[envKeyXCTestBundlePath], !bundlePath.isEmpty {
            return true
        }
        return false
    }

    /// Вычисляет длительность между двумя моментами `ContinuousClock.Instant` в миллисекундах.
    static func elapsedMilliseconds(
        from start: ContinuousClock.Instant,
        to end: ContinuousClock.Instant
    ) -> Int {
        let components = start.duration(to: end).components
        return max(
            0,
            Int(
                components.seconds * SharedUnitTokens.millisecondsPerSecondInt64
                    + components.attoseconds / SharedUnitTokens.attosecondsPerMillisecond
            )
        )
    }

    /// Десериализует JSON-конфигурацию из файла либо возвращает `defaultValue()` (при необходимости сохраняя его на
    /// диск).
    static func loadJSONConfig<T: Codable>(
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

    /// Атомарно сериализует JSON-конфигурацию в файл с гарантией прав `0o700` на родительскую папку.
    static func saveJSONConfig(
        _ value: some Encodable,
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
}
