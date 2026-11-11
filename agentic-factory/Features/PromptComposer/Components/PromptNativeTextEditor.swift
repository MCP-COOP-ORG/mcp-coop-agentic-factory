//
//  PromptNativeTextEditor.swift
//  MCP Coop: Agentic Factory
//  Features/PromptComposer/Components
//  Нативный многострочный текстовый редактор macOS (<textarea> на базе NSTextView / NSScrollView) с управлением фокусом, авто-ростом, отслеживанием скролла и хоткеями целиком на AppKit (KISS / SOLID / Zero Magic Numbers)
//

import SwiftUI
#if os(macOS)
import AppKit

/// Конфигурация геометрии и порогов нативного текстового редактора промпта из дизайн-токенов темы (`ThemeDimensions`).
public struct PromptEditorMetrics: Sendable {
    nonisolated public static let symmetricInsetMultiplier: CGFloat = 2

    public static var defaultBodyNSFont: NSFont {
        NSFont.preferredFont(forTextStyle: .body)
    }

    public let minHeight: CGFloat
    public let maxHeight: CGFloat
    public let topCardPadding: CGFloat
    public let horizontalCardPadding: CGFloat
    public let bottomChromeHeight: CGFloat
    public let trailingButtonsHitWidth: CGFloat
    public let subpixelThreshold: CGFloat

    public init(dimensions: ThemeDimensions) {
        self.minHeight = dimensions.workspacePromptMinInputHeight
        self.maxHeight = dimensions.workspacePromptMaxInputHeight
        self.topCardPadding = dimensions.workspacePromptTopPadding
        self.horizontalCardPadding = dimensions.workspacePromptHorizontalPadding
        self.bottomChromeHeight = dimensions.workspacePromptBottomChromeHeight
        self.trailingButtonsHitWidth = dimensions.workspacePromptTrailingButtonsHitWidth
        self.subpixelThreshold = dimensions.layoutSubpixelThreshold
    }
}

/// Нативное многострочное текстовое поле ввода промпта (`<textarea>`) для macOS на базе `PromptAutoGrowingScrollView` + `PromptAutoGrowingTextView`.
/// Вся логика фокуса/блюра, авто-роста, отслеживания скролла и клавиш (`Return` / `Shift+Return` / `Esc`) реализована целиком в AppKit без конфликтующих SwiftUI-жестов:
/// 1. Нативный расчёт высоты на каждую букву и перенос строки через `intrinsicContentSize` + `sizeThatFits(_:nsView:context:)` без задержек в 1 кадр.
/// 2. Нативный мониторинг кликов мыши (`NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown)`):
///    - клик в пределах карточки композера (кроме кнопок `NSButton` / `NSControl`) ставит или удерживает фокус в `NSTextView`;
///    - клик за пределами карточки композера снимает фокус (`window.makeFirstResponder(nil)`).
/// 3. Отслеживание вертикального скролла `contentView.bounds` и передача `ScrollEdgeFadeState` для мягкой градиентной маски краёв.
/// 4. `Return` (`Enter` без модификаторов) — отправляет сообщение (`onSubmit()`).
/// 5. `Shift + Return` (или `Option + Return`) — вставляет перенос строки (`\n`) в позицию курсора и расширяет поле вверх.
/// 6. `Esc` — снимает фокус с поля ввода (`resignFirstResponder`).
public struct PromptNativeTextEditor: NSViewRepresentable {
    @Binding public var text: String
    @Binding public var isFocused: Bool
    public let caretUTF16Offset: Int?
    public let placeholder: String
    public let metrics: PromptEditorMetrics
    public let textColor: Color
    public let placeholderColor: Color
    public let accessibilityID: String
    public let isSlashPaletteVisible: Bool
    public let isAutocompletePaletteVisible: Bool?
    public let onCaretLocationChange: ((Int, Bool) -> Void)?
    public let onSlashMoveUp: (() -> Void)?
    public let onSlashMoveDown: (() -> Void)?
    public let onSlashConfirmSelection: (() -> Bool)?
    public let onSlashDismiss: (() -> Void)?
    public let onAutocompleteMoveUp: (() -> Void)?
    public let onAutocompleteMoveDown: (() -> Void)?
    public let onAutocompleteConfirmSelection: (() -> Bool)?
    public let onAutocompleteDismiss: (() -> Void)?
    public let onMeasuredHeightChange: (CGFloat) -> Void
    public let onScrollFadeStateChange: (ScrollEdgeFadeState) -> Void
    public let onSubmit: () -> Void

