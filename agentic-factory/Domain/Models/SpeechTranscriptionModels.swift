//
//  SpeechTranscriptionModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models
//  Чистые доменные модели состояния голосового ввода, склейки потоковой транскрибации и билингвального слияния сегментов (Clean Architecture / SOLID / DRY)
//

import Foundation

/// Фрагмент распознанной речи из потокового анализатора.
public struct SpeechTranscriptionSegment: Equatable, Sendable {
    /// Распознанный текст текущего сегмента речи.
    public let text: String
    /// Признак финальной фиксации сегмента (`true` — фраза завершена, `false` — промежуточная гипотеза на лету).
    public let isFinal: Bool

    public init(text: String, isFinal: Bool) {
        self.text = text
        self.isFinal = isFinal
    }
}

/// Типизированные бизнес-причины отказа голосового ввода.
public enum VoiceInputFailureReason: String, Equatable, Sendable, Error {
    /// Пользователь отклонил или ограничил доступ к микрофону в настройках macOS.
    case microphonePermissionDenied
    /// На устройстве недоступна локальная языковая модель распознавания речи.
    case speechModelUnavailable
    /// Ошибка захвата аудиопотока с системного аудиоустройства.
    case audioCaptureFailed
}

/// Доменное состояние контроллера голосового ввода промпта.
public enum VoiceRecordingState: Equatable, Sendable {
    /// Голосовой ввод не активен.
    case idle
    /// Идёт активная запись с микрофона и потоковая транскрибация.
    case recording
    /// Запись остановлена из-за ошибки (например, нет доступа к микрофону).
    case failed(VoiceInputFailureReason)

    /// Признак активной записи голоса (кнопка в активном режиме).
    public var isActive: Bool {
        self == .recording
    }

    /// Признак отказа в доступе к микрофону, требующего перехода в системные настройки macOS.
    public var isPermissionDenied: Bool {
        self == .failed(.microphonePermissionDenied)
    }
}

/// Доменный аккумулятор двухфазной склейки текста промпта (`Base + Finalized + Volatile`) по стандарту Cursor / ChatGPT.
public struct PromptSpeechTranscriptAccumulator: Equatable, Sendable {
    private static let singleSpaceSeparator = " "

    /// Исходный текст, который уже находился в поле ввода до старта записи голоса.
    public private(set) var baseText: String
    /// Зафиксированные завершённые фразы текущей сессии записи (`isFinal == true`).
    public private(set) var finalizedTranscript: String = ""
    /// Текущая произносимая фраза в реальном времени (`isFinal == false`).
    public private(set) var volatileTranscript: String = ""

    public init(baseText: String = "") {
        self.baseText = baseText
    }

    /// Применяет новый сегмент распознанной речи и возвращает обновлённый полный текст промпта.
    @discardableResult
    public mutating func apply(_ segment: SpeechTranscriptionSegment) -> String {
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
    public var composedPromptText: String {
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

/// Токен распознанной речи с метрикой уверенности (`0.0...1.0`) и временным интервалом аудиопотока.
public struct TimedTranscriptionRun: Equatable, Sendable {
    public let text: String
    public let confidence: Double
    public let startTimeSeconds: Double
    public let endTimeSeconds: Double

    public init(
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
    public func overlapDuration(with other: TimedTranscriptionRun) -> Double {
        let overlapStart = max(startTimeSeconds, other.startTimeSeconds)
        let overlapEnd = min(endTimeSeconds, other.endTimeSeconds)
        return max(0, overlapEnd - overlapStart)
    }
}

/// Чистый доменный алгоритм выбора и слияния распознанных слов между основным и вторичным системными языками (например, `ru-RU` и `en-US`).
public enum BilingualTranscriptMerger: Sendable {
    /// Максимальное число параллельных системных языковых модулей в одной сессии `SpeechAnalyzer`.
    public static let maxParallelLocalesCount: Int = 2
    /// Минимальное преимущество уверенности вторичного языка над основным для замены слова.
    public static let secondaryConfidenceAdvantageThreshold: Double = 0.15
    /// Минимально допустимая уверенность распознавания во вторичном языке.
    public static let minimumSecondaryWordConfidence: Double = 0.65
    /// Порог просадки уверенности основного языка, при котором проверяется гипотеза второго языка.
    public static let lowPrimaryWordConfidenceThreshold: Double = 0.70
    /// Минимальное перекрытие таймкодов двух слов в секундах для сопоставления.
    public static let minimumTimeOverlapSeconds: Double = 0.04

    /// Сливает слова основного (`primary`) и вторичного (`secondary`) языков по перекрытию времени и уверенности `confidence`.
    public static func merge(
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

/// Доменный словарь технических терминов продукта для контекстного распознавания (`AnalysisContext.contextualStrings`).
public enum PromptSpeechDomainVocabulary: Sendable {
    nonisolated public static let defaultContextualStrings: [String] = [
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
