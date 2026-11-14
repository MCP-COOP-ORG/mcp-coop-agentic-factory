// ABOUTME: EngineSandbox/Boundary/SeatbeltProfileTokens.swift
// ROLE: Директивы профиля macOS Seatbelt (SBPL), ключи стерильного окружения Clean ENV и лимиты таймаутов подпроцессов.
// BOUNDARIES: Запрещены генерация динамических SBPL-строк, запуск процессов и дублирование модификатора package внутри расширения.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

import Domain
package import Foundation

extension SandboxTokens {
    /// Изолированная временная директория профиля для процесса модульных тестов, исключающая модификацию боевого `~/.mcp-coop`.
    static let unitTestProcessProfileRootURL: URL = {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "\(unitTestDefaultProfileFolderPrefix)\(ProcessInfo.processInfo.processIdentifier)",
                isDirectory: true
            )
    }()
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

    /// Курируемый минимальный белый список системных Mach-сервисов для работы `zsh`, `git`, `swift`, `xcodebuild` и DNS внутри Seatbelt.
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

    /// Явно заблокированные высокорисковые XPC и Mach-сервисы macOS (буфер обмена, LaunchServices, AppleEvents, связка ключей).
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
    static let proxyAuthDefaultUsername = SandboxEgressProxyEndpoint.defaultAuthUsername

    static let envKeyProfileRootOverride = "MCP_COOP_PROFILE_ROOT"
    static let envKeyTestPickProjectPath = "MCP_COOP_TEST_PICK_PROJECT_PATH"
    static let envKeyTestPickContextFiles = "MCP_COOP_TEST_PICK_CONTEXT_FILES"
    static let envKeyTestPickExternalIDEPath = "MCP_COOP_TEST_PICK_EXTERNAL_IDE_PATH"
    static let envKeyTestSlashMockMode = "MCP_COOP_TEST_SLASH_MOCK_MODE"
    static let envFlagEnabled = "1"
    static let testPickFilesSeparator: Character = ","
    static let envKeyXCTestConfigurationFilePath = "XCTestConfigurationFilePath"
    static let envKeyXCTestBundlePath = "XCTestBundlePath"
    static let unitTestDefaultProfileFolderPrefix = "mcp-coop-unittest-profile-"

    static let defaultSafePathValue = "/opt/homebrew/bin:/usr/local/bin:/Library/Developer/CommandLineTools/usr/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    static let defaultLocaleValue = "en_US.UTF-8"
    static let booleanTrueLiteral = "true"
    static let booleanFalseLiteral = "false"

    // MARK: - Пороги, таймауты и индикаторы окружения изолированных процессов и MCP-транспорта

    static let defaultProcessTimeoutMilliseconds: Int = SandboxCommandSpec.defaultTimeoutMilliseconds
    static let mcpEagerToolsLimit: Int = 20
    static let mcpHandshakeTimeoutMilliseconds: Int = 15_000
    static let mcpToolCallTimeoutMilliseconds: Int = 30_000
    static let mcpStderrRingBufferMaxLines: Int = 40
    static let mcpProcessShutdownGraceMilliseconds: Int = 400
    static let mcpProcessTerminationPollMilliseconds: Int = 25
    static let wildcardHostname = "*"

    static let millisecondsPerSecondCount: Int = 1_000
    static let millisecondsPerMinuteCount: Int = 60_000
    static let fractionalDurationThresholdMilliseconds: Int = 10_000
    static let millisecondsPerTenthOfSecond: Int = 100
    static let minimumDurationMilliseconds: Int = 1
    static let secondsPerMinute: Int = 60
    static let minutesPerHour: Int = 60
    static let hoursPerDay: Int = 24
    static let daysPerWeek: Int = 7

    private static let millisecondsPerSecondInt64: Int64 = 1_000
    private static let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000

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

    /// Показывает, выполняется ли приложение в изолированном тестовом окружении.
    static var isRunningInIsolatedTestEnvironment: Bool {
        if let overridePath = ProcessInfo.processInfo.environment[envKeyProfileRootOverride], !overridePath.isEmpty {
            return true
        }
        return isRunningInUnitTestProcess
    }

    /// Показывает, активирован ли детерминированный офлайн mock-режим Slash-команд для UI-тестов.
    static var isTestSlashMockModeEnabled: Bool {
        ProcessInfo.processInfo.environment[envKeyTestSlashMockMode] == envFlagEnabled
    }

    /// Вычисляет длительность между двумя моментами `ContinuousClock.Instant` в миллисекундах.
    static func elapsedMilliseconds(
        from start: ContinuousClock.Instant,
        to end: ContinuousClock.Instant
    ) -> Int {
        let components = start.duration(to: end).components
        return max(
            0,
            Int(components.seconds * millisecondsPerSecondInt64 + components.attoseconds / attosecondsPerMillisecond)
        )
    }

    /// Десериализует JSON-конфигурацию из файла либо возвращает `defaultValue()` (при необходимости сохраняя его на диск).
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
    static func saveJSONConfig<T: Encodable>(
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
}
