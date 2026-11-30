// ABOUTME: PlatformServices/Speech/SpeechAnalyzerService.swift
// ROLE: Локальный сервис потокового распознавания речи поверх SpeechAnalyzer и DictationTranscriber macOS 26+.
// BOUNDARIES: Запрещены импорты SwiftUI, утечка AppKit/AVFoundation в UI-слои, обращения к AppStrings и моделям представления.
// CONTEXT: Изолирует аудиозахват CaptureSessionWorker и речевую транскрипцию PlatformServices для голосового ввода через порты AppComposition.

package import Domain
package import Foundation
internal import AppKit
import AVFoundation
import CoreMedia
import Speech

/// Изолированный актор жизненного цикла `AVCaptureSession` на выделенной последовательной очереди вне `@MainActor`.
private actor CaptureSessionWorker {
    private static let queueLabel = "com.mcp-coop.agentic-factory.speech-capture-lifecycle"

    private let queue = DispatchSerialQueue(label: CaptureSessionWorker.queueLabel, qos: .userInitiated)
    private var session: AVCaptureSession?
    private var inputProvider: Any?
    private var isStopped = false

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        // UnownedSerialExecutor использует внутренний указатель очереди на время жизни актора.
        unsafe queue.asUnownedSerialExecutor()
    }

    @available(macOS 27.0, *)
    func prepareSession(
        resolvedLocales: [Locale],
        contextualStrings: [String]
    ) async throws -> (
        analyzer: SpeechAnalyzer,
        primaryTranscriber: DictationTranscriber,
        secondaryTranscriber: DictationTranscriber?
    ) {
        let transcribers = resolvedLocales.map { SpeechAnalyzerService.makeDictationTranscriber(locale: $0) }
        guard let primaryTranscriber = transcribers.first else {
            throw VoiceInputFailureReason.speechModelUnavailable
        }

        if let installationRequest = try await AssetInventory.assetInstallationRequest(supporting: transcribers) {
            try await installationRequest.downloadAndInstall()
        }
        try Task.checkCancellation()

        let analysisContext = AnalysisContext()
        if !contextualStrings.isEmpty {
            analysisContext.contextualStrings[.general] = contextualStrings
        }

        guard let audioDevice = AVCaptureDevice.default(for: .audio) else {
            throw VoiceInputFailureReason.audioCaptureFailed
        }

        let provider = try await CaptureInputSequenceProvider.providerWithSession(
            from: audioDevice,
            compatibleWith: transcribers
        )
        try Task.checkCancellation()

        let analyzer = SpeechAnalyzer(
            inputSequence: provider.analyzerInputs,
            modules: transcribers,
            analysisContext: analysisContext
        )
        inputProvider = provider
        session = provider.captureSession
        return (analyzer, primaryTranscriber, transcribers.dropFirst().first)
    }

    func startRunning() {
        guard !isStopped, inputProvider != nil, let session, !session.isRunning else { return }
        session.startRunning()
    }

    func stopRunning() {
        isStopped = true
        if let session, session.isRunning {
            session.stopRunning()
        }
        session = nil
        inputProvider = nil
    }
}

