//
//  AgentDiffCodeTextView.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/DiffViewer/Components
//  Обёртка над STTextView (TextKit 2) внутри пассивного NSScrollView для рендеринга ханков диффа, плашки раскрытия контекста и переиспользуемой кнопки-капсулы (AC-2, AC-3, AC-4 / SRP / DRY / Zero Magic Numbers)
//

import AppKit
import STTextView
import SwiftUI

/// Пассивный контейнер `NSScrollView` для `AgentDiffSTTextView`, который стабилизирует геометрию `STTextView.updateContentSizeIfNeeded()`
/// (предотвращая бесконечный цикл `setFrameSize` между AppKit и `NSHostingView`) и пробрасывает вертикальный скролл в родительский `ScrollView` модалки.
public final class AgentDiffPassthroughScrollView: NSScrollView {
    override public func layout() {
        super.layout()
        if let docView = documentView, docView.frame.size != contentView.bounds.size {
            docView.frame = CGRect(origin: .zero, size: contentView.bounds.size)
            docView.needsDisplay = true
        }
    }

    override public func scrollWheel(with event: NSEvent) {
        nextResponder?.scrollWheel(with: event)
    }
}

/// Специализированный подкласс `STTextView` (TextKit 2) для отображения ханка диффа:
/// - Отрисовывает полноширинные горизонтальные полосы фона для добавленных (`+`) и удалённых (`-`) строк на всю ширину карточки;
/// - Напрямую отрисовывает колонки номеров строк (`old | new`), префикс (`+`/`-`) и код каждой строки диффа поверх фоновых полос;
/// - Пропускает вертикальные события прокрутки (`scrollWheel`) в родительский `ScrollView` модального окна.
public final class AgentDiffSTTextView: STTextView {
    public var diffLines: [AgentDiffLine] = []
    public var renderedLineStrings: [NSAttributedString] = []
    public var lineHeight: CGFloat = ThemeDimensions.DiffViewer.standard.codeLineHeight
    public var codeFontSize: CGFloat = ThemeDimensions.DiffViewer.standard.codeFontSize
    public var verticalCenterRatio: CGFloat = ThemeDimensions.DiffViewer.standard.codeVerticalCenterRatio
    public var addedLineFillColor: NSColor?
    public var deletedLineFillColor: NSColor?

    override public func scrollWheel(with event: NSEvent) {
        nextResponder?.scrollWheel(with: event)
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else {
            return
        }
        let font = NSFont.monospacedSystemFont(ofSize: codeFontSize, weight: .regular)
        let glyphHeight = ceil(font.ascender - font.descender + font.leading)
        let verticalTextOffset = max(.zero, floor((lineHeight - glyphHeight) * verticalCenterRatio))

        context.saveGState()
        for (index, line) in diffLines.enumerated() {
            let rowY = CGFloat(index) * lineHeight
            let rowRect = CGRect(
                x: bounds.minX,
                y: rowY,
                width: bounds.width,
                height: lineHeight
            )
            guard rowRect.intersects(dirtyRect) else { continue }

            let fillColor: NSColor?
            switch line.kind {
            case .context:
                fillColor = nil
            case .added:
                fillColor = addedLineFillColor
            case .deleted:
                fillColor = deletedLineFillColor
            }
            if let fillColor {
                context.setFillColor(fillColor.cgColor)
                context.fill(rowRect)
            }

            if index < renderedLineStrings.count {
                renderedLineStrings[index].draw(
                    at: NSPoint(x: bounds.minX, y: rowY + verticalTextOffset)
                )
            }
        }
        context.restoreGState()
    }
}

/// Внутренний `NSViewRepresentable`-мост для размещения `AgentDiffSTTextView` внутри `AgentDiffPassthroughScrollView`.
/// Кэширует `(lastLines, lastThemeID)` в `Coordinator`, чтобы не пересоздавать `NSAttributedString` при каждом ререндере SwiftUI.
private struct AgentDiffSTTextViewRepresentable: NSViewRepresentable {
    let lines: [AgentDiffLine]
    let theme: any ThemePalette