    var effectivePaletteVisible: Bool {
        isAutocompletePaletteVisible ?? isSlashPaletteVisible
    }

    public init(
        text: Binding<String>,
        isFocused: Binding<Bool>,
        caretUTF16Offset: Int? = nil,
        placeholder: String,
        metrics: PromptEditorMetrics,
        textColor: Color,
        placeholderColor: Color,
        accessibilityID: String,
        isSlashPaletteVisible: Bool = false,
        isAutocompletePaletteVisible: Bool? = nil,
        onCaretLocationChange: ((Int, Bool) -> Void)? = nil,
        onSlashMoveUp: (() -> Void)? = nil,
        onSlashMoveDown: (() -> Void)? = nil,
        onSlashConfirmSelection: (() -> Bool)? = nil,
        onSlashDismiss: (() -> Void)? = nil,
        onAutocompleteMoveUp: (() -> Void)? = nil,
        onAutocompleteMoveDown: (() -> Void)? = nil,
        onAutocompleteConfirmSelection: (() -> Bool)? = nil,
        onAutocompleteDismiss: (() -> Void)? = nil,
        onMeasuredHeightChange: @escaping (CGFloat) -> Void = { _ in },
        onScrollFadeStateChange: @escaping (ScrollEdgeFadeState) -> Void = { _ in },
        onSubmit: @escaping () -> Void = {}
    ) {
        self._text = text
        self._isFocused = isFocused
        self.caretUTF16Offset = caretUTF16Offset
        self.placeholder = placeholder
        self.metrics = metrics
        self.textColor = textColor
        self.placeholderColor = placeholderColor
        self.accessibilityID = accessibilityID
        self.isSlashPaletteVisible = isSlashPaletteVisible
        self.isAutocompletePaletteVisible = isAutocompletePaletteVisible
        self.onCaretLocationChange = onCaretLocationChange
        self.onSlashMoveUp = onSlashMoveUp
        self.onSlashMoveDown = onSlashMoveDown
        self.onSlashConfirmSelection = onSlashConfirmSelection
        self.onSlashDismiss = onSlashDismiss
        self.onAutocompleteMoveUp = onAutocompleteMoveUp
        self.onAutocompleteMoveDown = onAutocompleteMoveDown
        self.onAutocompleteConfirmSelection = onAutocompleteConfirmSelection
        self.onAutocompleteDismiss = onAutocompleteDismiss
        self.onMeasuredHeightChange = onMeasuredHeightChange
        self.onScrollFadeStateChange = onScrollFadeStateChange
        self.onSubmit = onSubmit
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> PromptAutoGrowingScrollView {
        let scrollView = PromptAutoGrowingScrollView(metrics: metrics)
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.contentView.postsBoundsChangedNotifications = true

        let textView = PromptAutoGrowingTextView(
            frame: NSRect(x: .zero, y: .zero, width: .zero, height: metrics.minHeight)
        )
        textView.minHeight = metrics.minHeight
        textView.subpixelThreshold = metrics.subpixelThreshold
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.minSize = NSSize(width: .zero, height: metrics.minHeight)
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: .zero,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainer?.lineFragmentPadding = .zero
        textView.font = PromptEditorMetrics.defaultBodyNSFont
        textView.textColor = NSColor(textColor)
        textView.insertionPointColor = NSColor(textColor)
        textView.textContainerInset = .zero
        textView.string = text
        textView.placeholderString = placeholder
        textView.placeholderTextColor = NSColor(placeholderColor)
        textView.setAccessibilityIdentifier(accessibilityID)

        let coordinator = context.coordinator
        textView.onEscapePressed = { [weak coordinator] in
            coordinator?.handleEscapeCommand()
        }
        textView.onEscapeIntercept = { [weak coordinator] in
            guard let coordinator, coordinator.parent.effectivePaletteVisible else {
                return false
            }
            if let onAutocompleteDismiss = coordinator.parent.onAutocompleteDismiss {
                onAutocompleteDismiss()
                return true
            } else if let onSlashDismiss = coordinator.parent.onSlashDismiss {
                onSlashDismiss()
                return true
            }
            return false
        }
        textView.onFirstResponderChange = { [weak coordinator] becameFirstResponder in
            coordinator?.handleFirstResponderChange(becameFirstResponder)
        }
        textView.onHeightChange = { [weak coordinator] newHeight in
            coordinator?.reportMeasuredHeight(newHeight)
            coordinator?.reportScrollFadeState()
        }
        scrollView.onLayoutOrScrollChange = { [weak coordinator] in
            coordinator?.reportScrollFadeState()
        }

        scrollView.documentView = textView
        scrollView.installAppKitMouseFocusMonitor()
        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView
        context.coordinator.observeClipViewBounds(of: scrollView)

        return scrollView
    }

    public func updateNSView(_ scrollView: PromptAutoGrowingScrollView, context: Context) {
        context.coordinator.parent = self
        scrollView.metrics = metrics
        scrollView.suppressOutsideClickBlur = effectivePaletteVisible

        guard let textView = context.coordinator.textView else {
            return
        }

        textView.minHeight = metrics.minHeight
        textView.subpixelThreshold = metrics.subpixelThreshold
        textView.textColor = NSColor(textColor)
        textView.insertionPointColor = NSColor(textColor)
        textView.placeholderString = placeholder
        textView.placeholderTextColor = NSColor(placeholderColor)
        textView.setAccessibilityIdentifier(accessibilityID)

        if textView.string != text {
            let nsLength = (text as NSString).length
            let desiredLocation = caretUTF16Offset.map { min(max(0, $0), nsLength) } ?? nsLength
            let targetRange = NSRange(location: desiredLocation, length: 0)

            context.coordinator.isProgrammaticUpdate = true
            textView.string = text
            textView.setSelectedRange(targetRange)
            textView.needsDisplay = true
            context.coordinator.isProgrammaticUpdate = false

            textView.invalidateIntrinsicContentSize()
            scrollView.invalidateIntrinsicContentSize()
            textView.scrollRangeToVisible(targetRange)
            context.coordinator.reportMeasuredHeight(textView.calculatedTextHeight)
            context.coordinator.reportScrollFadeState()
        }
    }

    /// Нативная интеграция `intrinsicContentSize` AppKit с движком компоновки SwiftUI (macOS 13+).
    public func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: PromptAutoGrowingScrollView,
        context: Context
    ) -> CGSize? {
        guard let textView = nsView.documentView as? PromptAutoGrowingTextView else {
            return nil
        }

        if let proposedWidth = proposal.width, proposedWidth > .zero, proposedWidth.isFinite {
            let insetWidth = textView.textContainerInset.width * PromptEditorMetrics.symmetricInsetMultiplier
            let targetWidth = max(metrics.subpixelThreshold, proposedWidth - insetWidth)
            let currentWidth = textView.textContainer?.containerSize.width ?? .zero
            if abs(currentWidth - targetWidth) > metrics.subpixelThreshold {
                textView.frame.size.width = targetWidth
                textView.textContainer?.containerSize = NSSize(
                    width: targetWidth,
                    height: CGFloat.greatestFiniteMagnitude
                )
            }
        }

        let fittingHeight = nsView.intrinsicContentSize.height
        if textView.frame.size.height < fittingHeight {
            textView.frame.size.height = fittingHeight
        }
        if let proposedWidth = proposal.width, proposedWidth.isFinite {
            return CGSize(width: proposedWidth, height: fittingHeight)
        }
        return CGSize(width: nsView.bounds.width, height: fittingHeight)
    }

