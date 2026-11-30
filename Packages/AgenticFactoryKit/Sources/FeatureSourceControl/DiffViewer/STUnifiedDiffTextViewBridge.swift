// ABOUTME: FeatureSourceControl/DiffViewer/STUnifiedDiffTextViewBridge.swift
// ROLE: Мост только для чтения к STTextView (TextKit 2) для быстрого рендеринга объединённых многосекционных диффов.
// BOUNDARIES: Инкапсулирует internal import STTextView и AppKit; не экспортирует типы SDK или NSView наружу модуля.
// CONTEXT: Используется в MultiFileDiffViewerModalWidget и ShadowDryRunReviewModalWidget для подсветки синтаксиса и диффов.

internal import AppKit
internal import STTextView
import DesignSystem
import Domain
import Foundation
import SwiftUI

private enum DiffMetrics {
    static let lineNumberDigitsWidth = 4
    static let codeFontSize: CGFloat = DSTypography.codeFontSize
    static let codeLineHeight: CGFloat = DSControlMetrics.codeLineHeight
    static let verticalCenterRatio: CGFloat = 0.5
    static let minViewportHeight: CGFloat = 44
    static let horizontalTrailingPadding: CGFloat = DSSpacing.lg
    static let lineFillOpacity: Double = 0.14
    static let padCharacter: Character = " "
    static let columnSeparator = " "
    static let prefixTrailingSeparator = "  "
    static let topLongestLineSampleCount = 3
    static let tabWeight = 4
    static let nonASCIIWeight = 2
    static let maxCachedHunkWidths = 512
}

@MainActor
final class DiffHunkWidthCache {
    private struct CacheKey: Hashable {
        let hunkID: UUID
        let lineCount: Int
    }

    private var widthByKey: [CacheKey: CGFloat] = [:]

    func maxLineWidth(for hunkID: UUID, lines: [AgentDiffLine]) -> CGFloat {
        let key = CacheKey(hunkID: hunkID, lineCount: lines.count)
        if let cached = widthByKey[key] {
            return cached
        }
        let computed = DiffTextThemeAdapter.maxLineWidth(for: lines)
        if widthByKey.count >= DiffMetrics.maxCachedHunkWidths {
            widthByKey.removeAll(keepingCapacity: true)
        }
        widthByKey[key] = computed
        return computed
    }
}

struct STUnifiedDiffTextViewBridge: View {
    let document: AgentFileDiffDocument
    let languageManager: LanguageManager
    let onExpandRange: (UUID) -> Void

    @Environment(\.theme) private var theme
    @State private var widthCache = DiffHunkWidthCache()

    var body: some View {
        LazyVStack(alignment: .leading, spacing: DSSpacing.xs) {
            ForEach(document.segments) { segment in
                switch segment {
                case let .hunk(hunkID, lines):
                    let contentHeight = max(
                        DiffMetrics.minViewportHeight,
                        CGFloat(max(1, lines.count)) * DiffMetrics.codeLineHeight
                    )
                    let contentWidth = widthCache.maxLineWidth(for: hunkID, lines: lines)
                    ScrollView(.horizontal, showsIndicators: true) {
                        STDiffTextViewRepresentable(lines: lines, theme: theme)
                            .containerRelativeFrame(.horizontal, alignment: .leading) { viewportWidth, _ in
                                max(viewportWidth, contentWidth)
                            }
                            .frame(height: contentHeight)
                    }
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.vertical, DSSpacing.xs)
                    .background(theme.surfaceContent)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                            .strokeBorder(theme.borderSubtle, lineWidth: DSStroke.subtle)
                    )

                case let .collapsed(range):
                    Button {
                        onExpandRange(range.id)
                    } label: {
                        DSButtonLabel(
                            AppStrings.SourceControl.diffExpandLinesButton(
                                range.hiddenLineCount,
                                manager: languageManager
                            ),
                            leadingSymbol: AppSymbols.expandLines
                        )
                    }
                    .buttonStyle(.ds(.bare(tone: .neutral, size: .m)))
                    .accessibilityIdentifier(
                        AppAccessibilityIDs.SourceControl.diffViewerExpandRangeButton(range.id.uuidString)
                    )
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffViewerTextView)
    }
}

private struct STDiffTextViewRepresentable: NSViewRepresentable {
    let lines: [AgentDiffLine]
    let theme: ThemePalette

