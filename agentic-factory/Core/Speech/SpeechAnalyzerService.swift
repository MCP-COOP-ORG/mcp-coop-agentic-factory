//
//  SpeechAnalyzerService.swift
//  MCP Coop: Agentic Factory
//  Core/Speech
//  Системный сервис потокового распознавания речи поверх нативного фреймворка SpeechAnalyzer и DictationTranscriber macOS 26+ с поддержкой системных языков пользователя (SOLID / DIP)
//

import AppKit
@preconcurrency import AVFoundation
import CoreMedia
import Foundation
import Speech

/// Инфраструктурная реализация `SpeechTranscribing` на базе локального движка `SpeechAnalyzer`, `DictationTranscriber` и `CaptureInputSequenceProvider`.
@MainActor
public final class SpeechAnalyzerService: SpeechTranscribing {
    public static let shared = SpeechAnalyzerService()

    private var activeSessionTask: Task<Void, Never>?
    private var activeSecondaryTask: Task<Void, Never>?
    private var activeAnalyzer: SpeechAnalyzer?
    private var activeCaptureSession: AVCaptureSession?
    private var activeInputProvider: CaptureInputSequenceProvider?
    private var secondaryFinalizedRuns: [TimedTranscriptionRun] = []

    public init() {}

    public func startTranscribing(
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

                do {
                    try await self.verifyMicrophoneAuthorization()
                    try Task.checkCancellation()

                    let resolvedLocales = try await Self.resolveActiveDictationLocales(
                        preferredLocale: preferredLocale
                    )
                    try Task.checkCancellation()

                    let transcribers = resolvedLocales.map { Self.makeDictationTranscriber(locale: $0) }
                    guard let primaryTranscriber = transcribers.first else {
                        throw VoiceInputFailureReason.speechModelUnavailable
                    }
                    let secondaryTranscriber = transcribers.dropFirst().first

                    if let installationRequest = try await AssetInventory.assetInstallationRequest(
                        supporting: transcribers
                    ) {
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

                    let captureSession = inputProvider.captureSession
                    self.activeInputProvider = inputProvider
                    self.activeCaptureSession = captureSession
                    self.activeAnalyzer = analyzer
                    self.secondaryFinalizedRuns.removeAll()

                    if let secondaryTranscriber {
                        self.activeSecondaryTask = Task { @MainActor [weak self] in
                            do {
                                for try await secondaryResult in secondaryTranscriber.results where secondaryResult.isFinal {
                                    if Task.isCancelled { break }
                                    guard let self else { break }
                                    let runs = Self.extractTimedRuns(
                                        from: secondaryResult.text,
                                        fallbackRange: secondaryResult.range
                                    )
                                    self.secondaryFinalizedRuns.append(contentsOf: runs)
                                }
                            } catch {
                                // Ошибки вторичного языкового потока не прерывают основной поток диктовки
                            }
                        }
                    }

                    captureSession.startRunning()

                    for try await result in primaryTranscriber.results {
                        if Task.isCancelled { break }

                        let resolvedText: String
                        if result.isFinal && !self.secondaryFinalizedRuns.isEmpty {
                            let primaryRuns = Self.extractTimedRuns(
                                from: result.text,
                                fallbackRange: result.range
                            )
                            resolvedText = BilingualTranscriptMerger.merge(
                                primary: primaryRuns,
                                secondary: self.secondaryFinalizedRuns
                            )
                            let segmentEndSeconds = result.range.end.seconds
                            if segmentEndSeconds.isFinite {
                                self.secondaryFinalizedRuns.removeAll { $0.endTimeSeconds <= segmentEndSeconds }
                            }
                        } else {
                            resolvedText = String(result.text.characters)
                        }

                        continuation.yield(
                            SpeechTranscriptionSegment(
                                text: resolvedText,
                                isFinal: result.isFinal
                            )
                        )
                    }

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch let failure as VoiceInputFailureReason {
                    continuation.finish(throwing: failure)
                } catch {
                    continuation.finish(throwing: VoiceInputFailureReason.audioCaptureFailed)
                }
            }

            self?.activeSessionTask = sessionTask

            continuation.onTermination = { @Sendable [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.stopTranscribing()
                }
            }
        }
    }

    public func stopTranscribing() async {
        let analyzer = activeAnalyzer
        cleanupCurrentSessionSynchronously()
        if let analyzer {
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
    }

    public func openMicrophonePrivacySettings() {
        guard let url = URL(string: AppSystemURLs.microphonePrivacySettings) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Вспомогательные методы жизненного цикла и каскада локалей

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

    private func verifyMicrophoneAuthorization() async throws {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            return
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            guard granted else {
                throw VoiceInputFailureReason.microphonePermissionDenied
            }
        case .denied, .restricted:
            throw VoiceInputFailureReason.microphonePermissionDenied
        @unknown default:
            throw VoiceInputFailureReason.microphonePermissionDenied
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

    /// Каскадный выбор до 2 установленных системных локалей `DictationTranscriber` (например, `ru-RU` и `en-US`) из `Locale.preferredLanguages`.
    private static func resolveActiveDictationLocales(preferredLocale: Locale) async throws -> [Locale] {
        var candidates: [Locale] = []
        for identifier in Locale.preferredLanguages {
            candidates.append(Locale(identifier: identifier))
        }
        candidates.append(preferredLocale)
        candidates.append(.autoupdatingCurrent)

        let installedLocales = await DictationTranscriber.installedLocales
        let installedIdentifiers = Set(installedLocales.map { $0.identifier(.bcp47) })

        var resolvedInstalled: [Locale] = []
        var resolvedInstalledIDs: Set<String> = []
        var firstSupportedFallback: Locale?

        for candidate in candidates {
            if let supported = await DictationTranscriber.supportedLocale(equivalentTo: candidate) {
                let bcp47 = supported.identifier(.bcp47)
                if installedIdentifiers.contains(bcp47) {
                    if !resolvedInstalledIDs.contains(bcp47) {
                        resolvedInstalledIDs.insert(bcp47)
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
        throw VoiceInputFailureReason.speechModelUnavailable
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
