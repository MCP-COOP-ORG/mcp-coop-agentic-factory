// ABOUTME: DesignSystem/Localization/AppStrings+DomainErrorsSystemFallbacks.swift
// ROLE: Человекочитаемая двуязычная локализация системных ошибок (UserFacingErrorCategory, URLError, CocoaError) и усечение деталей.
// BOUNDARIES: Запрещены зависимости от Engine/PlatformServices и нелокализованные технические дампы ошибок.
// CONTEXT: Вынесенное расширение локализации системных фолбэков ошибок для AppStrings+DomainErrors (DesignSystem/Localization).

import Domain
import Foundation

extension AppStrings {
    private enum SystemFallbackErrorTokens {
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
        static let llmNetworkFailureKey = "error.llm.networkFailure"
        static let llmNetworkFailureDefault = "Network transport failure while contacting LLM provider: %@"
        static let filePermissionDeniedKey = "error.filesystem.permissionDenied"
        static let filePermissionDeniedDefault = "Permission denied while accessing a file or folder."
        static let fileNotFoundKey = "error.filesystem.notFound"
        static let fileNotFoundDefault = "Requested file or folder was not found."
        static let maxInlineDetailLength = 160
        static let detailEllipsis = "…"
    }

    static func errorMessage(
        _ category: UserFacingErrorCategory,
        manager: LanguageManager?
    ) -> String {
        switch category {
        case .keychainAccessFailed:
            return tr(
                SystemFallbackErrorTokens.keychainAccessFailedKey,
                default: SystemFallbackErrorTokens.keychainAccessFailedDefault,
                manager: manager
            )
        case .keychainDataCorrupted:
            return tr(
                SystemFallbackErrorTokens.keychainCorruptedKey,
                default: SystemFallbackErrorTokens.keychainCorruptedDefault,
                manager: manager
            )
        case let .gitOperationFailed(detail):
            if let compact = sanitizeInlineDetail(detail) {
                return trFormat(
                    SystemFallbackErrorTokens.gitOperationFailedDetailKey,
                    default: SystemFallbackErrorTokens.gitOperationFailedDetailDefault,
                    manager: manager,
                    compact
                )
            }
            return tr(
                SystemFallbackErrorTokens.gitOperationFailedKey,
                default: SystemFallbackErrorTokens.gitOperationFailedDefault,
                manager: manager
            )
        case .sessionNotFound:
            return tr(
                SystemFallbackErrorTokens.sessionNotFoundKey,
                default: SystemFallbackErrorTokens.sessionNotFoundDefault,
                manager: manager
            )
        case .workspaceUnavailable:
            return tr(
                SystemFallbackErrorTokens.workspaceUnavailableKey,
                default: SystemFallbackErrorTokens.workspaceUnavailableDefault,
                manager: manager
            )
        case let .operationFailed(detail):
            if let compact = sanitizeInlineDetail(detail) {
                return trFormat(
                    SystemFallbackErrorTokens.operationFailedDetailKey,
                    default: SystemFallbackErrorTokens.operationFailedDetailDefault,
                    manager: manager,
                    compact
                )
            }
            return tr(
                SystemFallbackErrorTokens.operationFailedKey,
                default: SystemFallbackErrorTokens.operationFailedDefault,
                manager: manager
            )
        }
    }

    static func errorMessage(_ error: URLError, manager: LanguageManager?) -> String {
        switch error.code {
        case .cancelled:
            tr(
                SystemFallbackErrorTokens.operationCancelledKey,
                default: SystemFallbackErrorTokens.operationCancelledDefault,
                manager: manager
            )
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            tr(
                SystemFallbackErrorTokens.networkOfflineKey,
                default: SystemFallbackErrorTokens.networkOfflineDefault,
                manager: manager
            )
        case .timedOut:
            tr(
                SystemFallbackErrorTokens.networkTimeoutKey,
                default: SystemFallbackErrorTokens.networkTimeoutDefault,
                manager: manager
            )
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            tr(
                SystemFallbackErrorTokens.networkHostUnreachableKey,
                default: SystemFallbackErrorTokens.networkHostUnreachableDefault,
                manager: manager
            )
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
             .serverCertificateHasBadDate:
            tr(
                SystemFallbackErrorTokens.networkTLSFailedKey,
                default: SystemFallbackErrorTokens.networkTLSFailedDefault,
                manager: manager
            )
        default:
            trFormat(
                SystemFallbackErrorTokens.llmNetworkFailureKey,
                default: SystemFallbackErrorTokens.llmNetworkFailureDefault,
                manager: manager,
                error.localizedDescription
            )
        }
    }

    static func errorMessage(_ error: CocoaError, manager: LanguageManager?) -> String {
        switch error.code {
        case .fileReadNoPermission, .fileWriteNoPermission:
            tr(
                SystemFallbackErrorTokens.filePermissionDeniedKey,
                default: SystemFallbackErrorTokens.filePermissionDeniedDefault,
                manager: manager
            )
        case .fileNoSuchFile, .fileReadNoSuchFile:
            tr(
                SystemFallbackErrorTokens.fileNotFoundKey,
                default: SystemFallbackErrorTokens.fileNotFoundDefault,
                manager: manager
            )
        default:
            compactUserFacingFallback(error.localizedDescription, manager: manager)
        }
    }

    static func sanitizeInlineDetail(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        if firstLine.count <= SystemFallbackErrorTokens.maxInlineDetailLength {
            return firstLine
        }
        return String(firstLine.prefix(SystemFallbackErrorTokens.maxInlineDetailLength)) +
            SystemFallbackErrorTokens.detailEllipsis
    }

    static func compactUserFacingFallback(_ raw: String, manager: LanguageManager?) -> String {
        guard let compact = sanitizeInlineDetail(raw) else {
            return tr(
                SystemFallbackErrorTokens.operationFailedKey,
                default: SystemFallbackErrorTokens.operationFailedDefault,
                manager: manager
            )
        }
        return compact
    }
}