    final class Coordinator {
        var lastLines: [AgentDiffLine] = []
        var lastThemeID: String?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> DiffPassthroughScrollView {
        let scrollView = DiffPassthroughScrollView(frame: .zero)
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = DiffSTTextView(frame: .zero)
        textView.isEditable = false
        textView.isSelectable = false
        textView.allowsUndo = false
        textView.showsLineNumbers = false
        textView.highlightSelectedLine = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = false
        textView.autoresizingMask = [.width, .height]
        textView.font = NSFont.monospacedSystemFont(ofSize: DiffMetrics.codeFontSize, weight: .regular)
        for subview in textView.subviews {
            subview.isHidden = true
        }

        scrollView.documentView = textView
        applyContentIfNeeded(to: textView, coordinator: context.coordinator)
        return scrollView
    }

    func updateNSView(_ scrollView: DiffPassthroughScrollView, context: Context) {
        guard let textView = scrollView.documentView as? DiffSTTextView else { return }
        applyContentIfNeeded(to: textView, coordinator: context.coordinator)
    }

    private func applyContentIfNeeded(to textView: DiffSTTextView, coordinator: Coordinator) {
        guard coordinator.lastLines != lines || coordinator.lastThemeID != theme.id else {
            return
        }
        coordinator.lastLines = lines
        coordinator.lastThemeID = theme.id

        textView.addedLineFillColor = DiffTextThemeAdapter.lineFillColor(for: .added, in: theme)
        textView.deletedLineFillColor = DiffTextThemeAdapter.lineFillColor(for: .deleted, in: theme)
        textView.diffLines = lines
        textView.renderedLineStrings = DiffTextThemeAdapter.makeLineStrings(for: lines, in: theme)
        textView.needsDisplay = true
    }
}

private final class DiffPassthroughScrollView: NSScrollView {
    override func layout() {
        super.layout()
        if let docView = documentView, docView.frame.size != contentView.bounds.size {
            docView.frame = CGRect(origin: .zero, size: contentView.bounds.size)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        // Безопасно: передаём событие прокрутки следующему респонденту в цепочке AppKit.
        unsafe nextResponder?.scrollWheel(with: event)
    }
}

private final class DiffSTTextView: STTextView {
    var diffLines: [AgentDiffLine] = []
    var renderedLineStrings: [NSAttributedString] = []
    var addedLineFillColor: NSColor?
    var deletedLineFillColor: NSColor?

    override func scrollWheel(with event: NSEvent) {
        // Безопасно: передаём событие прокрутки следующему респонденту в цепочке AppKit.
        unsafe nextResponder?.scrollWheel(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !diffLines.isEmpty, let context = NSGraphicsContext.current?.cgContext else { return }
        let firstLine = max(0, Int(floor(dirtyRect.minY / DiffMetrics.codeLineHeight)))
        let lastLine = min(diffLines.count - 1, Int(ceil(dirtyRect.maxY / DiffMetrics.codeLineHeight)))
        guard firstLine <= lastLine else { return }

        let font = NSFont.monospacedSystemFont(ofSize: DiffMetrics.codeFontSize, weight: .regular)
        let glyphHeight = ceil(font.ascender - font.descender + font.leading)
        let verticalOffset = max(
            .zero,
            floor((DiffMetrics.codeLineHeight - glyphHeight) * DiffMetrics.verticalCenterRatio)
        )

        context.saveGState()
        for index in firstLine ... lastLine {
            let line = diffLines[index]
            let rowY = CGFloat(index) * DiffMetrics.codeLineHeight
            let rowRect = CGRect(
                x: bounds.minX,
                y: rowY,
                width: bounds.width,
                height: DiffMetrics.codeLineHeight
            )
            guard rowRect.intersects(dirtyRect) else { continue }

            let fillColor: NSColor? = switch line.kind {
            case .context: nil
            case .added: addedLineFillColor
            case .deleted: deletedLineFillColor
            }
            if let fillColor {
                context.setFillColor(fillColor.cgColor)
                context.fill(rowRect)
            }

            if index < renderedLineStrings.count {
                renderedLineStrings[index].draw(at: NSPoint(x: bounds.minX, y: rowY + verticalOffset))
            }
        }
        context.restoreGState()
    }
}

enum DiffTextThemeAdapter {
    static func makeLineStrings(for lines: [AgentDiffLine], in theme: ThemePalette) -> [NSAttributedString] {
        let font = NSFont.monospacedSystemFont(ofSize: DiffMetrics.codeFontSize, weight: .regular)
        let gutterColor = resolvedSRGBColor(theme.textMuted)
        let contextColor = resolvedSRGBColor(theme.textSecondary)
        let addedColor = resolvedSRGBColor(theme.statusSuccess)
        let deletedColor = resolvedSRGBColor(theme.statusError)

        let gutterAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: gutterColor
        ]

