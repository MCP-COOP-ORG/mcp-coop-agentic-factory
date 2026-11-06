//
//  AgentDiffTextViewThemeAdapter.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/DiffViewer/Models
//  Адаптер активной темы оформления ThemePalette для рендеринга ханков диффа в STTextView (TextKit 2) (SRP / DRY / Zero Magic Numbers)
//

import AppKit
import STTextView
import SwiftUI

/// Канонические синтаксические токены форматирования колонки номеров строк и префиксов в `STTextView` (`Zero Magic Strings`).
nonisolated public enum AgentDiffTextSyntaxTokens {
    public static let lineNumberPadCharacter: Character = " "
    public static let columnSeparator = " "
    public static let prefixTrailingSeparator = "  "
    public static let newlineSeparator = "\n"
}

/// Адаптер темы оформления для формирования `NSAttributedString` ханка диффа и конфигурации `STTextView` (`100% DRY`).
@MainActor
public enum AgentDiffTextViewThemeAdapter {
    /// Формирует массив построчных `NSAttributedString` для прямой отрисовки строк ханка диффа:
    /// выровненная левая колонка номеров строк (`old | new`), символ изменения (`+` / `-` / ` `) и код справа (`AC-3`).
    public static func makeLineAttributedStrings(
        for lines: [AgentDiffLine],
        in theme: any ThemePalette
    ) -> [NSAttributedString] {
        let metrics = theme.dimensions.diffViewer
        let digitsWidth = metrics.lineNumberColumnDigitsWidth
        let font = NSFont.monospacedSystemFont(ofSize: metrics.codeFontSize, weight: .regular)

        let lineNumberColor = theme.resolvedSRGBNSColor(theme.textMuted)
        let contextTextColor = theme.resolvedSRGBNSColor(theme.textSecondary)
        let addedTextColor = theme.resolvedSRGBNSColor(theme.statusSuccess)
        let deletedTextColor = theme.resolvedSRGBNSColor(theme.statusError)

        let gutterAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: lineNumberColor
        ]

        return lines.map { line in
            let oldNumberText = formatLineNumber(line.oldLineNumber, width: digitsWidth)
            let newNumberText = formatLineNumber(line.newLineNumber, width: digitsWidth)
            let gutterPrefix = "\(oldNumberText)\(AgentDiffTextSyntaxTokens.columnSeparator)\(newNumberText)\(AgentDiffTextSyntaxTokens.columnSeparator)"
            let codeSegment = "\(line.kind.prefixSymbol)\(AgentDiffTextSyntaxTokens.prefixTrailingSeparator)\(line.text)"

            let codeTextColor: NSColor
            switch line.kind {
            case .context:
                codeTextColor = contextTextColor
            case .added:
                codeTextColor = addedTextColor
            case .deleted:
                codeTextColor = deletedTextColor
            }

            let codeAttributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: codeTextColor
            ]

            let lineResult = NSMutableAttributedString(string: gutterPrefix, attributes: gutterAttributes)
            lineResult.append(NSAttributedString(string: codeSegment, attributes: codeAttributes))
            return lineResult
        }
    }

    /// Формирует объединённую атрибутированную строку (`NSAttributedString`) для массива строк одного ханка (`[AgentDiffLine]`).
    public static func makeAttributedString(
        for lines: [AgentDiffLine],
        in theme: any ThemePalette
    ) -> NSAttributedString {
        let lineStrings = makeLineAttributedStrings(for: lines, in: theme)
        let result = NSMutableAttributedString()
        let metrics = theme.dimensions.diffViewer
        let font = NSFont.monospacedSystemFont(ofSize: metrics.codeFontSize, weight: .regular)
        let newlineAttr = NSAttributedString(
            string: AgentDiffTextSyntaxTokens.newlineSeparator,
            attributes: [.font: font]
        )

        for (index, lineString) in lineStrings.enumerated() {
            result.append(lineString)
            if index < (lineStrings.count - 1) {
                result.append(newlineAttr)
            }
        }
        return result
    }

    /// Возвращает цвет полноширинной фоновой заливки строки диффа в `STTextView` (`nil` для неизменённого контекста).
    public static func lineBackgroundFillColor(
        for kind: AgentDiffLineKind,
        in theme: any ThemePalette
    ) -> NSColor? {
        switch kind {
        case .context:
            return nil
        case .added:
            return theme.resolvedSRGBNSColor(theme.statusSuccess)
                .withAlphaComponent(AppAnimations.diffAddedLineBackgroundOpacity)
        case .deleted:
            return theme.resolvedSRGBNSColor(theme.statusError)
                .withAlphaComponent(AppAnimations.diffDeletedLineBackgroundOpacity)
        }
    }

    /// Форматирует целочисленный номер строки с выравниванием пробелами слева до `width` символов.
    public static func formatLineNumber(_ number: Int?, width: Int) -> String {
        let raw = number.map(String.init) ?? ""
        guard raw.count < width else {
            return raw
        }
        let paddingCount = width - raw.count
        let padding = String(repeating: AgentDiffTextSyntaxTokens.lineNumberPadCharacter, count: paddingCount)
        return padding + raw
    }
}
