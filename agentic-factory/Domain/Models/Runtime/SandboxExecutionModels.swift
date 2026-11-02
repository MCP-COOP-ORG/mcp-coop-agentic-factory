//
//  SandboxExecutionModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели двухуровневой песочницы исполнения процессов (Seatbelt + Micro-VM Adapter): спецификация команды, результат выполнения и исчерпывающие типизированные ошибки (AC-2, AC-3, AC-5, AC-6 / Clean Architecture / Sendable / Typed Throws)
//

import Foundation

// MARK: - Контур изоляции исполнения (Sandbox Tier)

/// Уровень изоляции дочернего процесса в двухуровневой архитектуре песочницы (`Pluggable SandboxBackend`).
nonisolated public enum SandboxTier: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    /// Быстрый нативный контур macOS `Seatbelt` (`sandbox-exec` со строгим профилем `(deny default)` — `AC-5`).
    case seatbeltProcess
    /// Аппаратно-изолированный контур легковесной микро-VM (`apple/containerization` / `Virtualization.framework`).
    case microVMContainer
}

// MARK: - Спецификация запуска изолированной команды (Sandbox Command Spec)

/// Неизменяемая спецификация команды для запуска внутри песочницы (`SandboxExecuting`).
/// Исключает передачу сырых shell-строк: исполняемый файл и аргументы передаются строго раздельно,
/// предотвращая инъекции аргументов и shell-метасимволов (`AC-5`, `AC-6`).
nonisolated public struct SandboxCommandSpec: Sendable, Equatable, Hashable, Codable {
    /// Таймаут по умолчанию для изолированного процесса или хука (`10 000 мс`).
    public static let defaultTimeoutMilliseconds: Int = 10_000

    /// Абсолютный путь к исполняемому файлу (например, `/bin/zsh` или `/usr/bin/git`).
    public let executablePath: String
    /// Упорядоченный массив позиционных аргументов процесса без shell-интерпретации.
    public let arguments: [String]
    /// Путь к рабочей директории запуска (обязан лежать внутри `WorkspaceAuthority.rootDirectoryURL`).
    public let workingDirectoryPath: String
    /// Дополнительные безопасные переменные окружения поверх стерильного базового `Clean ENV`.
    public let additionalEnvironment: [String: String]
    /// Опциональные входные данные для передачи в `stdin` процесса (например, JSON-контракт хука).
    public let stdinPayload: Data?
    /// Максимально допустимое время выполнения в миллисекундах до принудительного завершения (`SIGTERM -> SIGKILL`).
    public let timeoutMilliseconds: Int
    /// Выбранный контур изоляции (`.seatbeltProcess` по умолчанию).
    public let tier: SandboxTier

    public var workingDirectoryURL: URL {
        URL(fileURLWithPath: workingDirectoryPath, isDirectory: true)
    }

    public var timeoutDuration: Duration {
        .milliseconds(max(1, timeoutMilliseconds))
    }

    public init(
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

// MARK: - Результат выполнения процесса в песочнице

/// Детерминированный результат выполнения команды в изолированной песочнице.
nonisolated public struct SandboxExecutionResult: Sendable, Equatable, Hashable, Codable {
    /// Код завершения процесса (`0` — успех, `2` — блокировка действия хуком и т.д.).
    public let exitCode: Int32
    /// Сырые байты стандартного потока вывода (`stdout`).
    public let stdout: Data
    /// Сырые байты стандартного потока ошибок (`stderr`).
    public let stderr: Data
    /// Фактическая длительность выполнения процесса в миллисекундах.
    public let durationMilliseconds: Int
    /// Флаг принудительного завершения процесса по превышению `timeoutMilliseconds`.
    public let wasTimedOut: Bool

    /// Текстовое представление `stdout` в кодировке UTF-8 без крайних пробелов.
    public var stdoutUTF8: String {
        String(decoding: stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Текстовое представление `stderr` в кодировке UTF-8 без крайних пробелов.
    public var stderrUTF8: String {
        String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public init(
        exitCode: Int32,
        stdout: Data = Data(),
        stderr: Data = Data(),
        durationMilliseconds: Int = 0,
        wasTimedOut: Bool = false
    ) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.durationMilliseconds = max(0, durationMilliseconds)
        self.wasTimedOut = wasTimedOut
    }
}

// MARK: - Исчерпывающие доменные ошибки песочницы и границы (Typed Throws)

/// Закрытый перечень ошибок безопасности файловой границы и песочницы исполнения (`AC-1 .. AC-6`, `AC-9`).
/// Используется с `throws(SandboxExecutionError)` для статической проверки ошибок без боксинга в `any Error`.
nonisolated public enum SandboxExecutionError: Error, Sendable, Equatable, Hashable, Codable {
    /// Попытка обращения к пути за пределами канонического корня `WorkspaceAuthority` (`../../` — `AC-2`).
    case pathOutsideBoundary(path: String, rootPath: String)
    /// Обнаружен символический линк, уводящий за пределы `WorkspaceAuthority` (`AC-2`).
    case symlinkEscapeDetected(symlinkPath: String, resolvedTarget: String)
    /// Попытка записи или удаления в защищённой зоне (`.git/hooks`, `.git/config`, `.agents`, `.env*` — `AC-3`).
    case protectedPathMutationAttempt(relativePath: String)
    /// У сессии отсутствует требуемое право (`WorkspaceCapability`) для выполнения операции.
    case capabilityDenied(required: WorkspaceCapability)
    /// Не удалось создать или провалидировать POSIX-права `0o700` у `Scratch`-директории (`AC-1`).
    case scratchDirectoryCreationFailed(reason: String)
    /// Не удалось создать изолированный снапшот (`git worktree` или APFS `clonefile` — `AC-4`).
    case snapshotCreationFailed(reason: String)
    /// Исполняемый файл не найден или не обладает правом запуска.
    case executableNotFound(path: String)
    /// Внешний скрипт хука не прошёл проверку доверенного хэша `SHA-256` (`AC-9`).
    case untrustedHookScriptDigest(scriptPath: String, actualSHA256: String)
    /// Процесс превысил лимит времени выполнения и был принудительно остановлен.
    case timedOut(milliseconds: Int)
    /// Ошибка запуска или отклонения профиля `Seatbelt` (`sandbox-exec` — `AC-5`).
    case processLaunchFailed(reason: String)
    /// Контур `Micro-VM` запрошен, но образ/рантайм контейнеризации не сконфигурирован на хосте.
    case microVMRuntimeUnavailable(reason: String)
}
