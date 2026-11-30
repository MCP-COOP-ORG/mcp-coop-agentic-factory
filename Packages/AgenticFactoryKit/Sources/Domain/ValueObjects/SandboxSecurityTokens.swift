// ABOUTME: Domain/ValueObjects/SandboxSecurityTokens.swift
// ROLE: Единый каталог констант квот ресурсов песочницы, диапазонов валидации и Zero-Secret шлюза.
// BOUNDARIES: Запрещены I/O операции, сетевые вызовы и зависимости от UI/DesignSystem.
// CONTEXT: Каталог констант лимитов памяти, таймаутов процессов и безопасных дефолтных значений песочницы.

import Foundation

/// Канонические диапазоны и дефолты квот ресурсов песочницы (SSOT).
package enum SandboxSecurityTokens: Sendable {
    package static let minCPUCount = 1
    package static let maxCPUCountLimit = 8
    package static let defaultCPUCount = 2

    package static let minMemoryMB = 256
    package static let maxMemoryMBLimit = 8192
    package static let defaultMemoryMB = 1024

    package static let minTimeoutSeconds = 10
    package static let maxTimeoutSecondsLimit = 600
    package static let defaultTimeoutSeconds = 120

    package static let minOutputBytes = 65536
    package static let maxOutputBytesLimit = 4_194_304
    package static let defaultOutputBytes = 524_288

    package static let minConcurrentSandboxes = 1
    package static let maxConcurrentSandboxesLimit = 4
    package static let defaultConcurrentSandboxes = 2

    package static let millisecondsPerSecond = SharedUnitTokens.millisecondsPerSecondInt
    package static let appShutdownTimeoutSeconds = 4
    package static let httpSchemePrefix = "http://"
    package static let httpsSchemePrefix = "https://"

    package static let envKeyProfileRootOverride = "MCP_COOP_PROFILE_ROOT"
    package static let envKeyXCTestConfigurationFilePath = "XCTestConfigurationFilePath"
    package static let envKeyXCTestBundlePath = "XCTestBundlePath"
}
