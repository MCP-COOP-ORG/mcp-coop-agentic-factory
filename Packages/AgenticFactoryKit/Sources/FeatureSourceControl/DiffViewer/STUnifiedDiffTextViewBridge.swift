// ABOUTME: Read-only STTextView (TextKit 2) bridge for rendering unified multi-hunk file diffs.
// ROLE: Isolates STTextView and AppKit behind an idempotent NSViewRepresentable inside FeatureSourceControl.
// BOUNDARIES: Uses internal import STTextView and AppKit; never exposes STTextView or NSView types outside.
// CONTEXT: Shared by MultiFileDiffViewerModalWidget and ShadowDryRunReviewModalWidget.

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
}

struct STUnifiedDiffTextViewBridge: View {
    let document: AgentFileDiffDocument
    let languageManager: LanguageManager
    let onExpandRange: (UUID) -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            ForEach(document.segments) { segment in
                switch segment {
                case let .hunk(_, lines):
                    let contentHeight = max(
                        DiffMetrics.minViewportHeight,
                        CGFloat(max(1, lines.count)) * DiffMetrics.codeLineHeight
                    )
                    let contentWidth = DiffTextThemeAdapter.maxLineWidth(for: lines)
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
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let font = NSFont.monospacedSystemFont(ofSize: DiffMetrics.codeFontSize, weight: .regular)
        let glyphHeight = ceil(font.ascender - font.descender + font.leading)
        let verticalOffset = max(
            .zero,
            floor((DiffMetrics.codeLineHeight - glyphHeight) * DiffMetrics.verticalCenterRatio)
        )

        context.saveGState()
        for (index, line) in diffLines.enumerated() {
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

private enum DiffTextThemeAdapter {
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
        let font = NSFont.monospacedSystemFont(ofSize: DiffMetrics.codeFontSize, weight: .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let widest = lines.reduce(CGFloat.zero) { partial, line in
            let fullText = formattedPlainLine(for: line)
            return max(partial, ceil((fullText as NSString).size(withAttributes: attributes).width))
        }
        return widest + DiffMetrics.horizontalTrailingPadding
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
