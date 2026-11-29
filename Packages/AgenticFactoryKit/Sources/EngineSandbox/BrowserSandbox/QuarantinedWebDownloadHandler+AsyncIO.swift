// ABOUTME: EngineSandbox/BrowserSandbox/QuarantinedWebDownloadHandler+AsyncIO.swift
// ROLE: Фоновое @concurrent чтение и карантинное сохранение скачанных файлов WKDownload с HITL-подтверждением политики.
// BOUNDARIES: Запрещены AppKit/SwiftUI и запись скачанных файлов вне SessionArtifactStore (0o600).
// CONTEXT: Выделенное расширение QuarantinedWebDownloadHandler в модуле EngineSandbox (BrowserSandbox).

import Darwin
import Domain
import Foundation

extension QuarantinedWebDownloadHandler {
    private enum AsyncIOTokens {
        static let missingStagingFileMessage = "Downloaded staging file is missing."
        static let nonRegularStagingFileMessage = "Downloaded staging item is not a regular file."
        static let readStagingFailurePrefix = "Failed to read staged download bytes: "
        static let emptySanitizedNameMessage = "Sanitized download filename is empty."
        static let quarantineFailurePrefix = "Failed to quarantine download: "
    }

    private struct QuarantineStoreInput {
        let artifactStore: any SessionArtifactStoring
        let fileName: String
        let kind: AgentArtifactKind
        let data: Data
        let sessionID: UUID
        let actorTag: AgentActorTag
    }

    func finalizeCompletedDownloadAsync(_ context: TrackedDownloadContext) async {
        guard !isInvalidated else {
            try? FileManager.default.removeItem(at: context.stagingFileURL)
            return
        }
        let currentPolicy = downloadPolicyProvider()
        if currentPolicy == .denyAll {
            try? FileManager.default.removeItem(at: context.stagingFileURL)
            recordFailure(.navigationFailed("Browser downloads are blocked by project policy (denyAll)."))
            recordPolicyBlockedAudit(
                summary: "Browser download '\(context.suggestedFilename)' blocked by denyAll policy.",
                target: context.suggestedFilename
            )
            return
        }

        let stagingResult = await Self.readValidatedStagingDataOffMainActor(
            at: context.stagingFileURL,
            maxDownloadBytes: maxDownloadBytes
        )
        try? FileManager.default.removeItem(at: context.stagingFileURL)
        guard !isInvalidated else { return }

        guard case let .success(data) = stagingResult else {
            if case let .failure(error) = stagingResult {
                recordFailure(error)
            }
            return
        }

        if currentPolicy == .quarantineWithApproval {
            let approved = await requestDownloadApproval(
                suggestedFilename: context.suggestedFilename,
                byteCount: Int64(data.count)
            )
            guard approved, !isInvalidated else { return }
        }

        guard !isInvalidated else { return }
        await storeApprovedDownload(data: data, suggestedFilename: context.suggestedFilename)
    }

    private func requestDownloadApproval(suggestedFilename: String, byteCount: Int64) async -> Bool {
        guard let downloadApprovalHandler else {
            let err = BrowserSandboxError.navigationFailed(
                "Browser download '\(suggestedFilename)' requires HITL approval."
            )
            recordFailure(err)
            recordPolicyBlockedAudit(
                summary: "Browser download '\(suggestedFilename)' blocked: approval handler missing.",
                target: suggestedFilename
            )
            return false
        }

        let approved = await downloadApprovalHandler(sessionID, suggestedFilename, byteCount)
        guard approved else {
            let err = BrowserSandboxError.navigationFailed(
                "Browser download '\(suggestedFilename)' rejected by user."
            )
            recordFailure(err)
            recordPolicyBlockedAudit(
                summary: "Browser download '\(suggestedFilename)' rejected by user approval.",
                target: suggestedFilename
            )
            return false
        }
        return true
    }

    private func storeApprovedDownload(data: Data, suggestedFilename: String) async {
        let sanitizedName = Self.sanitizedDownloadFileName(from: suggestedFilename)
        let kind = AgentArtifactKind.classifyFileName(sanitizedName, forUserAttachment: true)
        let storeInput = QuarantineStoreInput(
            artifactStore: artifactStore,
            fileName: sanitizedName,
            kind: kind,
            data: data,
            sessionID: sessionID,
            actorTag: actorTag
        )
        let storeResult = await Self.storeQuarantinedArtifactOffMainActor(storeInput)
        switch storeResult {
        case let .success(quarantinedItem):
            recordClearSuccess()
            onArtifactQuarantined(quarantinedItem)
        case let .failure(error):
            recordFailure(error)
        }
    }

    @concurrent
    private static func readValidatedStagingDataOffMainActor(
        at stagingFileURL: URL,
        maxDownloadBytes: Int64
    ) async -> Result<Data, BrowserSandboxError> {
        var statBuffer = Darwin.stat()
        // Передача локального буфера stat по адресу валидна на время синхронного вызова Darwin.lstat.
        guard unsafe Darwin.lstat(stagingFileURL.path, &statBuffer) == 0 else {
            return .failure(.navigationFailed(AsyncIOTokens.missingStagingFileMessage))
        }
        guard (statBuffer.st_mode & S_IFMT) == S_IFREG else {
            return .failure(.navigationFailed(AsyncIOTokens.nonRegularStagingFileMessage))
        }
        let actualSize = Int64(max(0, statBuffer.st_size))
        guard actualSize <= maxDownloadBytes else {
            return .failure(.downloadExceedsSizeLimit(actualSize))
        }
        let data: Data
        do {
            data = try Data(contentsOf: stagingFileURL)
        } catch {
            return .failure(.navigationFailed("\(AsyncIOTokens.readStagingFailurePrefix)\(error.localizedDescription)"))
        }
        guard Int64(data.count) <= maxDownloadBytes else {
            return .failure(.downloadExceedsSizeLimit(Int64(data.count)))
        }
        return .success(data)
    }

    @concurrent
    private static func storeQuarantinedArtifactOffMainActor(
        _ input: QuarantineStoreInput
    ) async -> Result<AgentArtifactItem, BrowserSandboxError> {
        do {
            let item = try input.artifactStore.storeGeneratedArtifact(
                fileName: input.fileName,
                kind: input.kind,
                data: input.data,
                sessionID: input.sessionID,
                actorTag: input.actorTag
            )
            return .success(item)
        } catch let storeError as SessionArtifactStoreError {
            let mappedError: BrowserSandboxError = switch storeError {
            case let .fileTooLarge(byteCount, _):
                .downloadExceedsSizeLimit(Int64(byteCount))
            case .emptySanitizedFileName:
                .navigationFailed(AsyncIOTokens.emptySanitizedNameMessage)
            }
            return .failure(mappedError)
        } catch {
            return .failure(
                .navigationFailed("\(AsyncIOTokens.quarantineFailurePrefix)\(error.localizedDescription)")
            )
        }
    }
}