    final class Coordinator {
        var lastLines: [AgentDiffLine] = []
        var lastThemeID: String?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> AgentDiffPassthroughScrollView {
        let scrollView = AgentDiffPassthroughScrollView(frame: .zero)
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = AgentDiffSTTextView(frame: .zero)
        let metrics = theme.dimensions.diffViewer
        textView.isEditable = false
        textView.isSelectable = false
        textView.allowsUndo = false
        textView.showsLineNumbers = false
        textView.highlightSelectedLine = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = false
        textView.autoresizingMask = [.width, .height]
        textView.font = NSFont.monospacedSystemFont(ofSize: metrics.codeFontSize, weight: .regular)
        for subview in textView.subviews {
            subview.isHidden = true
        }

        scrollView.documentView = textView
        applyContentIfNeeded(to: textView, coordinator: context.coordinator)
        return scrollView
    }

    func updateNSView(_ scrollView: AgentDiffPassthroughScrollView, context: Context) {
        guard let textView = scrollView.documentView as? AgentDiffSTTextView else {
            return
        }
        applyContentIfNeeded(to: textView, coordinator: context.coordinator)
    }

    private func applyContentIfNeeded(
        to textView: AgentDiffSTTextView,
        coordinator: Coordinator
    ) {
        guard coordinator.lastLines != lines || coordinator.lastThemeID != theme.id else {
            return
        }
        coordinator.lastLines = lines
        coordinator.lastThemeID = theme.id

        let metrics = theme.dimensions.diffViewer
        textView.lineHeight = metrics.codeLineHeight
        textView.codeFontSize = metrics.codeFontSize
        textView.verticalCenterRatio = metrics.codeVerticalCenterRatio
        textView.addedLineFillColor = AgentDiffTextViewThemeAdapter.lineBackgroundFillColor(for: .added, in: theme)
        textView.deletedLineFillColor = AgentDiffTextViewThemeAdapter.lineBackgroundFillColor(for: .deleted, in: theme)
        textView.diffLines = lines
        textView.renderedLineStrings = AgentDiffTextViewThemeAdapter.makeLineAttributedStrings(for: lines, in: theme)
        textView.needsDisplay = true
    }
}

/// SwiftUI-компонент отображения одного ханка строк диффа на базе `STTextView` (`AC-3`).
public struct AgentDiffCodeTextView: View {
    public let lines: [AgentDiffLine]

    @Environment(\.theme) private var theme

    public init(lines: [AgentDiffLine]) {
        self.lines = lines
    }

    private var calculatedContentHeight: CGFloat {
        let metrics = theme.dimensions.diffViewer
        let rawHeight = CGFloat(max(1, lines.count)) * metrics.codeLineHeight
        return max(metrics.codeMinViewportHeight - (metrics.codeVerticalPadding * 2), rawHeight)
    }

    public var body: some View {
        let metrics = theme.dimensions.diffViewer

        AgentDiffSTTextViewRepresentable(
            lines: lines,
            theme: theme
        )
        .frame(maxWidth: .infinity)
        .frame(height: calculatedContentHeight)
        .padding(.horizontal, metrics.codeHorizontalPadding)
        .padding(.vertical, metrics.codeVerticalPadding)
        .background(theme.surfaceContent)
    }
}

/// Интерактивная горизонтальная плашка между ханками для раскрытия скрытых неизменённых строк контекста (`Expand N hidden lines`, `AC-3`).
public struct AgentDiffCollapsedRangeBarView: View {
    public let range: AgentDiffCollapsedRange
    public let onExpand: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        range: AgentDiffCollapsedRange,
        onExpand: @escaping () -> Void
    ) {
        self.range = range
        self.onExpand = onExpand
    }

