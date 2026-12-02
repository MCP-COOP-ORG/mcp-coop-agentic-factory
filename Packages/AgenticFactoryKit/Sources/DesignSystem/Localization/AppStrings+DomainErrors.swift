// ABOUTME: DesignSystem/Localization/AppStrings+DomainErrors.swift
// ROLE: Человекочитаемая двуязычная локализация всех доменных ошибок и предупреждений безопасности из Domain/Errors.
// BOUNDARIES: Запрещены зависимости от Engine/PlatformServices и нелокализованные технические дампы ошибок.
// CONTEXT: Предоставляет дружественные пользователю описания и рекомендации для сбоев рантайма и песочницы.

package import Domain
import Foundation

package extension AppStrings {
    private enum DomainErrorTokens {
        static let llmNoModelKey = "error.llm.noModelConfigured"
        static let llmMissingKeyKey = "error.llm.missingAPIKey"
        static let llmInvalidEndpointKey = "error.llm.invalidEndpoint"
        static let llmAuthFailedKey = "error.llm.authenticationFailed"
        static let llmRateLimitedKey = "error.llm.rateLimited"
        static let llmServerErrorKey = "error.llm.serverError"
        static let llmNetworkFailureKey = "error.llm.networkFailure"
        static let sandboxOutsideBoundaryKey = "error.sandbox.pathOutsideBoundary"
        static let sandboxSymlinkEscapeKey = "error.sandbox.symlinkEscape"
        static let sandboxProtectedPathKey = "error.sandbox.protectedPathMutation"
        static let sandboxCapabilityDeniedKey = "error.sandbox.capabilityDenied"
        static let hexPrefix = "0x"
        static let hexRadix = 16
        static let sandboxScratchFailedKey = "error.sandbox.scratchCreationFailed"
        static let sandboxSnapshotFailedKey = "error.sandbox.snapshotCreationFailed"
        static let sandboxExecutableNotFoundKey = "error.sandbox.executableNotFound"
        static let sandboxUntrustedHookKey = "error.sandbox.untrustedHookDigest"
        static let sandboxTimedOutKey = "error.sandbox.timedOut"
        static let sandboxProcessLaunchFailedKey = "error.sandbox.processLaunchFailed"
        static let sandboxMicroVMUnavailableKey = "error.sandbox.microVMUnavailable"
        static let toolValidationKey = "error.toolValidation.invalidArguments"
        static let browserBlockedSchemeKey = "error.browser.blockedScheme"
        static let browserBlockedHorizonKey = "error.browser.blockedHorizonOrigin"
        static let browserDownloadLimitKey = "error.browser.downloadExceedsLimit"
        static let browserInvalidRefKey = "error.browser.invalidElementRef"
        static let browserNavigationFailedKey = "error.browser.navigationFailed"
        static let browserHumanHandoffKey = "error.browser.humanHandoffRequired"
        static let harnessMissingResourceKey = "error.harnessDataset.missingResource"
        static let harnessInvalidJSONKey = "error.harnessDataset.invalidJSON"
        static let voiceMicDeniedKey = "error.voice.microphonePermissionDenied"
        static let voiceModelUnavailableKey = "error.voice.speechModelUnavailable"
        static let voiceCaptureFailedKey = "error.voice.audioCaptureFailed"
        static let artifactSymlinkKey = "runtime.artifacts.securityWarning.symlink"
        static let artifactSecretKey = "runtime.artifacts.securityWarning.secret"
        static let artifactTooLargeKey = "error.artifact.fileTooLargeDetailed"
        static let artifactInvalidTypeKey = "runtime.artifacts.securityWarning.invalidType"
        static let operationCancelledKey = "error.service.cancelled"
    }

    /// Локализует все кейсы ошибки клиентского и сетевого контура LLM (`LLMRuntimeError`).
    static func errorMessage(_ error: LLMRuntimeError, manager: LanguageManager? = nil) -> String {
        switch error {
        case let .noModelConfigured(module):
            trFormat(
                DomainErrorTokens.llmNoModelKey,
                manager: manager,
                AppStrings.cognitiveNodeTitle(module, manager: manager)
            )
        case let .missingAPIKey(modelTitle):
            trFormat(
                DomainErrorTokens.llmMissingKeyKey,
                manager: manager,
                modelTitle
            )
        case let .invalidEndpoint(provider):
            trFormat(
                DomainErrorTokens.llmInvalidEndpointKey,
                manager: manager,
                provider
            )
        case let .authenticationFailed(modelTitle, message):
            trFormat(
                DomainErrorTokens.llmAuthFailedKey,
                manager: manager,
                modelTitle,
                message
            )
        case let .rateLimitedOrQuotaExhausted(statusCode, message):
            trFormat(
                DomainErrorTokens.llmRateLimitedKey,
                manager: manager,
                statusCode,
                message
            )
        case let .serverError(statusCode, message):
            trFormat(
                DomainErrorTokens.llmServerErrorKey,
                manager: manager,
                statusCode,
                message
            )
        case let .networkFailure(message):
            trFormat(
                DomainErrorTokens.llmNetworkFailureKey,
                manager: manager,
                message
            )
        }
    }

    /// Локализует все кейсы ошибки песочницы и изоляции процессов (`SandboxExecutionError`).
    static func errorMessage(_ error: SandboxExecutionError, manager: LanguageManager? = nil) -> String {
        if let boundaryMessage = sandboxBoundaryErrorMessage(error, manager: manager) {
            return boundaryMessage
        }
        return sandboxRuntimeErrorMessage(error, manager: manager)
    }

    private static func sandboxBoundaryErrorMessage(
        _ error: SandboxExecutionError,
        manager: LanguageManager?
    ) -> String? {
        switch error {
        case let .pathOutsideBoundary(path, rootPath):
            return trFormat(
                DomainErrorTokens.sandboxOutsideBoundaryKey,
                manager: manager,
                path,
                rootPath
            )
        case let .symlinkEscapeDetected(symlinkPath, resolvedTarget):
            return trFormat(
                DomainErrorTokens.sandboxSymlinkEscapeKey,
                manager: manager,
                symlinkPath,
                resolvedTarget
            )
        case let .protectedPathMutationAttempt(relativePath):
            return trFormat(
                DomainErrorTokens.sandboxProtectedPathKey,
                manager: manager,
                relativePath
            )
        case let .capabilityDenied(required):
            let capabilityHex = DomainErrorTokens.hexPrefix +
                String(required.rawValue, radix: DomainErrorTokens.hexRadix, uppercase: true)
            return trFormat(
                DomainErrorTokens.sandboxCapabilityDeniedKey,
                manager: manager,
                capabilityHex
            )
        default:
            return nil
        }
    }

    private static func sandboxRuntimeErrorMessage(
        _ error: SandboxExecutionError,
        manager: LanguageManager?
    ) -> String {
        switch error {
        case let .scratchDirectoryCreationFailed(reason):
            trFormat(
                DomainErrorTokens.sandboxScratchFailedKey,
                manager: manager,
                reason
            )
        case let .snapshotCreationFailed(reason):
            trFormat(
                DomainErrorTokens.sandboxSnapshotFailedKey,
                manager: manager,
                reason
            )
        case let .executableNotFound(path):
            trFormat(
                DomainErrorTokens.sandboxExecutableNotFoundKey,
                manager: manager,
                path
            )
        case let .untrustedHookScriptDigest(scriptPath, actualSHA256):
            trFormat(
                DomainErrorTokens.sandboxUntrustedHookKey,
                manager: manager,
                scriptPath,
                actualSHA256
            )
        case let .timedOut(milliseconds):
            trFormat(
                DomainErrorTokens.sandboxTimedOutKey,
                manager: manager,
                milliseconds
            )
        case let .processLaunchFailed(reason):
            trFormat(
                DomainErrorTokens.sandboxProcessLaunchFailedKey,
                manager: manager,
                reason
            )
        case let .microVMRuntimeUnavailable(reason):
            trFormat(
                DomainErrorTokens.sandboxMicroVMUnavailableKey,
                manager: manager,
                reason
            )
        case .pathOutsideBoundary, .symlinkEscapeDetected, .protectedPathMutationAttempt, .capabilityDenied:
            sandboxBoundaryErrorMessage(error, manager: manager) ?? ""
        }
    }

    /// Локализует ошибку валидации аргументов вызова инструмента (`AgentToolValidationError`).
    static func errorMessage(_ error: AgentToolValidationError, manager: LanguageManager? = nil) -> String {
        trFormat(
            DomainErrorTokens.toolValidationKey,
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
                manager: manager,
                scheme
            )
        case let .blockedHorizonOrigin(origin):
            return trFormat(
                DomainErrorTokens.browserBlockedHorizonKey,
                manager: manager,
                origin
            )
        case let .downloadExceedsSizeLimit(byteCount):
            return trFormat(
                DomainErrorTokens.browserDownloadLimitKey,
                manager: manager,
                byteCount
            )
        case let .invalidElementReference(refIndex):
            return trFormat(
                DomainErrorTokens.browserInvalidRefKey,
                manager: manager,
                refIndex
            )
        case let .navigationFailed(reason):
            return trFormat(
                DomainErrorTokens.browserNavigationFailedKey,
                manager: manager,
                reason
            )
        case let .humanHandoffRequired(state):
            let reasonLabel = browserHandoffReasonTitle(state.reason, manager: manager)
            return trFormat(
                DomainErrorTokens.browserHumanHandoffKey,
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
                manager: manager,
                name
            )
        case let .invalidJSON(details):
            trFormat(
                DomainErrorTokens.harnessInvalidJSONKey,
                manager: manager,
                details
            )
        }
    }

    /// Локализует причины сбоя локального голосового ввода (`VoiceInputFailureReason`).
    static func errorMessage(_ reason: VoiceInputFailureReason, manager: LanguageManager? = nil) -> String {
        switch reason {
        case .microphonePermissionDenied:
            tr(DomainErrorTokens.voiceMicDeniedKey, manager: manager)
        case .speechModelUnavailable:
            tr(
                DomainErrorTokens.voiceModelUnavailableKey,
                manager: manager
            )
        case .audioCaptureFailed:
            tr(
                DomainErrorTokens.voiceCaptureFailedKey,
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
                manager: manager,
                path
            )
        case let .protectedOrSecretFileBlocked(path):
            trFormat(
                DomainErrorTokens.artifactSecretKey,
                manager: manager,
                path
            )
        case let .fileTooLarge(path, byteCount, maxBytes):
            trFormat(
                DomainErrorTokens.artifactTooLargeKey,
                manager: manager,
                path,
                Int64(byteCount),
                Int64(maxBytes)
            )
        case let .invalidFileType(path):
            trFormat(
                DomainErrorTokens.artifactInvalidTypeKey,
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
}