    // MARK: - Coordinator

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptNativeTextEditor
        weak var textView: PromptAutoGrowingTextView?
        weak var scrollView: PromptAutoGrowingScrollView?
        var isProgrammaticUpdate: Bool = false
        private var lastReportedHeight: CGFloat = .zero
        private var lastReportedFadeState: ScrollEdgeFadeState = .hidden
        private var boundsObserver: NSObjectProtocol?

        init(parent: PromptNativeTextEditor) {
            self.parent = parent
        }

        deinit {
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
        }

        func observeClipViewBounds(of scrollView: NSScrollView) {
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reportScrollFadeState()
                }
            }
        }

        public func textDidBeginEditing(_ notification: Notification) {
            handleFirstResponderChange(true)
        }

        public func textDidEndEditing(_ notification: Notification) {
            handleFirstResponderChange(false)
        }

        public func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView else {
                return
            }
            let updatedText = textView.string
            let currentCaretLocation = textView.selectedRange().location
            if parent.text != updatedText {
                parent.onCaretLocationChange?(currentCaretLocation, true)
                parent.text = updatedText
            } else {
                parent.onCaretLocationChange?(currentCaretLocation, false)
            }
            textView.needsDisplay = true
            textView.invalidateIntrinsicContentSize()
            scrollView?.invalidateIntrinsicContentSize()
            textView.scrollRangeToVisible(textView.selectedRange())
            reportMeasuredHeight(textView.calculatedTextHeight)
            reportScrollFadeState()
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView else {
                return
            }
            // При перемещении курсора стрелками или кликом мыши синхронизируем позицию каретки для контекстной палитры `/`
            guard textView.string == parent.text else {
                return
            }
            parent.onCaretLocationChange?(textView.selectedRange().location, false)
        }

        /// Перехватывает нажатие `Return` vs `Shift + Return` (и `Option + Return`) как в ChatGPT / Claude / Cursor,
        /// а также навигацию стрелками ↑↓, Tab, Return и Esc при открытой палитре Slash-команд (AC-3).
        public func textView(
            _ textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            if parent.effectivePaletteVisible {
                if commandSelector == #selector(NSResponder.moveUp(_:)) {
                    if let onAutocompleteMoveUp = parent.onAutocompleteMoveUp {
                        onAutocompleteMoveUp()
                        return true
                    } else if let onSlashMoveUp = parent.onSlashMoveUp {
                        onSlashMoveUp()
                        return true
                    }
                }
                if commandSelector == #selector(NSResponder.moveDown(_:)) {
                    if let onAutocompleteMoveDown = parent.onAutocompleteMoveDown {
                        onAutocompleteMoveDown()
                        return true
                    } else if let onSlashMoveDown = parent.onSlashMoveDown {
                        onSlashMoveDown()
                        return true
                    }
                }
                if commandSelector == #selector(NSResponder.insertTab(_:)) {
                    if let onAutocompleteConfirmSelection = parent.onAutocompleteConfirmSelection {
                        if onAutocompleteConfirmSelection() {
                            return true
                        }
                    } else if parent.onSlashConfirmSelection?() == true {
                        return true
                    }
                }
                if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                    let flags = NSApp.currentEvent?.modifierFlags ?? []
                    if !flags.contains(.shift) && !flags.contains(.option) {
                        if let onAutocompleteConfirmSelection = parent.onAutocompleteConfirmSelection {
                            if onAutocompleteConfirmSelection() {
                                return true
                            }
                        } else if parent.onSlashConfirmSelection?() == true {
                            return true
                        }
                    }
                }
                if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                    if let onAutocompleteDismiss = parent.onAutocompleteDismiss {
                        onAutocompleteDismiss()
                        return true
                    } else if let onSlashDismiss = parent.onSlashDismiss {
                        onSlashDismiss()
                        return true
                    }
                }
            }

            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                if flags.contains(.shift) || flags.contains(.option) {
                    textView.insertNewlineIgnoringFieldEditor(nil)
                    return true
                } else {
                    parent.onSubmit()
                    return true
                }
            }
            return false
        }

        func handleFirstResponderChange(_ becameFirstResponder: Bool) {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.parent.isFocused != becameFirstResponder {
                    self.parent.isFocused = becameFirstResponder
                }
            }
        }

        func handleEscapeCommand() {
            textView?.window?.makeFirstResponder(nil)
            handleFirstResponderChange(false)
        }

        func reportMeasuredHeight(_ height: CGFloat) {
            let rounded = ceil(height)
            guard abs(lastReportedHeight - rounded) > parent.metrics.subpixelThreshold else {
                return
            }
            lastReportedHeight = rounded
            DispatchQueue.main.async { [weak self] in
                self?.parent.onMeasuredHeightChange(rounded)
            }
        }

        func reportScrollFadeState() {
            guard let scrollView, let textView else {
                return
            }
            let offsetY = max(.zero, scrollView.contentView.bounds.origin.y)
            let contentHeight = max(textView.calculatedTextHeight, textView.frame.height)
            let viewportHeight = scrollView.contentView.bounds.height
            let newState = ScrollEdgeFadeState.calculate(
                contentOffsetY: offsetY,
                contentHeight: contentHeight,
                viewportHeight: viewportHeight,
                threshold: parent.metrics.subpixelThreshold
            )
            guard newState != lastReportedFadeState else {
                return
            }
            lastReportedFadeState = newState
            DispatchQueue.main.async { [weak self] in
                self?.parent.onScrollFadeStateChange(newState)
            }
        }
    }
}