    public var body: some View {
        let metrics = theme.dimensions.diffViewer
        let fillOpacity = isHovered
            ? AppAnimations.diffExpandBarHoverFillOpacity
            : AppAnimations.diffExpandBarFillOpacity

        Button(action: onExpand) {
            HStack(alignment: .center, spacing: metrics.actionButtonIconSpacing) {
                Image(systemName: AppSymbols.expandDiffContext)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)

                Text(AppStrings.diffViewerExpandLinesButton(count: range.hiddenLineCount))
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(isHovered ? theme.textPrimary : theme.textSecondary)

                Spacer(minLength: .zero)
            }
            .padding(.horizontal, metrics.expandBarHorizontalPadding)
            .padding(.vertical, metrics.expandBarVerticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.textMuted.opacity(fillOpacity))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AppAccessibilityIDs.diffViewerExpandContextButton(id: range.id.uuidString))
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}

/// Семантическая роль кнопки-капсулы действий в Diff Viewer (`100% DRY`).
public enum AgentDiffActionButtonRole: Sendable, Equatable {
    /// Нейтральная кнопка действия (`Open in <IDE>` / `+ Add IDE`).
    case neutral
    /// Кнопка отката в шапке карточки (нейтральная в покое, красная при наведении — `Revert`).
    case destructiveOnHover
    /// Всегда акцентная деструктивная кнопка в глобальном футере (`Revert All Changes`).
    case destructiveAlways
}

/// Единый переиспользуемый компонент кнопки-капсулы с иконкой и текстом для шапки карточки файла и футера модалки (`AC-2, AC-4, AC-5 / 100% DRY`).
public struct AgentDiffActionPillButton: View {
    public let systemImage: String
    public let title: String
    public let tooltip: String
    public let role: AgentDiffActionButtonRole
    public let useCompactFont: Bool
    public let isDisabled: Bool
    public let accessibilityID: String
    public let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var isHovered = false

    public init(
        systemImage: String,
        title: String,
        tooltip: String,
        role: AgentDiffActionButtonRole = .neutral,
        useCompactFont: Bool = false,
        isDisabled: Bool = false,
        accessibilityID: String,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.title = title
        self.tooltip = tooltip
        self.role = role
        self.useCompactFont = useCompactFont
        self.isDisabled = isDisabled
        self.accessibilityID = accessibilityID
        self.action = action
    }

    public var body: some View {
        let metrics = theme.dimensions.diffViewer
        let fillOpacity = isHovered
            ? AppAnimations.tileChipHoverFillOpacity
            : AppAnimations.tileChipFillOpacity
        let borderOpacity = isHovered
            ? AppAnimations.tileChipHoverBorderOpacity
            : AppAnimations.tileChipBorderOpacity
        let buttonShape = RoundedRectangle(cornerRadius: metrics.actionButtonCornerRadius, style: .continuous)

        let isDestructiveTint = (role == .destructiveAlways) || (role == .destructiveOnHover && isHovered)
        let foregroundColor: Color = isDestructiveTint
            ? theme.statusError
            : (isHovered ? theme.textPrimary : theme.textSecondary)
        let fillBaseColor: Color = isDestructiveTint ? theme.statusError : theme.textMuted
        let borderBaseColor: Color = isDestructiveTint ? theme.statusError : theme.borderSubtle

        Button(action: action) {
            HStack(spacing: metrics.actionButtonIconSpacing) {
                Image(systemName: systemImage)
                    .font(theme.typography.logActorBadge)
                Text(title)
                    .font(useCompactFont ? theme.typography.logActorBadge : theme.typography.body)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, metrics.actionButtonHorizontalPadding)
            .padding(.vertical, metrics.actionButtonVerticalPadding)
            .background(
                buttonShape.fill(fillBaseColor.opacity(fillOpacity))
            )
            .overlay(
                buttonShape.strokeBorder(
                    borderBaseColor.opacity(borderOpacity),
                    lineWidth: theme.dimensions.tile.borderWidth
                )
            )
            .contentShape(buttonShape)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(tooltip)
        .accessibilityIdentifier(accessibilityID)
        .onHover { hovering in
            withAnimation(AppAnimations.microInteraction) {
                isHovered = hovering
            }
        }
    }
}
