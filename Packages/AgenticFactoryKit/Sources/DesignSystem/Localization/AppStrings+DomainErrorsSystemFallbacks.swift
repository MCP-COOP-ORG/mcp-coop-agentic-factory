// ABOUTME: DesignSystem/Localization/AppStrings+DomainErrorsSystemFallbacks.swift
// ROLE: Человекочитаемая двуязычная локализация системных ошибок (UserFacingErrorCategory, URLError, CocoaError) и усечение деталей.
// BOUNDARIES: Запрещены зависимости от Engine/PlatformServices и нелокализованные технические дампы ошибок.
// CONTEXT: Вынесенное расширение локализации системных фолбэков ошибок для AppStrings+DomainErrors (DesignSystem/Localization).

import Domain
import Foundation

extension AppStrings {
    private enum SystemFallbackErrorTokens {
        static let keychainAccessFailedKey = "error.service.keychainAccessFailed"
        static let keychainCorruptedKey = "error.service.keychainCorrupted"
        static let gitOperationFailedKey = "error.service.gitOperationFailed"
        static let gitOperationFailedDetailKey = "error.service.gitOperationFailedDetail"
        static let sessionNotFoundKey = "error.service.sessionNotFound"
        static let workspaceUnavailableKey = "error.service.workspaceUnavailable"
        static let operationFailedKey = "error.service.operationFailed"
        static let operationFailedDetailKey = "error.service.operationFailedDetail"
        static let networkOfflineKey = "error.network.offline"
        static let networkTimeoutKey = "error.network.timeout"
        static let networkHostUnreachableKey = "error.network.hostUnreachable"
        static let networkTLSFailedKey = "error.network.tlsFailed"
        static let operationCancelledKey = "error.service.cancelled"
        static let llmNetworkFailureKey = "error.llm.networkFailure"
        static let filePermissionDeniedKey = "error.filesystem.permissionDenied"
        static let fileNotFoundKey = "error.filesystem.notFound"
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
                manager: manager
            )
        case .keychainDataCorrupted:
            return tr(
                SystemFallbackErrorTokens.keychainCorruptedKey,
                manager: manager
            )
        case let .gitOperationFailed(detail):
            if let compact = sanitizeInlineDetail(detail) {
                return trFormat(
                    SystemFallbackErrorTokens.gitOperationFailedDetailKey,
                    manager: manager,
                    compact
                )
            }
            return tr(
                SystemFallbackErrorTokens.gitOperationFailedKey,
                manager: manager
            )
        case .sessionNotFound:
            return tr(
                SystemFallbackErrorTokens.sessionNotFoundKey,
                manager: manager
            )
        case .workspaceUnavailable:
            return tr(
                SystemFallbackErrorTokens.workspaceUnavailableKey,
                manager: manager
            )
        case let .operationFailed(detail):
            if let compact = sanitizeInlineDetail(detail) {
                return trFormat(
                    SystemFallbackErrorTokens.operationFailedDetailKey,
                    manager: manager,
                    compact
                )
            }
            return tr(
                SystemFallbackErrorTokens.operationFailedKey,
                manager: manager
            )
        }
    }

    static func errorMessage(_ error: URLError, manager: LanguageManager?) -> String {
        switch error.code {
        case .cancelled:
            tr(
                SystemFallbackErrorTokens.operationCancelledKey,
                manager: manager
            )
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            tr(
                SystemFallbackErrorTokens.networkOfflineKey,
                manager: manager
            )
        case .timedOut:
            tr(
                SystemFallbackErrorTokens.networkTimeoutKey,
                manager: manager
            )
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            tr(
                SystemFallbackErrorTokens.networkHostUnreachableKey,
                manager: manager
            )
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
             .serverCertificateHasBadDate:
            tr(
                SystemFallbackErrorTokens.networkTLSFailedKey,
                manager: manager
            )
        default:
            trFormat(
                SystemFallbackErrorTokens.llmNetworkFailureKey,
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
                manager: manager
            )
        case .fileNoSuchFile, .fileReadNoSuchFile:
            tr(
                SystemFallbackErrorTokens.fileNotFoundKey,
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
                manager: manager
            )
        }
        return compact
    }
}