// MARK: - Auto-Growing NSScrollView & NSTextView (Pure AppKit)

/// Кастомный `NSScrollView` с нативным AppKit-монитором кликов мыши (`NSEvent.addLocalMonitorForEvents`),
/// который управляет постановкой фокуса при клике по любой части карточки композера и снятием фокуса (`unfocus`) при клике вне неё.
@MainActor
public final class PromptAutoGrowingScrollView: NSScrollView {
    var metrics: PromptEditorMetrics
    var onLayoutOrScrollChange: (() -> Void)?
    var suppressOutsideClickBlur: Bool = false
    private var mouseDownMonitor: Any?

    init(metrics: PromptEditorMetrics) {
        self.metrics = metrics
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public var intrinsicContentSize: NSSize {
        guard let textView = documentView as? PromptAutoGrowingTextView else {
            return NSSize(width: NSView.noIntrinsicMetric, height: metrics.minHeight)
        }
        let contentHeight = textView.intrinsicContentSize.height
        let clampedHeight = min(metrics.maxHeight, max(metrics.minHeight, contentHeight))
        return NSSize(width: NSView.noIntrinsicMetric, height: clampedHeight)
    }

    override public func layout() {
        super.layout()
        if let textView = documentView as? PromptAutoGrowingTextView {
            let targetHeight = max(contentSize.height, textView.calculatedTextHeight)
            if abs(textView.frame.size.height - targetHeight) > metrics.subpixelThreshold {
                textView.frame.size.height = targetHeight
            }
            if abs(textView.frame.size.width - contentSize.width) > metrics.subpixelThreshold,
               contentSize.width > .zero {
                textView.frame.size.width = contentSize.width
            }
        }
        onLayoutOrScrollChange?()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            installAppKitMouseFocusMonitor()
        } else {
            removeAppKitMouseFocusMonitor()
        }
    }