        return lines.map { line in
            let oldText = formatLineNumber(line.oldLineNumber, width: DiffMetrics.lineNumberDigitsWidth)
            let newText = formatLineNumber(line.newLineNumber, width: DiffMetrics.lineNumberDigitsWidth)
            let gutter = "\(oldText)\(DiffMetrics.columnSeparator)\(newText)\(DiffMetrics.columnSeparator)"
            let code = "\(line.kind.prefixSymbol)\(DiffMetrics.prefixTrailingSeparator)\(line.text)"

            let codeColor: NSColor = switch line.kind {
            case .context: contextColor
            case .added: addedColor
            case .deleted: deletedColor
            }
            let codeAttributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: codeColor
            ]

            let result = NSMutableAttributedString(string: gutter, attributes: gutterAttributes)
            result.append(NSAttributedString(string: code, attributes: codeAttributes))
            return result
        }
    }

    static func maxLineWidth(for lines: [AgentDiffLine]) -> CGFloat {
        guard !lines.isEmpty else { return DiffMetrics.horizontalTrailingPadding }
        let topIndices = topLongestLineIndices(in: lines, limit: DiffMetrics.topLongestLineSampleCount)
        let font = NSFont.monospacedSystemFont(ofSize: DiffMetrics.codeFontSize, weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        var widest: CGFloat = .zero
        for index in topIndices {
            let fullText = formattedPlainLine(for: lines[index])
            widest = max(widest, ceil((fullText as NSString).size(withAttributes: attributes).width))
        }
        return widest + DiffMetrics.horizontalTrailingPadding
    }

    private static func topLongestLineIndices(in lines: [AgentDiffLine], limit: Int) -> [Int] {
        var topEntries: [(weight: Int, index: Int)] = []
        topEntries.reserveCapacity(limit + 1)
        for (index, line) in lines.enumerated() {
            let weight = weightedLength(of: line.text)
            if topEntries.count < limit || weight > (topEntries.last?.weight ?? -1) {
                topEntries.append((weight: weight, index: index))
                topEntries.sort { $0.weight > $1.weight }
                if topEntries.count > limit {
                    topEntries.removeLast()
                }
            }
        }
        return topEntries.map(\.index)
    }

    static func weightedLength(of text: String) -> Int {
        var weight = 0
        for scalar in text.unicodeScalars {
            if scalar == "\t" {
                weight += DiffMetrics.tabWeight
            } else if !scalar.isASCII {
                weight += DiffMetrics.nonASCIIWeight
            } else {
                weight += 1
            }
        }
        return weight
    }

    private static func formattedPlainLine(for line: AgentDiffLine) -> String {
        let oldText = formatLineNumber(line.oldLineNumber, width: DiffMetrics.lineNumberDigitsWidth)
        let newText = formatLineNumber(line.newLineNumber, width: DiffMetrics.lineNumberDigitsWidth)
        let gutter = "\(oldText)\(DiffMetrics.columnSeparator)\(newText)\(DiffMetrics.columnSeparator)"
        let code = "\(line.kind.prefixSymbol)\(DiffMetrics.prefixTrailingSeparator)\(line.text)"
        return gutter + code
    }

    static func lineFillColor(for kind: AgentDiffLineKind, in theme: ThemePalette) -> NSColor? {
        switch kind {
        case .context:
            nil
        case .added:
            resolvedSRGBColor(theme.statusSuccess).withAlphaComponent(DiffMetrics.lineFillOpacity)
        case .deleted:
            resolvedSRGBColor(theme.statusError).withAlphaComponent(DiffMetrics.lineFillOpacity)
        }
    }

    private static func resolvedSRGBColor(_ color: SwiftUI.Color) -> NSColor {
        let nsColor = NSColor(color)
        return nsColor.usingColorSpace(.sRGB) ?? nsColor
    }

    private static func formatLineNumber(_ number: Int?, width: Int) -> String {
        let raw = number.map(String.init) ?? ""
        guard raw.count < width else { return raw }
        let padding = String(repeating: DiffMetrics.padCharacter, count: width - raw.count)
        return padding + raw
    }
}
