// ABOUTME: Domain/Errors/VoiceInputFailureReason.swift
// ROLE: Типизированные причины сбоя голосового ввода и локального распознавания речи macOS.
// BOUNDARIES: Запрещены зависимости от AVFoundation, Speech и UI-бандла AppStrings.
// CONTEXT: Причины сбоев аудио-захвата и транскрипции для передачи в состояние композера сообщений.

package import Foundation

/// Типизированные бизнес-причины отказа голосового ввода.
package enum VoiceInputFailureReason: String, Equatable, Sendable, Error, Codable, LocalizedError {
    /// Пользователь отклонил или ограничил доступ к микрофону в системных настройках macOS.
    case microphonePermissionDenied
    /// На устройстве недоступна локальная языковая модель распознавания речи.
    case speechModelUnavailable
    /// Ошибка захвата аудиопотока с системного аудиоустройства.
    case audioCaptureFailed

    package var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            "Microphone access is denied in macOS System Settings."
        case .speechModelUnavailable:
            "On-device speech recognition model is unavailable."
        case .audioCaptureFailed:
            "Audio capture failed on the active input device."
        }
    }
}
