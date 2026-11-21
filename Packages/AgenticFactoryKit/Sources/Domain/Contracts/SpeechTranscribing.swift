// ABOUTME: Domain/Contracts/SpeechTranscribing.swift
// ROLE: Платформенный мост потокового распознавания речи и системных разрешений микрофона.
// BOUNDARIES: Запрещены зависимости от AVFoundation, Speech.framework и AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

/// Контракт сервиса потокового распознавания речи и управления доступом к микрофону.
@MainActor
package protocol SpeechTranscribing: AnyObject, Sendable {
    /// Запускает потоковую сессию распознавания речи с учётом предпочитаемой локали и контекстного словаря.
    // periphery:ignore
    func startTranscribing(
        preferredLocale: Locale,
        contextualStrings: [String]
    ) -> AsyncThrowingStream<SpeechTranscriptionSegment, any Error>

    /// Плавно завершает активную сессию захвата микрофона и анализатора речи.
    // periphery:ignore
    func stopTranscribing() async

    /// Открывает системный раздел настроек конфиденциальности микрофона в macOS.
    // periphery:ignore
    func openMicrophonePrivacySettings()
}
