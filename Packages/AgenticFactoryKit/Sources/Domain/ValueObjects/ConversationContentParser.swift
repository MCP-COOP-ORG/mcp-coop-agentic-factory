// ABOUTME: Domain/ValueObjects/ConversationContentParser.swift
// ROLE: Чистый доменный парсер legacy inline-шагов инструментов из истории ответов агента.
// BOUNDARIES: Запрещены зависимости от SwiftUI, сессионных хранилищ и сетевых стримов.
// CONTEXT: Извлечение структурированных шагов инструментов из текстовой истории в Domain (подсчёт диффов вынесен в +LineDiff).

import Foundation

private enum ConversationParserTokens: Sendable {
    static let openParenthesisCharacter: Character = "("
    static let closeParenthesisCharacter: Character = ")"
    static let newlineCharacter: Character = AgentToolTokens.newlineCharacter
    static let newlineString = AgentToolTokens.newlineString
    static let maxConsecutiveNewlines = 2
}

/// Чистый доменный парсер содержимого ответов агента и вычисления метрик изменений.
package enum ConversationContentParser: Sendable {
    /// Извлекает строки статуса вызова инструментов из старых сессий в структурированные шаги.
    package static func extractLegacyInlineToolSteps(
        from rawText: String
    ) -> (cleanedText: String, extractedSteps: [ConversationAgentStepItem]) {
        var cleanedLines: [String] = []
        var extractedSteps: [ConversationAgentStepItem] = []

        let lines = rawText.components(separatedBy: ConversationParserTokens.newlineString)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix(AgentToolTokens.inlineChatToolPrefix) {
                if let step = parseLegacyInlineToolStep(from: trimmed) {
                    extractedSteps.append(step)
                }
            } else {
                cleanedLines.append(line)
            }
        }

        let rawCleaned = cleanedLines.joined(separator: ConversationParserTokens.newlineString)
        let cleanedText = collapseExcessNewlines(in: rawCleaned).trimmingCharacters(in: .whitespacesAndNewlines)
        return (cleanedText: cleanedText, extractedSteps: extractedSteps)
    }

    private static func parseLegacyInlineToolStep(from line: String) -> ConversationAgentStepItem? {
        let afterPrefix = line.dropFirst(AgentToolTokens.inlineChatToolPrefix.count)
            .trimmingCharacters(in: .whitespaces)
        guard !afterPrefix.isEmpty else { return nil }

        let toolName: String
        let targetLabel: String?

        if let firstParen = afterPrefix.firstIndex(of: ConversationParserTokens.openParenthesisCharacter),
           let lastParen = afterPrefix.lastIndex(of: ConversationParserTokens.closeParenthesisCharacter),
           firstParen < lastParen {
            toolName = String(afterPrefix[..<firstParen]).trimmingCharacters(in: .whitespaces)
            let argRaw = String(afterPrefix[afterPrefix.index(after: firstParen) ..< lastParen])
                .trimmingCharacters(in: .whitespaces)
            targetLabel = argRaw.isEmpty ? nil : argRaw
        } else {
            toolName = afterPrefix
            targetLabel = nil
        }

        guard !toolName.isEmpty else { return nil }

        let kind: ConversationProcessKind
        let isFileOperation: Bool
        if let toolKind = AgentToolKind(rawValue: toolName) {
            kind = .tool(toolKind)
            isFileOperation = toolKind.isFileOperation
        } else {
            kind = .custom(toolName)
            isFileOperation = false
        }
        let filePath = isFileOperation ? targetLabel : nil

        return ConversationAgentStepItem(
            kind: kind,
            title: toolName,
            targetLabel: targetLabel,
            filePath: filePath,
            diffStat: nil,
            durationMilliseconds: nil,
            status: .succeeded,
            detailContent: nil,
            blobReference: nil
        )
    }

    private static func collapseExcessNewlines(in text: String) -> String {
        var result = ""
        var consecutiveNewlines = 0

        for char in text {
            if char == ConversationParserTokens.newlineCharacter {
                consecutiveNewlines += 1
                if consecutiveNewlines <= ConversationParserTokens.maxConsecutiveNewlines {
                    result.append(char)
                }
            } else {
                consecutiveNewlines = 0
                result.append(char)
            }
        }

        return result
    }
}
