// ABOUTME: Domain/ValueObjects/SpeechTranscriptionModels.swift
// ROLE: Модели сегментов речи, аккумулятор склейки промпта и алгоритм билингвального слияния транскриптов.
// BOUNDARIES: Запрещены импорты Speech, AVFoundation и мутабельные сервисы захвата аудио.
// CONTEXT: .context/entities/modules/mod-domain.md

import Foundation

/// Фрагмент распознанной речи из потокового анализатора.
package struct SpeechTranscriptionSegment: Equatable, Sendable {
    package let text: String
    package let isFinal: Bool

    package init(text: String, isFinal: Bool) {
        self.text = text
        self.isFinal = isFinal
    }
}

/// Доменное состояние контроллера голосового ввода промпта.
package enum VoiceRecordingState: Equatable, Sendable {
    case idle
    case recording
    case failed(VoiceInputFailureReason)

    package var isActive: Bool {
        self == .recording
    }

    package var isPermissionDenied: Bool {
        self == .failed(.microphonePermissionDenied)
    }
}

/// Доменный аккумулятор двухфазной склейки текста промпта (Base + Finalized + Volatile).
package struct PromptSpeechTranscriptAccumulator: Equatable, Sendable {
    private static let singleSpaceSeparator = " "

    package private(set) var baseText: String
    package private(set) var finalizedTranscript: String = ""
    package private(set) var volatileTranscript: String = ""

    package init(baseText: String = "") {
        self.baseText = baseText
    }

    /// Применяет новый сегмент речи и возвращает обновлённый полный текст промпта.
    @discardableResult
    package mutating func apply(_ segment: SpeechTranscriptionSegment) -> String {
        let trimmedSegment = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if segment.isFinal {
            if !trimmedSegment.isEmpty {
                finalizedTranscript = Self.joinWithSingleSpace(finalizedTranscript, trimmedSegment)
            }
            volatileTranscript = ""
        } else {
            volatileTranscript = trimmedSegment
        }
        return composedPromptText
    }

    /// Итоговый склеенный текст промпта без дублирующихся пробелов.
    package var composedPromptText: String {
        let spokenPart = Self.joinWithSingleSpace(finalizedTranscript, volatileTranscript)
        return Self.joinWithSingleSpace(baseText, spokenPart)
    }

    private static func joinWithSingleSpace(_ lhs: String, _ rhs: String) -> String {
        guard !lhs.isEmpty else { return rhs }
        guard !rhs.isEmpty else { return lhs }
        if lhs.last?.isWhitespace == true || rhs.first?.isWhitespace == true {
            return lhs + rhs
        }
        return lhs + singleSpaceSeparator + rhs
    }
}

/// Токен распознанной речи с метрикой уверенности и временным интервалом аудиопотока.
package struct TimedTranscriptionRun: Equatable, Sendable {
    package let text: String
    package let confidence: Double
    package let startTimeSeconds: Double
    package let endTimeSeconds: Double

    package init(
        text: String,
        confidence: Double,
        startTimeSeconds: Double,
        endTimeSeconds: Double
    ) {
        self.text = text
        self.confidence = confidence
        self.startTimeSeconds = startTimeSeconds
        self.endTimeSeconds = endTimeSeconds
    }

    /// Длительность пересечения двух временных интервалов в секундах.
    package func overlapDuration(with other: TimedTranscriptionRun) -> Double {
        let overlapStart = max(startTimeSeconds, other.startTimeSeconds)
        let overlapEnd = min(endTimeSeconds, other.endTimeSeconds)
        return max(0, overlapEnd - overlapStart)
    }
}

/// Чистый доменный алгоритм выбора и слияния распознанных слов между основным и вторичным языками.
package enum BilingualTranscriptMerger: Sendable {
    package static let maxParallelLocalesCount: Int = 2
    package static let secondaryConfidenceAdvantageThreshold: Double = 0.15
    package static let minimumSecondaryWordConfidence: Double = 0.65
    package static let lowPrimaryWordConfidenceThreshold: Double = 0.70
    package static let minimumTimeOverlapSeconds: Double = 0.04

    /// Сливает слова основного и вторичного языков по перекрытию времени и метрике confidence.
    package static func merge(
        primary: [TimedTranscriptionRun],
        secondary: [TimedTranscriptionRun]
    ) -> String {
        guard !secondary.isEmpty else {
            return primary.map(\.text).joined()
        }
        guard !primary.isEmpty else {
            return secondary.map(\.text).joined()
        }

        var output = ""
        var usedSecondaryIndices: Set<Int> = []

        for primaryRun in primary {
            var overlappingIndices: [Int] = []
            for (index, secondaryRun) in secondary.enumerated() {
                if secondaryRun.overlapDuration(with: primaryRun) > minimumTimeOverlapSeconds {
                    overlappingIndices.append(index)
                }
            }

            let secondaryAverage = overlappingIndices.isEmpty
                ? 0
                : overlappingIndices.map { secondary[$0].confidence }.reduce(0, +) / Double(overlappingIndices.count)

            let shouldUseSecondary = !overlappingIndices.isEmpty
                && secondaryAverage >= minimumSecondaryWordConfidence
                && (primaryRun.confidence < lowPrimaryWordConfidenceThreshold
                    || secondaryAverage > primaryRun.confidence + secondaryConfidenceAdvantageThreshold)

            if shouldUseSecondary {
                for index in overlappingIndices where !usedSecondaryIndices.contains(index) {
                    usedSecondaryIndices.insert(index)
                    output += secondary[index].text
                }
            } else {
                output += primaryRun.text
            }
        }

        return output
    }
}

/// Словарь технических терминов продукта для контекстного распознавания речи.
package enum PromptSpeechDomainVocabulary: Sendable {
    package static let defaultContextualStrings: [String] = [
        "MCP",
        "Coop",
        "Agentic Factory",
        "Pipeline",
        "Harness",
        "Context",
        "Workspace",
        "Inspector",
        "PromptComposer",
        "SwiftUI"
    ]
}
