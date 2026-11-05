//
//  ExternalScriptHookRunner.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Hooks
//  Исполнитель внешних скриптов хуков с криптографической проверкой SHA-256 по реестру доверенных дайджестов в AppProfileStore и запуском внутри Seatbelt-песочницы со стерильным Clean ENV (AC-9 / Clean Architecture / Sendable / CryptoKit)
//

import Foundation

/// Исполнитель внешнего контура хуков (`AC-9`).
/// Перед запуском любого пользовательского или проектного скрипта:
/// 1. Канонизирует путь скрипта через `WorkspaceBoundaryValidating` (`intent: .execute`).
/// 2. Вычисляет криптографический `SHA-256` дайджест файла и сверяет его с доверенным реестром `AppProfileStore.trustedHookDigests`
///    (а также с опциональным `expectedSHA256` в дескрипторе).
/// 3. Запускает скрипт строго внутри `Seatbelt`-песочницы со стерильным `Clean ENV`, передавая `AgentHookPayload` через `stdin` JSON.
nonisolated public struct ExternalScriptHookRunner: Sendable {
    private let sandboxExecutor: any SandboxExecuting
    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let trustedDigestsProvider: @Sendable () async -> Set<String>

    public init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        trustedDigestsProvider: @escaping @Sendable () async -> Set<String> = {
            await MainActor.run { AppProfileStore.shared.trustedHookDigests }
        }
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.boundaryValidator = boundaryValidator
        self.trustedDigestsProvider = trustedDigestsProvider
    }

    /// Удобный инициализатор с фиксированным набором доверенных `SHA-256` дайджестов для детерминированного модульного тестирования (`AC-9`).
    public init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        trustedDigests: Set<String>
    ) {
        let normalized = Set(trustedDigests.map { $0.lowercased() })
        self.init(
            sandboxExecutor: sandboxExecutor,
            boundaryValidator: boundaryValidator,
            trustedDigestsProvider: { normalized }
        )
    }

    // MARK: - Криптографическая верификация SHA-256 (AC-9)

    /// Вычисляет `SHA-256` дайджест файла скрипта в нижнем шестнадцатеричном регистре через общий токен `SandboxTokens.sha256Hex(for:)` (`100% DRY`).
    public static func computeSHA256Hex(of fileURL: URL) throws(SandboxExecutionError) -> String {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL) else {
            throw .executableNotFound(path: fileURL.path)
        }
        return SandboxTokens.sha256Hex(for: data)
    }

    /// Проверяет, что `SHA-256` дайджест скрипта входит в реестр доверенных дайджестов и совпадает с `expectedSHA256`.
    public func verifyScriptDigest(
        at scriptURL: URL,
        expectedSHA256: String? = nil
    ) async throws(SandboxExecutionError) -> String {
        let actualDigest = try Self.computeSHA256Hex(of: scriptURL)
        let trustedDigests = await trustedDigestsProvider()

        if let expectedSHA256,
           expectedSHA256.lowercased() != actualDigest {
            throw .untrustedHookScriptDigest(scriptPath: scriptURL.path, actualSHA256: actualDigest)
        }

        guard trustedDigests.contains(actualDigest) else {
            throw .untrustedHookScriptDigest(scriptPath: scriptURL.path, actualSHA256: actualDigest)
        }

        return actualDigest
    }

    // MARK: - Исполнение внешнего хука в песочнице (AC-9)

    /// Проверяет подпись скрипта и исполняет его в песочнице со входом `AgentHookPayload` в `stdin`.
    /// Если `throwOnUntrustedDigest == false` (по умолчанию в пайплайне), недоверенный скрипт безопасно блокируется с решением `.block` и записью в `Inspector -> Logs`.
    public func execute(
        descriptor: AgentHookDescriptor,
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        throwOnUntrustedDigest: Bool = false
    ) async throws(SandboxExecutionError) -> AgentHookDecision {
        guard case let .externalScript(scriptPath, expectedSHA256) = descriptor.source else {
            return .allow(hookID: descriptor.id, eventKind: payload.eventKind)
        }

        let rawScriptURL = URL(fileURLWithPath: scriptPath)
        let canonicalScriptURL = try boundaryValidator.validatePath(
            rawScriptURL,
            intent: .execute,
            authority: authority
        )

        do {
            _ = try await verifyScriptDigest(at: canonicalScriptURL, expectedSHA256: expectedSHA256)
        } catch {
            if case .untrustedHookScriptDigest = error, !throwOnUntrustedDigest {
                let blockedMessage = await MainActor.run {
                    AppStrings.runtimeHookExternalBlockedDigest
                }
                let warningLog = AgentRuntimeLogRecord(
                    level: .warning,
                    actorTag: payload.actorTag,
                    message: blockedMessage
                )
                return .block(
                    hookID: descriptor.id,
                    eventKind: payload.eventKind,
                    reason: blockedMessage,
                    emittedLogs: [warningLog],
                    isExternalScript: true
                )
            }
            throw error
        }

        let stdinData = (try? JSONEncoder().encode(payload)) ?? Data()
        let commandSpec = SandboxCommandSpec(
            executablePath: canonicalScriptURL.path,
            arguments: [],
            workingDirectoryURL: authority.rootDirectoryURL,
            stdinPayload: stdinData,
            timeoutMilliseconds: SandboxTokens.defaultProcessTimeoutMilliseconds
        )

        let executionResult = try await sandboxExecutor.execute(command: commandSpec, authority: authority)
        if executionResult.exitCode == AgentHookTokens.exitCodeAllow {
            let summary = executionResult.stdoutUTF8.isEmpty ? nil : executionResult.stdoutUTF8
            return .allow(
                hookID: descriptor.id,
                eventKind: payload.eventKind,
                contextSummary: summary,
                isExternalScript: true
            )
        } else {
            let reasonText = executionResult.stderrUTF8.isEmpty
                ? executionResult.stdoutUTF8
                : executionResult.stderrUTF8
            let warningLog = AgentRuntimeLogRecord(
                level: .warning,
                actorTag: payload.actorTag,
                message: reasonText.isEmpty ? descriptor.title : reasonText
            )
            return .block(
                hookID: descriptor.id,
                eventKind: payload.eventKind,
                reason: reasonText.isEmpty ? descriptor.title : reasonText,
                emittedLogs: [warningLog],
                isExternalScript: true
            )
        }
    }
}
