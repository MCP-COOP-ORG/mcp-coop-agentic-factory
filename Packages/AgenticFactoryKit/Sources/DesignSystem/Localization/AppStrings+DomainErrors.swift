// ABOUTME: DesignSystem/Localization/AppStrings+DomainErrors.swift
// ROLE: Человекочитаемая двуязычная локализация всех доменных ошибок и предупреждений безопасности из Domain/Errors.
// BOUNDARIES: Запрещены зависимости от Engine/PlatformServices и нелокализованные технические дампы ошибок.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

package import Domain
import Foundation

package extension AppStrings {
    private enum DomainErrorTokens {
        static let llmNoModelKey = "error.llm.noModelConfigured"
        static let llmNoModelDefault = "No LLM model configured for %@ slot. Add or assign a model in Settings."
        static let llmMissingKeyKey = "error.llm.missingAPIKey"
        static let llmMissingKeyDefault = "Missing API key in Keychain for model \"%@\"."
        static let llmInvalidEndpointKey = "error.llm.invalidEndpoint"
        static let llmInvalidEndpointDefault = "Invalid or unsupported LLM provider endpoint: \"%@\"."
        static let llmAuthFailedKey = "error.llm.authenticationFailed"
        static let llmAuthFailedDefault = "Authentication failed for model \"%@\": %@"
        static let llmRateLimitedKey = "error.llm.rateLimited"
        static let llmRateLimitedDefault = "API rate limit or quota exhausted (HTTP %d): %@"
        static let llmServerErrorKey = "error.llm.serverError"
        static let llmServerErrorDefault = "Upstream LLM provider error (HTTP %d): %@"
        static let llmNetworkFailureKey = "error.llm.networkFailure"
        static let llmNetworkFailureDefault = "Network transport failure while contacting LLM provider: %@"

        static let sandboxOutsideBoundaryKey = "error.sandbox.pathOutsideBoundary"
        static let sandboxOutsideBoundaryDefault = "Blocked path \"%@\" outside workspace boundary \"%@\"."
        static let sandboxSymlinkEscapeKey = "error.sandbox.symlinkEscape"
        static let sandboxSymlinkEscapeDefault = "Blocked symbolic link escape \"%@\" -> \"%@\"."
        static let sandboxProtectedPathKey = "error.sandbox.protectedPathMutation"
        static let sandboxProtectedPathDefault = "Blocked write attempt to protected path \"%@\"."
        static let sandboxCapabilityDeniedKey = "error.sandbox.capabilityDenied"
        static let sandboxCapabilityDeniedDefault = "Operation denied: missing workspace capability (%@)."
        static let hexPrefix = "0x"
        static let sandboxScratchFailedKey = "error.sandbox.scratchCreationFailed"
        static let sandboxScratchFailedDefault = "Failed to initialize isolated Scratch directory: %@"
        static let sandboxSnapshotFailedKey = "error.sandbox.snapshotCreationFailed"
        static let sandboxSnapshotFailedDefault = "Failed to create workspace snapshot: %@"
        static let sandboxExecutableNotFoundKey = "error.sandbox.executableNotFound"
        static let sandboxExecutableNotFoundDefault = "Executable not found at \"%@\"."
        static let sandboxUntrustedHookKey = "error.sandbox.untrustedHookDigest"
        static let sandboxUntrustedHookDefault = "Blocked untrusted hook script \"%@\" (SHA-256: %@)."
        static let sandboxTimedOutKey = "error.sandbox.timedOut"
        static let sandboxTimedOutDefault = "Sandboxed command timed out after %d ms."
        static let sandboxProcessLaunchFailedKey = "error.sandbox.processLaunchFailed"
        static let sandboxProcessLaunchFailedDefault = "Failed to launch sandboxed process: %@"
        static let sandboxMicroVMUnavailableKey = "error.sandbox.microVMUnavailable"
        static let sandboxMicroVMUnavailableDefault = "Linux Micro-VM runtime is unavailable: %@"

        static let toolValidationKey = "error.toolValidation.invalidArguments"
        static let toolValidationDefault = "Tool validation failed: %@"

        static let browserBlockedSchemeKey = "error.browser.blockedScheme"
        static let browserBlockedSchemeDefault = "Browser blocked disallowed URL scheme \"%@\"."
        static let browserBlockedHorizonKey = "error.browser.blockedHorizonOrigin"
        static let browserBlockedHorizonDefault = "Split-Horizon shield blocked cross-horizon origin \"%@\"."
        static let browserDownloadLimitKey = "error.browser.downloadExceedsLimit"
        static let browserDownloadLimitDefault = "Quarantined download rejected: file size (%lld bytes) exceeds safety limit."
        static let browserInvalidRefKey = "error.browser.invalidElementRef"
        static let browserInvalidRefDefault = "Interactive DOM element reference [%d] is stale or not found."
        static let browserNavigationFailedKey = "error.browser.navigationFailed"
        static let browserNavigationFailedDefault = "Browser navigation failed: %@"
        static let browserHumanHandoffKey = "error.browser.humanHandoffRequired"
        static let browserHumanHandoffDefault = "Browser paused on \"%@\" (%@) — human takeover required."

        static let harnessMissingResourceKey = "error.harnessDataset.missingResource"
        static let harnessMissingResourceDefault = "Bundled SystemHarness resource is missing: \"%@\"."
        static let harnessInvalidJSONKey = "error.harnessDataset.invalidJSON"
        static let harnessInvalidJSONDefault = "Corrupted SystemHarness JSON manifest: %@"

        static let voiceMicDeniedKey = "error.voice.microphonePermissionDenied"
        static let voiceMicDeniedDefault = "Microphone access denied. Grant permission in macOS System Settings."
        static let voiceModelUnavailableKey = "error.voice.speechModelUnavailable"
        static let voiceModelUnavailableDefault = "On-device speech recognition model is unavailable for the active locale."
        static let voiceCaptureFailedKey = "error.voice.audioCaptureFailed"
        static let voiceCaptureFailedDefault = "Audio capture stream failed to start or was interrupted."

        static let artifactSymlinkKey = "runtime.artifacts.securityWarning.symlink"
        static let artifactSymlinkDefault = "Security quarantine alert: rejected symbolic link attachment \"%@\""
        static let artifactSecretKey = "runtime.artifacts.securityWarning.secret"
        static let artifactSecretDefault = "Security policy alert (CVE-2026-48124): blocked protected or secret file attachment \"%@\""
        static let artifactTooLargeKey = "error.artifact.fileTooLargeDetailed"
        static let artifactTooLargeDefault = "Security resource limit: rejected oversized attachment \"%@\" (%lld bytes exceeds %lld bytes limit)."
        static let artifactInvalidTypeKey = "runtime.artifacts.securityWarning.invalidType"
        static let artifactInvalidTypeDefault = "Security quarantine alert: skipped unsupported or non-regular file \"%@\""

        static let keychainAccessFailedKey = "error.service.keychainAccessFailed"
        static let keychainAccessFailedDefault = "Could not access macOS Keychain. Check app permissions in Keychain Access."
        static let keychainCorruptedKey = "error.service.keychainCorrupted"
        static let keychainCorruptedDefault = "Saved API keys in Keychain could not be read. Re-save your keys in Settings."
        static let gitOperationFailedKey = "error.service.gitOperationFailed"
        static let gitOperationFailedDefault = "Git operation failed."
        static let gitOperationFailedDetailKey = "error.service.gitOperationFailedDetail"
        static let gitOperationFailedDetailDefault = "Git operation failed: %@"
        static let sessionNotFoundKey = "error.service.sessionNotFound"
        static let sessionNotFoundDefault = "Selected session could not be found."
        static let workspaceUnavailableKey = "error.service.workspaceUnavailable"
        static let workspaceUnavailableDefault = "Workspace folder is unavailable or cannot be accessed."
        static let operationFailedKey = "error.service.operationFailed"
        static let operationFailedDefault = "Operation could not be completed."
        static let operationFailedDetailKey = "error.service.operationFailedDetail"
        static let operationFailedDetailDefault = "Operation failed: %@"
        static let networkOfflineKey = "error.network.offline"
        static let networkOfflineDefault = "No internet connection. Check your network and try again."
        static let networkTimeoutKey = "error.network.timeout"
        static let networkTimeoutDefault = "Network request timed out. Please try again."
        static let networkHostUnreachableKey = "error.network.hostUnreachable"
        static let networkHostUnreachableDefault = "Could not reach the remote server. Check the endpoint URL or network."
        static let networkTLSFailedKey = "error.network.tlsFailed"
        static let networkTLSFailedDefault = "Secure TLS connection failed. Check certificates or proxy settings."
        static let operationCancelledKey = "error.service.cancelled"
        static let operationCancelledDefault = "Operation was cancelled."
        static let filePermissionDeniedKey = "error.filesystem.permissionDenied"
        static let filePermissionDeniedDefault = "Permission denied while accessing a file or folder."
        static let fileNotFoundKey = "error.filesystem.notFound"
        static let fileNotFoundDefault = "Requested file or folder was not found."
        static let maxInlineDetailLength = 160
        static let detailEllipsis = "…"
    }

    /// Локализует все кейсы ошибки клиентского и сетевого контура LLM (`LLMRuntimeError`).
    static func errorMessage(_ error: LLMRuntimeError, manager: LanguageManager? = nil) -> String {
        switch error {
        case let .noModelConfigured(module):
            trFormat(
                DomainErrorTokens.llmNoModelKey,
                default: DomainErrorTokens.llmNoModelDefault,
                manager: manager,
                module.bracketedBadge
            )
        case let .missingAPIKey(modelTitle):
            trFormat(
                DomainErrorTokens.llmMissingKeyKey,
                default: DomainErrorTokens.llmMissingKeyDefault,
                manager: manager,
                modelTitle
            )
        case let .invalidEndpoint(provider):
            trFormat(
                DomainErrorTokens.llmInvalidEndpointKey,
                default: DomainErrorTokens.llmInvalidEndpointDefault,
                manager: manager,
                provider
            )
        case let .authenticationFailed(modelTitle, message):
            trFormat(
                DomainErrorTokens.llmAuthFailedKey,
                default: DomainErrorTokens.llmAuthFailedDefault,
                manager: manager,
                modelTitle,
                message
            )
        case let .rateLimitedOrQuotaExhausted(statusCode, message):
            trFormat(
                DomainErrorTokens.llmRateLimitedKey,
                default: DomainErrorTokens.llmRateLimitedDefault,
                manager: manager,
                statusCode,
                message
            )
        case let .serverError(statusCode, message):
            trFormat(
                DomainErrorTokens.llmServerErrorKey,
                default: DomainErrorTokens.llmServerErrorDefault,
                manager: manager,
                statusCode,
                message
            )
        case let .networkFailure(message):
            trFormat(
                DomainErrorTokens.llmNetworkFailureKey,
                default: DomainErrorTokens.llmNetworkFailureDefault,
                manager: manager,
                message
            )
        }
    }

    /// Локализует все кейсы ошибки песочницы и изоляции процессов (`SandboxExecutionError`).
    static func errorMessage(_ error: SandboxExecutionError, manager: LanguageManager? = nil) -> String {
        switch error {
        case let .pathOutsideBoundary(path, rootPath):
            return trFormat(
                DomainErrorTokens.sandboxOutsideBoundaryKey,
                default: DomainErrorTokens.sandboxOutsideBoundaryDefault,
                manager: manager,
                path,
                rootPath
            )
        case let .symlinkEscapeDetected(symlinkPath, resolvedTarget):
            return trFormat(
                DomainErrorTokens.sandboxSymlinkEscapeKey,
                default: DomainErrorTokens.sandboxSymlinkEscapeDefault,
                manager: manager,
                symlinkPath,
                resolvedTarget
            )
        case let .protectedPathMutationAttempt(relativePath):
            return trFormat(
                DomainErrorTokens.sandboxProtectedPathKey,
                default: DomainErrorTokens.sandboxProtectedPathDefault,
                manager: manager,
                relativePath
            )
        case let .capabilityDenied(required):
            let capabilityHex = DomainErrorTokens.hexPrefix + String(required.rawValue, radix: 16, uppercase: true)
            return trFormat(
                DomainErrorTokens.sandboxCapabilityDeniedKey,
                default: DomainErrorTokens.sandboxCapabilityDeniedDefault,
                manager: manager,
                capabilityHex
            )
        case let .scratchDirectoryCreationFailed(reason):
            return trFormat(
                DomainErrorTokens.sandboxScratchFailedKey,
                default: DomainErrorTokens.sandboxScratchFailedDefault,
                manager: manager,
                reason
            )
        case let .snapshotCreationFailed(reason):
            return trFormat(
                DomainErrorTokens.sandboxSnapshotFailedKey,
                default: DomainErrorTokens.sandboxSnapshotFailedDefault,
                manager: manager,
                reason
            )
        case let .executableNotFound(path):
            return trFormat(
                DomainErrorTokens.sandboxExecutableNotFoundKey,
                default: DomainErrorTokens.sandboxExecutableNotFoundDefault,
                manager: manager,
                path
            )
        case let .untrustedHookScriptDigest(scriptPath, actualSHA256):
            return trFormat(
                DomainErrorTokens.sandboxUntrustedHookKey,
                default: DomainErrorTokens.sandboxUntrustedHookDefault,
                manager: manager,
                scriptPath,
                actualSHA256
            )
        case let .timedOut(milliseconds):
            return trFormat(
                DomainErrorTokens.sandboxTimedOutKey,
                default: DomainErrorTokens.sandboxTimedOutDefault,
                manager: manager,
                milliseconds
            )
        case let .processLaunchFailed(reason):
            return trFormat(
                DomainErrorTokens.sandboxProcessLaunchFailedKey,
                default: DomainErrorTokens.sandboxProcessLaunchFailedDefault,
                manager: manager,
                reason
            )
        case let .microVMRuntimeUnavailable(reason):
            return trFormat(
                DomainErrorTokens.sandboxMicroVMUnavailableKey,
                default: DomainErrorTokens.sandboxMicroVMUnavailableDefault,
                manager: manager,
                reason
            )
        }
    }

    /// Локализует ошибку валидации аргументов вызова инструмента (`AgentToolValidationError`).
    static func errorMessage(_ error: AgentToolValidationError, manager: LanguageManager? = nil) -> String {
        trFormat(
            DomainErrorTokens.toolValidationKey,
            default: DomainErrorTokens.toolValidationDefault,
            manager: manager,
            error.message
        )
    }

    /// Локализует ошибки защищённого браузерного контура (`BrowserSandboxError`).
    static func errorMessage(_ error: BrowserSandboxError, manager: LanguageManager? = nil) -> String {
        switch error {
        case let .blockedScheme(scheme):
            return trFormat(
                DomainErrorTokens.browserBlockedSchemeKey,
                default: DomainErrorTokens.browserBlockedSchemeDefault,
                manager: manager,
                scheme
            )
        case let .blockedHorizonOrigin(origin):
            return trFormat(
                DomainErrorTokens.browserBlockedHorizonKey,
                default: DomainErrorTokens.browserBlockedHorizonDefault,
                manager: manager,
                origin
            )
        case let .downloadExceedsSizeLimit(byteCount):
            return trFormat(
                DomainErrorTokens.browserDownloadLimitKey,
                default: DomainErrorTokens.browserDownloadLimitDefault,
                manager: manager,
                byteCount
            )
        case let .invalidElementReference(refIndex):
            return trFormat(
                DomainErrorTokens.browserInvalidRefKey,
                default: DomainErrorTokens.browserInvalidRefDefault,
                manager: manager,
                refIndex
            )
        case let .navigationFailed(reason):
            return trFormat(
                DomainErrorTokens.browserNavigationFailedKey,
                default: DomainErrorTokens.browserNavigationFailedDefault,
                manager: manager,
                reason
            )
        case let .humanHandoffRequired(state):
            let reasonLabel = browserHandoffReasonTitle(state.reason, manager: manager)
            return trFormat(
                DomainErrorTokens.browserHumanHandoffKey,
                default: DomainErrorTokens.browserHumanHandoffDefault,
                manager: manager,
                state.origin,
                reasonLabel
            )
        }
    }

    /// Локализует ошибки загрузчика встроенного набора `SystemHarness` (`SystemHarnessDatasetLoaderError`).
    static func errorMessage(_ error: SystemHarnessDatasetLoaderError, manager: LanguageManager? = nil) -> String {
        switch error {
        case let .missingResource(name):
            trFormat(
                DomainErrorTokens.harnessMissingResourceKey,
                default: DomainErrorTokens.harnessMissingResourceDefault,
                manager: manager,
                name
            )
        case let .invalidJSON(details):
            trFormat(
                DomainErrorTokens.harnessInvalidJSONKey,
                default: DomainErrorTokens.harnessInvalidJSONDefault,
                manager: manager,
                details
            )
        }
    }

    /// Локализует причины сбоя локального голосового ввода (`VoiceInputFailureReason`).
    static func errorMessage(_ reason: VoiceInputFailureReason, manager: LanguageManager? = nil) -> String {
        switch reason {
        case .microphonePermissionDenied:
            tr(DomainErrorTokens.voiceMicDeniedKey, default: DomainErrorTokens.voiceMicDeniedDefault, manager: manager)
        case .speechModelUnavailable:
            tr(
                DomainErrorTokens.voiceModelUnavailableKey,
                default: DomainErrorTokens.voiceModelUnavailableDefault,
                manager: manager
            )
        case .audioCaptureFailed:
            tr(
                DomainErrorTokens.voiceCaptureFailedKey,
                default: DomainErrorTokens.voiceCaptureFailedDefault,
                manager: manager
            )
        }
    }

    /// Локализует предупреждения карантина сессионных артефактов (`AgentArtifactSecurityWarning`).
    static func errorMessage(_ warning: AgentArtifactSecurityWarning, manager: LanguageManager? = nil) -> String {
        switch warning {
        case let .symlinkRejected(path):
            trFormat(
                DomainErrorTokens.artifactSymlinkKey,
                default: DomainErrorTokens.artifactSymlinkDefault,
                manager: manager,
                path
            )
        case let .protectedOrSecretFileBlocked(path):
            trFormat(
                DomainErrorTokens.artifactSecretKey,
                default: DomainErrorTokens.artifactSecretDefault,
                manager: manager,
                path
            )
        case let .fileTooLarge(path, byteCount, maxBytes):
            trFormat(
                DomainErrorTokens.artifactTooLargeKey,
                default: DomainErrorTokens.artifactTooLargeDefault,
                manager: manager,
                path,
                Int64(byteCount),
                Int64(maxBytes)
            )
        case let .invalidFileType(path):
            trFormat(
                DomainErrorTokens.artifactInvalidTypeKey,
                default: DomainErrorTokens.artifactInvalidTypeDefault,
                manager: manager,
                path
            )
        }
    }

    /// Универсальный маршрутизатор локализации любой известной доменной и сервисной ошибки без утечки сырых дампов.
    static func domainErrorMessage(_ error: any Error, manager: LanguageManager? = nil) -> String {
        switch error {
        case let typed as LLMRuntimeError:
            errorMessage(typed, manager: manager)
        case let typed as SandboxExecutionError:
            errorMessage(typed, manager: manager)
        case let typed as AgentToolValidationError:
            errorMessage(typed, manager: manager)
        case let typed as BrowserSandboxError:
            errorMessage(typed, manager: manager)
        case let typed as SystemHarnessDatasetLoaderError:
            errorMessage(typed, manager: manager)
        case let typed as VoiceInputFailureReason:
            errorMessage(typed, manager: manager)
        case let typed as AgentArtifactSecurityWarning:
            errorMessage(typed, manager: manager)
        case let describable as any DomainErrorDescribable:
            errorMessage(describable.userFacingCategory, manager: manager)
        case is CancellationError:
            tr(
                DomainErrorTokens.operationCancelledKey,
                default: DomainErrorTokens.operationCancelledDefault,
                manager: manager
            )
        case let urlError as URLError:
            errorMessage(urlError, manager: manager)
        case let cocoaError as CocoaError:
            errorMessage(cocoaError, manager: manager)
        default:
            compactUserFacingFallback(error.localizedDescription, manager: manager)
        }
    }

    /// Возвращает техническую диагностику ошибки для раскрываемой секции логов (Progressive Disclosure).
    static func technicalErrorDetails(_ error: any Error) -> String? {
        if let describable = error as? any DomainErrorDescribable,
           let detail = describable.technicalErrorDetail?.trimmingCharacters(in: .whitespacesAndNewlines),
           !detail.isEmpty {
            return detail
        }
        let raw = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? String(describing: error) : raw
    }

    private static func errorMessage(
        _ category: UserFacingErrorCategory,
        manager: LanguageManager?
    ) -> String {
        switch category {
        case .keychainAccessFailed:
            return tr(
                DomainErrorTokens.keychainAccessFailedKey,
                default: DomainErrorTokens.keychainAccessFailedDefault,
                manager: manager
            )
        case .keychainDataCorrupted:
            return tr(
                DomainErrorTokens.keychainCorruptedKey,
                default: DomainErrorTokens.keychainCorruptedDefault,
                manager: manager
            )
        case let .gitOperationFailed(detail):
            if let compact = sanitizeInlineDetail(detail) {
                return trFormat(
                    DomainErrorTokens.gitOperationFailedDetailKey,
                    default: DomainErrorTokens.gitOperationFailedDetailDefault,
                    manager: manager,
                    compact
                )
            }
            return tr(
                DomainErrorTokens.gitOperationFailedKey,
                default: DomainErrorTokens.gitOperationFailedDefault,
                manager: manager
            )
        case .sessionNotFound:
            return tr(
                DomainErrorTokens.sessionNotFoundKey,
                default: DomainErrorTokens.sessionNotFoundDefault,
                manager: manager
            )
        case .workspaceUnavailable:
            return tr(
                DomainErrorTokens.workspaceUnavailableKey,
                default: DomainErrorTokens.workspaceUnavailableDefault,
                manager: manager
            )
        case let .operationFailed(detail):
            if let compact = sanitizeInlineDetail(detail) {
                return trFormat(
                    DomainErrorTokens.operationFailedDetailKey,
                    default: DomainErrorTokens.operationFailedDetailDefault,
                    manager: manager,
                    compact
                )
            }
            return tr(
                DomainErrorTokens.operationFailedKey,
                default: DomainErrorTokens.operationFailedDefault,
                manager: manager
            )
        }
    }

    private static func errorMessage(_ error: URLError, manager: LanguageManager?) -> String {
        switch error.code {
        case .cancelled:
            tr(
                DomainErrorTokens.operationCancelledKey,
                default: DomainErrorTokens.operationCancelledDefault,
                manager: manager
            )
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            tr(DomainErrorTokens.networkOfflineKey, default: DomainErrorTokens.networkOfflineDefault, manager: manager)
        case .timedOut:
            tr(DomainErrorTokens.networkTimeoutKey, default: DomainErrorTokens.networkTimeoutDefault, manager: manager)
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            tr(
                DomainErrorTokens.networkHostUnreachableKey,
                default: DomainErrorTokens.networkHostUnreachableDefault,
                manager: manager
            )
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
             .serverCertificateHasBadDate:
            tr(
                DomainErrorTokens.networkTLSFailedKey,
                default: DomainErrorTokens.networkTLSFailedDefault,
                manager: manager
            )
        default:
            trFormat(
                DomainErrorTokens.llmNetworkFailureKey,
                default: DomainErrorTokens.llmNetworkFailureDefault,
                manager: manager,
                error.localizedDescription
            )
        }
    }

    private static func errorMessage(_ error: CocoaError, manager: LanguageManager?) -> String {
        switch error.code {
        case .fileReadNoPermission, .fileWriteNoPermission:
            tr(
                DomainErrorTokens.filePermissionDeniedKey,
                default: DomainErrorTokens.filePermissionDeniedDefault,
                manager: manager
            )
        case .fileNoSuchFile, .fileReadNoSuchFile:
            tr(DomainErrorTokens.fileNotFoundKey, default: DomainErrorTokens.fileNotFoundDefault, manager: manager)
        default:
            compactUserFacingFallback(error.localizedDescription, manager: manager)
        }
    }

    private static func sanitizeInlineDetail(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        if firstLine.count <= DomainErrorTokens.maxInlineDetailLength {
            return firstLine
        }
        return String(firstLine.prefix(DomainErrorTokens.maxInlineDetailLength)) + DomainErrorTokens.detailEllipsis
    }

    private static func compactUserFacingFallback(_ raw: String, manager: LanguageManager?) -> String {
        guard let compact = sanitizeInlineDetail(raw) else {
            return tr(
                DomainErrorTokens.operationFailedKey,
                default: DomainErrorTokens.operationFailedDefault,
                manager: manager
            )
        }
        return compact
    }
}