    /// Устанавливает нативный AppKit-монитор кликов левой кнопкой мыши.
    func installAppKitMouseFocusMonitor() {
        guard mouseDownMonitor == nil else {
            return
        }
        mouseDownMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
            guard let self,
                  let window = self.window,
                  event.window === window,
                  let textView = self.documentView as? PromptAutoGrowingTextView else {
                return event
            }

            let locationInScroll = self.convert(event.locationInWindow, from: nil)
            let horizontalInset = self.metrics.horizontalCardPadding
            let topInset = self.metrics.topCardPadding
            let bottomInset = self.metrics.bottomChromeHeight

            // Полная геометрия карточки композера вокруг scrollView на основе дизайн-токенов темы
            let fullCardRect = NSRect(
                x: self.bounds.minX - horizontalInset,
                y: self.bounds.minY - topInset,
                width: self.bounds.width + (horizontalInset * PromptEditorMetrics.symmetricInsetMultiplier),
                height: self.bounds.height + topInset + bottomInset
            )

            if fullCardRect.contains(locationInScroll) {
                if !self.bounds.contains(locationInScroll) {
                    if let hitView = window.contentView?.hitTest(event.locationInWindow),
                       hitView is NSControl {
                        return event
                    }
                    let isOverTrailingButtonsArea = locationInScroll.y > self.bounds.maxY
                        && locationInScroll.x > (self.bounds.maxX - self.metrics.trailingButtonsHitWidth)
                    if !isOverTrailingButtonsArea, window.firstResponder !== textView {
                        window.makeFirstResponder(textView)
                    }
                } else if window.firstResponder !== textView {
                    window.makeFirstResponder(textView)
                }
            } else if window.firstResponder === textView {
                if self.suppressOutsideClickBlur {
                    return event
                }
                if let hitView = window.contentView?.hitTest(event.locationInWindow),
                   hitView is NSTextView || hitView is NSTextField {
                    return event
                }
                window.makeFirstResponder(nil)
            }

            return event
        }
    }

    private func removeAppKitMouseFocusMonitor() {
        if let mouseDownMonitor {
            NSEvent.removeMonitor(mouseDownMonitor)
            self.mouseDownMonitor = nil
        }
    }
}