/// Инфраструктурная реализация `SpeechAnalyzerService` с каскадным выбором до двух системных локалей и билингвальным
/// слиянием.
@MainActor
package final class SpeechAnalyzerService {
    private var activeSessionTask: Task<Void, Never>?
    private var activeSecondaryTask: Task<Void, Never>?
    private var activeAnalyzer: SpeechAnalyzer?
    private var activeCaptureWorker: CaptureSessionWorker?
    private var secondaryFinalizedRuns: [TimedTranscriptionRun] = []
    private var activeRecordingToken: UUID?

    package init() {}

    package var hasActiveSession: Bool {
        activeSessionTask != nil || activeAnalyzer != nil || activeCaptureWorker != nil
    }

    package func startTranscribing(
        preferredLocale: Locale,
        contextualStrings: [String]
    ) -> AsyncThrowingStream<SpeechTranscriptionSegment, any Error> {
        cleanupCurrentSessionSynchronously()
        let token = UUID()
        activeRecordingToken = token

        return AsyncThrowingStream { [weak self] continuation in
            let sessionTask = Task { @MainActor [weak self] in
                guard let self else {
                    continuation.finish()
                    return
                }
                await self.runTranscriptionSession(
                    preferredLocale: preferredLocale,
                    contextualStrings: contextualStrings,
                    continuation: continuation
                )
            }

            self?.activeSessionTask = sessionTask

            continuation.onTermination = { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.stopTranscribingIfMatching(token: token)
                }
            }
        }
    }

    package func stopTranscribing() async {
        let analyzer = activeAnalyzer
        let worker = activeCaptureWorker
        activeCaptureWorker = nil
        cleanupCurrentSessionSynchronously()
        if let worker {
            await worker.stopRunning()
        }
        if let analyzer {
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
    }

    private func stopTranscribingIfMatching(token: UUID) async {
        guard activeRecordingToken == token else { return }
        await stopTranscribing()
    }

    // MARK: - Чистый алгоритм каскадного выбора локалей диктовки

    /// Выбирает до `BilingualTranscriptMerger.maxParallelLocalesCount` установленных локалей в порядке предпочтения
    /// пользователя.
    package nonisolated static func selectCascadeLocales(
        preferredLocale: Locale,
        preferredLanguageIdentifiers: [String],
        currentLocale: Locale = .autoupdatingCurrent,
        installedLocales: [Locale],
        resolveSupported: (Locale) async -> Locale?
    ) async throws(VoiceInputFailureReason) -> [Locale] {
        var candidates: [Locale] = preferredLanguageIdentifiers.map { Locale(identifier: $0) }
        candidates.append(preferredLocale)
        candidates.append(currentLocale)

        let installedIdentifiers = Set(installedLocales.map { $0.identifier(.bcp47) })
        var resolvedInstalled: [Locale] = []
        var resolvedInstalledIDs: Set<String> = []
        var firstSupportedFallback: Locale?

        for candidate in candidates {
            if let supported = await resolveSupported(candidate) {
                let bcp47 = supported.identifier(.bcp47)
                if installedIdentifiers.contains(bcp47) {
                    if resolvedInstalledIDs.insert(bcp47).inserted {
                        resolvedInstalled.append(supported)
                        if resolvedInstalled.count >= BilingualTranscriptMerger.maxParallelLocalesCount {
                            break
                        }
                    }
                } else if firstSupportedFallback == nil {
                    firstSupportedFallback = supported
                }
            }
        }

        if !resolvedInstalled.isEmpty {
            return resolvedInstalled
        }
        if let firstSupportedFallback {
            return [firstSupportedFallback]
        }
        if let firstInstalled = installedLocales.first {
            return [firstInstalled]
        }
        throw .speechModelUnavailable
    }

    // MARK: - Вспомогательные методы жизненного цикла

    private func runTranscriptionSession(
        preferredLocale: Locale,
        contextualStrings: [String],
        continuation: AsyncThrowingStream<SpeechTranscriptionSegment, any Error>.Continuation
    ) async {
        let sessionToken = activeRecordingToken
        do {
            let (primaryTranscriber, secondaryTranscriber, captureWorker) = try await prepareSpeechPipeline(
                preferredLocale: preferredLocale,
                contextualStrings: contextualStrings,
                sessionToken: sessionToken
            )
            if let secondaryTranscriber {
                activeSecondaryTask = startSecondaryTranscriptionTask(transcriber: secondaryTranscriber)
            }
            await captureWorker.startRunning()
            guard !Task.isCancelled, activeRecordingToken == sessionToken else {
                await captureWorker.stopRunning()
                continuation.finish()
                return
            }
            try await streamPrimaryResults(from: primaryTranscriber, continuation: continuation)
            continuation.finish()
        } catch is CancellationError {
            continuation.finish()
        } catch let failure as VoiceInputFailureReason {
            continuation.finish(throwing: failure)
        } catch {
            continuation.finish(throwing: VoiceInputFailureReason.audioCaptureFailed)
        }
    }

    private func prepareSpeechPipeline(
        preferredLocale: Locale,
        contextualStrings: [String],
        sessionToken: UUID?
    ) async throws -> (
        primary: DictationTranscriber,
        secondary: DictationTranscriber?,
        captureWorker: CaptureSessionWorker
    ) {
        try await verifyMicrophoneAuthorization()
        try Task.checkCancellation()

        let resolvedLocales = try await Self.resolveActiveDictationLocales(preferredLocale: preferredLocale)
        try Task.checkCancellation()

        guard #available(macOS 27.0, *) else {
            throw VoiceInputFailureReason.speechModelUnavailable
        }

        let worker = CaptureSessionWorker()
        let prepared = try await worker.prepareSession(
            resolvedLocales: resolvedLocales,
            contextualStrings: contextualStrings
        )
        guard !Task.isCancelled, activeRecordingToken == sessionToken else {
            await worker.stopRunning()
            throw CancellationError()
        }
        activeCaptureWorker = worker
        activeAnalyzer = prepared.analyzer
        secondaryFinalizedRuns.removeAll()

        return (prepared.primaryTranscriber, prepared.secondaryTranscriber, worker)
    }

    private func startSecondaryTranscriptionTask(transcriber: DictationTranscriber) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            do {
                for try await secondaryResult in transcriber.results where secondaryResult.isFinal {
                    if Task.isCancelled {
                        break
                    }
                    guard let self else { break }
                    let runs = Self.extractTimedRuns(
                        from: secondaryResult.text,
                        fallbackRange: secondaryResult.range
                    )
                    self.secondaryFinalizedRuns.append(contentsOf: runs)
                }
            } catch {
                // Ошибки вторичного языкового потока не прерывают основной поток диктовки.
            }
        }
    }

    private func streamPrimaryResults(
        from primaryTranscriber: DictationTranscriber,
        continuation: AsyncThrowingStream<SpeechTranscriptionSegment, any Error>.Continuation
    ) async throws {
        for try await result in primaryTranscriber.results {
            if Task.isCancelled {
                break
            }

            let resolvedText: String
            if result.isFinal, !secondaryFinalizedRuns.isEmpty {
                let primaryRuns = Self.extractTimedRuns(from: result.text, fallbackRange: result.range)
                resolvedText = BilingualTranscriptMerger.merge(
                    primary: primaryRuns,
                    secondary: secondaryFinalizedRuns
                )
                let segmentEndSeconds = result.range.end.seconds
                if segmentEndSeconds.isFinite {
                    secondaryFinalizedRuns.removeAll { $0.endTimeSeconds <= segmentEndSeconds }
                }
            } else {
                resolvedText = String(result.text.characters)
            }

            continuation.yield(SpeechTranscriptionSegment(text: resolvedText, isFinal: result.isFinal))
        }
    }

    private func cleanupCurrentSessionSynchronously() {
        activeRecordingToken = nil
        activeSessionTask?.cancel()
        activeSessionTask = nil
        activeSecondaryTask?.cancel()
        activeSecondaryTask = nil

        if let worker = activeCaptureWorker {
            activeCaptureWorker = nil
            Task {
                await worker.stopRunning()
            }
        }
        activeAnalyzer = nil
        secondaryFinalizedRuns.removeAll()
    }

    private func verifyMicrophoneAuthorization() async throws(VoiceInputFailureReason) {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            return
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            guard granted else {
                throw .microphonePermissionDenied
            }
        case .denied, .restricted:
            throw .microphonePermissionDenied
        @unknown default:
            throw .microphonePermissionDenied
        }
    }

    fileprivate nonisolated static func makeDictationTranscriber(locale: Locale) -> DictationTranscriber {
        let preset = DictationTranscriber.Preset.progressiveLongDictation
        return DictationTranscriber(
            locale: locale,
            contentHints: preset.contentHints,
            transcriptionOptions: preset.transcriptionOptions,
            reportingOptions: preset.reportingOptions.union([.frequentFinalization]),
            attributeOptions: preset.attributeOptions.union([.transcriptionConfidence, .audioTimeRange])
        )
    }

    private static func resolveActiveDictationLocales(preferredLocale: Locale) async throws(VoiceInputFailureReason)
        -> [Locale] {
        let installedLocales = await DictationTranscriber.installedLocales
        return try await selectCascadeLocales(
            preferredLocale: preferredLocale,
            preferredLanguageIdentifiers: Locale.preferredLanguages,
            installedLocales: installedLocales,
            resolveSupported: { candidate in
                await DictationTranscriber.supportedLocale(equivalentTo: candidate)
            }
        )
    }

    private static func extractTimedRuns(
        from attributedText: AttributedString,
        fallbackRange: CMTimeRange
    ) -> [TimedTranscriptionRun] {
        var runs: [TimedTranscriptionRun] = []
        for run in attributedText.runs {
            let text = String(attributedText[run.range].characters)
            guard !text.isEmpty else { continue }
            let confidence = run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self] ?? 0
            let timeRange = run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] ?? fallbackRange
            runs.append(
                TimedTranscriptionRun(
                    text: text,
                    confidence: confidence,
                    startTimeSeconds: timeRange.start.seconds,
                    endTimeSeconds: timeRange.end.seconds
                )
            )
        }
        return runs
    }
}
