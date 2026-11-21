// ABOUTME: PlatformServices/Speech/SpeechAnalyzerService.swift
// ROLE: Локальный сервис потокового распознавания речи поверх SpeechAnalyzer и DictationTranscriber macOS 26+.
// BOUNDARIES: Запрещены импорты SwiftUI, обращения к AppStrings и UI-моделям представления.
// CONTEXT: Модуль PlatformServices (Speech) пакета AgenticFactoryKit.

package import Domain
package import Foundation
internal import AppKit
import AVFoundation
import CoreMedia
import Speech

// periphery:ignore
private enum SpeechAnalyzerTokens {
    static let microphonePrivacySettingsURLString =
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
}

/// Инфраструктурная реализация `SpeechTranscribing` с каскадным выбором до двух системных локалей и билингвальным
/// слиянием.
@MainActor
package final class SpeechAnalyzerService: SpeechTranscribing {
    // periphery:ignore
    package static let shared = SpeechAnalyzerService()

    private var activeSessionTask: Task<Void, Never>?
    private var activeSecondaryTask: Task<Void, Never>?
    private var activeAnalyzer: SpeechAnalyzer?
    private var activeCaptureSession: AVCaptureSession?
    // Удерживает провайдер входного аудиопотока на время жизни активной сессии SpeechAnalyzer.
    // periphery:ignore
    private var activeInputProvider: Any?
    private var secondaryFinalizedRuns: [TimedTranscriptionRun] = []

    package init() {}

    // periphery:ignore
    package var hasActiveSession: Bool {
        activeSessionTask != nil || activeAnalyzer != nil || activeCaptureSession != nil
    }

    package func startTranscribing(
        preferredLocale: Locale,
        contextualStrings: [String]
    ) -> AsyncThrowingStream<SpeechTranscriptionSegment, any Error> {
        cleanupCurrentSessionSynchronously()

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
                    await self?.stopTranscribing()
                }
            }
        }
    }

    package func stopTranscribing() async {
        let analyzer = activeAnalyzer
        cleanupCurrentSessionSynchronously()
        if let analyzer {
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
    }

    // periphery:ignore
    package func openMicrophonePrivacySettings() {
        guard let url = URL(string: SpeechAnalyzerTokens.microphonePrivacySettingsURLString) else { return }
        NSWorkspace.shared.open(url)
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
        do {
            let (primaryTranscriber, secondaryTranscriber, captureSession) = try await prepareSpeechPipeline(
                preferredLocale: preferredLocale,
                contextualStrings: contextualStrings
            )
            if let secondaryTranscriber {
                activeSecondaryTask = startSecondaryTranscriptionTask(transcriber: secondaryTranscriber)
            }
            captureSession.startRunning()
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
        contextualStrings: [String]
    ) async throws -> (
        primary: DictationTranscriber,
        secondary: DictationTranscriber?,
        captureSession: AVCaptureSession
    ) {
        try await verifyMicrophoneAuthorization()
        try Task.checkCancellation()

        let resolvedLocales = try await Self.resolveActiveDictationLocales(preferredLocale: preferredLocale)
        try Task.checkCancellation()

        let transcribers = resolvedLocales.map { Self.makeDictationTranscriber(locale: $0) }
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
        guard #available(macOS 27.0, *) else {
            throw VoiceInputFailureReason.speechModelUnavailable
        }

        let inputProvider = try await CaptureInputSequenceProvider.providerWithSession(
            from: audioDevice,
            compatibleWith: transcribers
        )
        try Task.checkCancellation()

        let analyzer = SpeechAnalyzer(
            inputSequence: inputProvider.analyzerInputs,
            modules: transcribers,
            analysisContext: analysisContext
        )
        activeInputProvider = inputProvider
        activeCaptureSession = inputProvider.captureSession
        activeAnalyzer = analyzer
        secondaryFinalizedRuns.removeAll()

        return (primaryTranscriber, transcribers.dropFirst().first, inputProvider.captureSession)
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
        activeSessionTask?.cancel()
        activeSessionTask = nil
        activeSecondaryTask?.cancel()
        activeSecondaryTask = nil

        if let session = activeCaptureSession, session.isRunning {
            session.stopRunning()
        }
        activeCaptureSession = nil
        activeInputProvider = nil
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

    private static func makeDictationTranscriber(locale: Locale) -> DictationTranscriber {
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
