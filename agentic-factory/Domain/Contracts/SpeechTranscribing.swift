//
//  SpeechTranscribing.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Доменный контракт потокового распознавания речи для инверсии зависимостей (SOLID DIP)
//

import Foundation

/// Контракт сервиса потокового распознавания речи и управления системным доступом к микрофону.
@MainActor
public protocol SpeechTranscribing: AnyObject {
    /// Запускает потоковую сессию распознавания речи с учётом предпочитаемой локали и контекстного словаря.
    func startTranscribing(
        preferredLocale: Locale,
        contextualStrings: [String]
    ) -> AsyncThrowingStream<SpeechTranscriptionSegment, any Error>

    /// Плавно завершает активную сессию захвата микрофона и анализатора речи.
    func stopTranscribing() async

    /// Открывает системный раздел «Конфиденциальность и безопасность -> Микрофон» в настройках macOS.
    func openMicrophonePrivacySettings()
}
