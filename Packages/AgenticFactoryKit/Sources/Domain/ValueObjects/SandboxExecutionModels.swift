// ABOUTME: Domain/ValueObjects/SandboxExecutionModels.swift
// ROLE: Значимые модели спецификации команды и результата выполнения в песочнице (Seatbelt + Micro-VM).
// BOUNDARIES: Запрещены сервисные раннеры процессов и вызовы системных POSIX API.
// CONTEXT: Спецификация изолированной команды и структуры возвращаемого вывода для драйверов песочниц.

package import Foundation

/// Уровень изоляции дочернего процесса в двухуровневой архитектуре песочницы.
package enum SandboxTier: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    /// Быстрый нативный контур macOS Seatbelt (sandbox-exec).
    case seatbeltProcess
    /// Аппаратно-изолированный контур легковесной микро-VM.
    case microVMContainer
}

/// Неизменяемая спецификация команды для запуска внутри песочницы.
package struct SandboxCommandSpec: Sendable, Equatable, Hashable, Codable {
    package static let defaultTimeoutMilliseconds: Int = 10000

    /// Абсолютный путь к исполняемому файлу.
    package let executablePath: String
    /// Упорядоченный массив позиционных аргументов без shell-интерпретации.
    package let arguments: [String]
    /// Путь к рабочей директории запуска.
    package let workingDirectoryPath: String
    /// Дополнительные безопасные переменные окружения поверх стерильного Clean ENV.
    package let additionalEnvironment: [String: String]
    /// Опциональные входные данные для передачи в stdin процесса.
    package let stdinPayload: Data?
    /// Максимально допустимое время выполнения в миллисекундах.
    package let timeoutMilliseconds: Int
    /// Выбранный контур изоляции.
    package let tier: SandboxTier

    package var workingDirectoryURL: URL {
        URL(fileURLWithPath: workingDirectoryPath, isDirectory: true)
    }

    package var timeoutDuration: Duration {
        .milliseconds(max(1, timeoutMilliseconds))
    }

    package init(
        executablePath: String,
        arguments: [String] = [],
        workingDirectoryURL: URL,
        additionalEnvironment: [String: String] = [:],
        stdinPayload: Data? = nil,
        timeoutMilliseconds: Int = SandboxCommandSpec.defaultTimeoutMilliseconds,
        tier: SandboxTier = .seatbeltProcess
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
        self.workingDirectoryPath = workingDirectoryURL.path
        self.additionalEnvironment = additionalEnvironment
        self.stdinPayload = stdinPayload
        self.timeoutMilliseconds = max(1, timeoutMilliseconds)
        self.tier = tier
    }
}

/// Детерминированный результат выполнения команды в изолированной песочнице.
package struct SandboxExecutionResult: Sendable, Equatable, Hashable, Codable {
    /// Код завершения процесса (0 — успех).
    package let exitCode: Int32
    /// Сырые байты стандартного потока вывода (stdout).
    package let stdout: Data
    /// Сырые байты стандартного потока ошибок (stderr).
    package let stderr: Data
    /// Фактическая длительность выполнения в миллисекундах.
    package let durationMilliseconds: Int
    /// Флаг принудительного завершения по таймауту.
    package let wasTimedOut: Bool
    /// Флаг обрезки stdout/stderr при превышении квоты вывода.
    package let wasOutputTruncated: Bool

    /// Текстовое представление stdout в кодировке UTF-8.
    package var stdoutUTF8: String {
        String(decoding: stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Текстовое представление stderr в кодировке UTF-8.
    package var stderrUTF8: String {
        String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private enum CodingKeys: String, CodingKey {
        case exitCode
        case stdout
        case stderr
        case durationMilliseconds
        case wasTimedOut
        case wasOutputTruncated
    }

    package init(
        exitCode: Int32,
        stdout: Data = Data(),
        stderr: Data = Data(),
        durationMilliseconds: Int = 0,
        wasTimedOut: Bool = false,
        wasOutputTruncated: Bool = false
    ) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.wasTimedOut = wasTimedOut
        self.wasOutputTruncated = wasOutputTruncated
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.exitCode = try container.decode(Int32.self, forKey: .exitCode)
        self.stdout = try container.decode(Data.self, forKey: .stdout)
        self.stderr = try container.decode(Data.self, forKey: .stderr)
        self.durationMilliseconds = try max(0, container.decode(Int.self, forKey: .durationMilliseconds))
        self.wasTimedOut = try container.decode(Bool.self, forKey: .wasTimedOut)
        self.wasOutputTruncated = try container.decodeIfPresent(Bool.self, forKey: .wasOutputTruncated) ?? false
    }
}

// MARK: - Эндпоинт исходящего прокси песочницы

/// Сетевые координаты и авторизационный токен сессионного loopback-прокси (`127.0.0.1`).
package struct SandboxEgressProxyEndpoint: Sendable, Equatable, Hashable, Codable {
    package static let defaultLoopbackHost = "127.0.0.1"
    package static let defaultAuthUsername = "mcp-coop-proxy"

    package let host: String
    package let port: UInt16
    package let authUsername: String
    package let authToken: String

    package init(
        host: String = Self.defaultLoopbackHost,
        port: UInt16,
        authUsername: String = Self.defaultAuthUsername,
        authToken: String
    ) {
        self.host = host
        self.port = port
        self.authUsername = authUsername
        self.authToken = authToken
    }

    package var proxyURLString: String {
        "http://\(authUsername):\(authToken)@\(host):\(port)"
    }
}
