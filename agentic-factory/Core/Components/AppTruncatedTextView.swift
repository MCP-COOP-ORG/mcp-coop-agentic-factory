//
//  AppTruncatedTextView.swift
//  MCP Coop: Agentic Factory
//  Core/Components
//  Единый переиспользуемый компонент однострочного текста с автоматическим определением усечения (truncation), опциональной подсветкой суффикса (например, расширения файла с точкой) и показом системного тултипа только когда текст не помещается в доступную ширину (100% DRY / SOLID / Zero Magic Numbers)
//

import SwiftUI

/// Универсальный однострочный текстовый компонент с автоматическим расчётом усечения (`isTruncated`).
/// Показывает нативный системный тултип macOS (`.help(...)`) **только тогда, когда реальная ширина полного текста превышает доступную ширину контейнера**.
/// Поддерживает опциональную подсветку суффикса (`highlightedSuffix` + `highlightedSuffixColor`) в рамках единого текстового контейнера без поломки усечения троеточием (`100% DRY`).
public struct AppTruncatedTextView: View {
    public let text: String
    public let font: Font
    public let foregroundStyle: Color
    public var truncationMode: Text.TruncationMode
    public var highlightedSuffix: String?
    public var highlightedSuffixColor: Color?
    public var tooltipText: String?
    public var accessibilityID: String?
    public var expandsToFullWidth: Bool

    @Environment(\.theme) private var theme
    @State private var availableWidth: CGFloat = .zero
    @State private var intrinsicWidth: CGFloat = .zero

    public init(
        _ text: String,
        font: Font,
        foregroundStyle: Color,
        truncationMode: Text.TruncationMode = .tail,
        highlightedSuffix: String? = nil,
        highlightedSuffixColor: Color? = nil,
        tooltipText: String? = nil,
        accessibilityID: String? = nil,
        expandsToFullWidth: Bool = true
    ) {
        self.text = text
        self.font = font
        self.foregroundStyle = foregroundStyle
        self.truncationMode = truncationMode
        self.highlightedSuffix = highlightedSuffix
        self.highlightedSuffixColor = highlightedSuffixColor
        self.tooltipText = tooltipText
        self.accessibilityID = accessibilityID
        self.expandsToFullWidth = expandsToFullWidth
    }

    /// Возвращает `true`, если текст реально усечён многоточием и не помещается в доступную ширину.
    private var isTruncated: Bool {
        let threshold = theme.dimensions.layoutSubpixelThreshold
        return availableWidth > threshold && intrinsicWidth > (availableWidth + threshold)
    }

    /// Текст тултипа, который передаётся в `.help(...)` только при `isTruncated == true`.
    private var activeTooltip: String {
        guard isTruncated else {
            return ""
        }
        return tooltipText ?? text
    }

    /// Единая раскрашенная строка (`AttributedString`): основной текст окрашен в `foregroundStyle`,
    /// а завершающий суффикс (например, `.swift` или `.xcstrings`) — в `highlightedSuffixColor`.
    private var composedAttributedText: AttributedString {
        if let suffix = highlightedSuffix,
           let suffixColor = highlightedSuffixColor,
           !suffix.isEmpty,
           text.hasSuffix(suffix) {
            let stemLength = text.count - suffix.count
            let stem = String(text.prefix(stemLength))

            var result = AttributedString(stem)
            result.foregroundColor = foregroundStyle

            var suffixPart = AttributedString(suffix)
            suffixPart.foregroundColor = suffixColor

            result.append(suffixPart)
            return result
        }

        var plain = AttributedString(text)
        plain.foregroundColor = foregroundStyle
        return plain
    }

    public var body: some View {
        Group {
            if expandsToFullWidth {
                identifiedText
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                identifiedText
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            availableWidth = newWidth
        }
        .background(
            GeometryReader { _ in
                Text(text)
                    .font(font)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .hidden()
                    .accessibilityHidden(true)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { newIntrinsicWidth in
                        intrinsicWidth = newIntrinsicWidth
                    }
            }
        )
        .help(activeTooltip)
    }

    @ViewBuilder
    private var identifiedText: some View {
        if let accessibilityID {
            styledText
                .accessibilityLabel(text)
                .accessibilityIdentifier(accessibilityID)
        } else {
            styledText
        }
    }

    private var styledText: some View {
        Text(composedAttributedText)
            .font(font)
            .lineLimit(1)
            .truncationMode(truncationMode)
    }
}
