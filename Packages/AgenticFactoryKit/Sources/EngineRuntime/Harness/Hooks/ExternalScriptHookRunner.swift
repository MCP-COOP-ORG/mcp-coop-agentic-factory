// ABOUTME: EngineRuntime/Harness/Hooks/ExternalScriptHookRunner.swift
// ROLE: Исполнитель внешних скриптов хуков с криптографической проверкой SHA-256 и запуском внутри Seatbelt-песочницы.
// BOUNDARIES: Nonisolated-структура; запрещены обращения к AppStrings, @MainActor, прямой импорт CryptoKit (используется SHA256Digest) и обход песочницы.
// CONTEXT: Вызывается HookPipelineDispatcher для изолированного запуска пользовательских хуков с таймаутами и политикой fail-closed.

package import Domain
package import EngineSandbox
package import Foundation
import CommonFoundation

/// Исполнитель внешних пользовательских и проектных скриптов хуков:
/// 1. Канонизирует путь скрипта через `PathCanonicalizer` (`intent: .execute`).
/// 2. Вычисляет `SHA-256` через `SHA256Digest` и сверяет его с доверенным реестром `AppProfileStore` и
/// `expectedSHA256`.
/// 3. Запускает скрипт внутри изолированной песочницы со входом `AgentHookPayload` в `stdin`.
package struct ExternalScriptHookRunner: Sendable {
    private let sandboxExecutor: any SandboxExecuting
    private let boundaryValidator: PathCanonicalizer
    private let trustedDigestsProvider: @Sendable () async -> Set<String>

    package init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        trustedDigestsProvider: @escaping @Sendable () async -> Set<String> = {
            AppProfileStore.shared.trustedHookDigests
        }
    ) {
        self.sandboxExecutor = sandboxExecutor
        self.boundaryValidator = boundaryValidator
        self.trustedDigestsProvider = trustedDigestsProvider
    }

    /// Инициализатор с фиксированным набором доверенных `SHA-256` дайджестов для детерминированного модульного
    /// тестирования.
    package init(
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        boundaryValidator: PathCanonicalizer = PathCanonicalizer(),
        trustedDigests: Set<String>
    ) {
        let normalized = Set(trustedDigests.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        self.init(
            sandboxExecutor: sandboxExecutor,
            boundaryValidator: boundaryValidator,
            trustedDigestsProvider: { normalized }
        )
    }

    // MARK: - Криптографическая верификация SHA-256

    /// Вычисляет 64-символьный шестнадцатеричный `SHA-256` дайджест файла скрипта в нижнем регистре через
    /// `SHA256Digest`.
    package static func computeSHA256Hex(of fileURL: URL) throws(SandboxExecutionError) -> String {
        var isDirectory: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        let exists = unsafe FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDirectory)
        guard exists,
              !isDirectory.boolValue,
              let digest = try? SHA256Digest.hex(forFileAt: fileURL) else {
            throw .executableNotFound(path: fileURL.path)
        }
        return digest
    }

    /// Проверяет, что `SHA-256` дайджест скрипта совпадает с `expectedSHA256` (если задан) и входит в реестр доверенных
    /// дайджестов.
    package func verifyScriptDigest(
        at scriptURL: URL,
        expectedSHA256: String? = nil
    ) async throws(SandboxExecutionError) -> String {
        let actualDigest = try Self.computeSHA256Hex(of: scriptURL)
        let rawTrustedDigests = await trustedDigestsProvider()
        let normalizedTrusted = Set(
            rawTrustedDigests.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )

        if let expectedSHA256 {
            let normalizedExpected = expectedSHA256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if normalizedExpected != actualDigest {
                throw .untrustedHookScriptDigest(scriptPath: scriptURL.path, actualSHA256: actualDigest)
            }
        }

        guard normalizedTrusted.contains(actualDigest) else {
            throw .untrustedHookScriptDigest(scriptPath: scriptURL.path, actualSHA256: actualDigest)
        }

        return actualDigest
    }

    // MARK: - Исполнение внешнего хука в песочнице

    /// Проверяет подпись скрипта и исполняет его в песочнице со входом `AgentHookPayload` в `stdin`.
    /// При `throwOnUntrustedDigest == false` недоверенный скрипт безопасно блокируется решением `.block` с логом
    /// `RuntimeDiagnosticCode`.
    package func execute(
        descriptor: AgentHookDescriptor,
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        throwOnUntrustedDigest: Bool = false
    ) async throws(SandboxExecutionError) -> AgentHookDecision {
        guard case let .externalScript(scriptPath, expectedSHA256) = descriptor.source else {
            return .allow(hookID: descriptor.id, eventKind: payload.eventKind)
        }

        let canonicalScriptURL = try boundaryValidator.validatePath(
            URL(fileURLWithPath: scriptPath),
            intent: .execute,
            authority: authority
        )

        if let blockedDecision = try await verifyDigestOrBlock(
            scriptURL: canonicalScriptURL,
            expectedSHA256: expectedSHA256,
            descriptor: descriptor,
            payload: payload,
            throwOnUntrustedDigest: throwOnUntrustedDigest
        ) {
            return blockedDecision
        }

        return try await executeVerifiedScript(
            at: canonicalScriptURL,
            descriptor: descriptor,
            payload: payload,
            authority: authority
        )
    }

    private func verifyDigestOrBlock(
        scriptURL: URL,
        expectedSHA256: String?,
        descriptor: AgentHookDescriptor,
        payload: AgentHookPayload,
        throwOnUntrustedDigest: Bool
    ) async throws(SandboxExecutionError) -> AgentHookDecision? {
        do {
            _ = try await verifyScriptDigest(at: scriptURL, expectedSHA256: expectedSHA256)
            return nil
        } catch {
            if case .untrustedHookScriptDigest = error, !throwOnUntrustedDigest {
                let blockedMessage = RuntimeDiagnosticCode.externalHookBlockedDigest.defaultTechnicalMessage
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
    }

    private func executeVerifiedScript(
        at canonicalScriptURL: URL,
        descriptor: AgentHookDescriptor,
        payload: AgentHookPayload,
        authority: WorkspaceAuthority
    ) async throws(SandboxExecutionError) -> AgentHookDecision {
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
        }

        let reasonText = executionResult.stderrUTF8.isEmpty
            ? executionResult.stdoutUTF8
            : executionResult.stderrUTF8
        let effectiveReason = reasonText.isEmpty ? descriptor.title : reasonText
        let warningLog = AgentRuntimeLogRecord(
            level: .warning,
            actorTag: payload.actorTag,
            message: effectiveReason
        )
        return .block(
            hookID: descriptor.id,
            eventKind: payload.eventKind,
            reason: effectiveReason,
            emittedLogs: [warningLog],
            isExternalScript: true
        )
    }
}