/// Кастомный `NSTextView`, вычисляющий точную высоту многострочного текста через `NSLayoutManager.usedRect(for:)`,
/// отрисовывающий плейсхолдер от верхнего левого края (`topLeading`) и мгновенно обновляющий `intrinsicContentSize`.
@MainActor
final class PromptAutoGrowingTextView: NSTextView {
    var minHeight: CGFloat = ThemeDimensions.standard.workspacePromptMinInputHeight
    var subpixelThreshold: CGFloat = ThemeDimensions.Common.standard.layoutSubpixelThreshold
    var placeholderString: String = "" {
        didSet {
            if oldValue != placeholderString {
                needsDisplay = true
            }
        }
    }

    var placeholderTextColor: NSColor = .placeholderTextColor {
        didSet {
            needsDisplay = true
        }
    }

    var onEscapePressed: (() -> Void)?
    var onEscapeIntercept: (() -> Bool)?
    var onFirstResponderChange: ((Bool) -> Void)?
    var onHeightChange: ((CGFloat) -> Void)?
    private var lastInvalidatedTextHeight: CGFloat = .zero

    /// Вычисленная высота текста на основе текущего `layoutManager.usedRect(for: textContainer)`.
    var calculatedTextHeight: CGFloat {
        guard let layoutManager, let textContainer else {
            return minHeight
        }
        layoutManager.ensureLayout(for: textContainer)
        let usedHeight = layoutManager.usedRect(for: textContainer).height
        let lineHeight = layoutManager.defaultLineHeight(
            for: font ?? PromptEditorMetrics.defaultBodyNSFont
        )
        let rawHeight = string.isEmpty
            ? max(minHeight, lineHeight)
            : max(minHeight, lineHeight, usedHeight)
        return ceil(rawHeight + (textContainerInset.height * PromptEditorMetrics.symmetricInsetMultiplier))
    }

    override var intrinsicContentSize: NSSize {
        let height = calculatedTextHeight
        lastInvalidatedTextHeight = height
        return NSSize(width: NSView.noIntrinsicMetric, height: height)
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
        let newHeight = calculatedTextHeight
        lastInvalidatedTextHeight = newHeight
        invalidateIntrinsicContentSize()
        enclosingScrollView?.invalidateIntrinsicContentSize()
        onHeightChange?(newHeight)
    }

    override func layout() {
        super.layout()
        let currentHeight = calculatedTextHeight
        if abs(currentHeight - lastInvalidatedTextHeight) > subpixelThreshold {
            lastInvalidatedTextHeight = currentHeight
            onHeightChange?(currentHeight)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        guard string.isEmpty, !placeholderString.isEmpty else {
            return
        }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? PromptEditorMetrics.defaultBodyNSFont,
            .foregroundColor: placeholderTextColor
        ]
        let drawingBounds = bounds.insetBy(
            dx: textContainerInset.width,
            dy: textContainerInset.height
        )
        placeholderString.draw(
            with: drawingBounds,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: attributes
        )
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFirstResponderChange?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onFirstResponderChange?(false)
        }
        return resigned
    }

    override func cancelOperation(_ sender: Any?) {
        if onEscapeIntercept?() == true {
            return
        }
        onEscapePressed?()
    }
}
#endif
