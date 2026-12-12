// ABOUTME: FeatureChat/Composer/PromptNativeTextEditor.swift
// ROLE: Тонкая капсула NSTextView (фиксированный слот со скроллом) с точной UTF-16 кареткой и перехватом клавиш автокомплита.
// BOUNDARIES: Единственный файл композера с internal import AppKit; не экспортирует типы AppKit и не содержит бизнес-логики.
// CONTEXT: Ядро текстового ввода PromptComposerWidget (FeatureChat) для работы `/` и `@` в середине текста и навигации меню/подменю.

internal import AppKit
import DesignSystem
import SwiftUI

private enum NativeEditorTokens {
    static let textContainerInset = NSSize(width: DSSpacing.xs, height: DSSpacing.xs)
    static let lineFragmentPadding: CGFloat = 0
}

struct PromptNativeTextEditor: NSViewRepresentable {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let text: String
    let cursorUTF16Offset: Int?
    let focusNonce: Int
    let isAutocompleteVisible: Bool
    let accessibilityID: String
    let onTextAndCursorChange: (String, Int) -> Void
    let onCursorChange: (Int) -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onOpenSubmenu: () -> Bool
    let onCloseSubmenu: () -> Bool
    let onConfirmAutocomplete: () -> Bool
    let onDismissAutocomplete: () -> Void
    let onSubmit: () -> Void
    var onDropTargetedChange: (Bool) -> Void = { _ in }
    var onAttachPayloads: ([ComposerDropPayload]) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = PromptComposerTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NativeEditorTokens.textContainerInset
        // Безопасно настраиваем textContainer: свойство NSTextView.textContainer помечено unsafe в StrictMemorySafety.
        if let textContainer = unsafe textView.textContainer {
            textContainer.lineFragmentPadding = NativeEditorTokens.lineFragmentPadding
            textContainer.widthTracksTextView = true
        }
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.setAccessibilityIdentifier(accessibilityID)

        applyAppearanceIfNeeded(to: textView, coordinator: context.coordinator)
        applyEnabledState(to: textView)
        textView.string = text
        let coordinator = context.coordinator
        coordinator.lastSyncedText = text
        coordinator.lastAccessibilityID = accessibilityID
        textView.onDropTargetedChange = { isTargeted in
            coordinator.parent.onDropTargetedChange(isTargeted)
        }
        textView.onAttachPayloads = { payloads in
            coordinator.parent.onAttachPayloads(payloads)
        }

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }

        applyAppearanceIfNeeded(to: textView, coordinator: context.coordinator)
        applyEnabledState(to: textView)
        if context.coordinator.lastAccessibilityID != accessibilityID {
            context.coordinator.lastAccessibilityID = accessibilityID
            textView.setAccessibilityIdentifier(accessibilityID)
        }
        applyFocusIfNeeded(to: textView, coordinator: context.coordinator)

        guard !textView.hasMarkedText() else { return }

        context.coordinator.isProgrammaticUpdate = true
        defer { context.coordinator.isProgrammaticUpdate = false }

        if context.coordinator.lastSyncedText != text {
            if textView.string != text {
                textView.string = text
            }
            context.coordinator.lastSyncedText = text
        }

        if let targetOffset = cursorUTF16Offset {
            let clamped = min(max(0, targetOffset), textView.string.utf16.count)
            let currentRange = textView.selectedRange()
            if currentRange.length == 0, currentRange.location != clamped {
                textView.setSelectedRange(NSRange(location: clamped, length: 0))
            }
        }
    }

    private func applyFocusIfNeeded(to textView: PromptComposerTextView, coordinator: Coordinator) {
        guard focusNonce > 0, coordinator.lastFocusNonce != focusNonce else { return }
        coordinator.lastFocusNonce = focusNonce
        // Безопасно: NSView.window помечено unowned(unsafe) в AppKit SDK (SE-0458).
        if let window = unsafe textView.window {
            window.makeFirstResponder(textView)
            return
        }
        let targetNonce = focusNonce
        Task { @MainActor [weak textView, weak coordinator] in
            guard let textView, let coordinator, coordinator.lastFocusNonce == targetNonce else { return }
            // Безопасно: NSView.window помечено unowned(unsafe) в AppKit SDK (SE-0458).
            unsafe textView.window?.makeFirstResponder(textView)
        }
    }

    private func applyAppearanceIfNeeded(to textView: NSTextView, coordinator: Coordinator) {
        guard coordinator.lastThemeID != theme.id else { return }
        coordinator.lastThemeID = theme.id

        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let primaryColor = NSColor(theme.textPrimary)
        let accentColor = NSColor(theme.accentPrimary)

        textView.font = font
        textView.textColor = primaryColor
        textView.insertionPointColor = accentColor
        textView.typingAttributes = [
            .font: font,
            .foregroundColor: primaryColor
        ]
    }

    private func applyEnabledState(to textView: PromptComposerTextView) {
        guard textView.isInteractionEnabled != isEnabled
            || textView.isEditable != isEnabled
            || textView.isSelectable != isEnabled else {
            return
        }
        textView.isInteractionEnabled = isEnabled
        textView.isEditable = isEnabled
        textView.isSelectable = isEnabled
        if !isEnabled {
            textView.discardCursorRects()
            // Безопасно: NSView.window помечено unowned(unsafe) в AppKit SDK.
            if let window = unsafe textView.window, window.firstResponder === textView {
                window.makeFirstResponder(nil)
            }
        }
        // Безопасно: NSView.window помечено unowned(unsafe) в AppKit SDK.
        unsafe textView.window?.invalidateCursorRects(for: textView)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptNativeTextEditor
        fileprivate weak var textView: PromptComposerTextView?
        var isProgrammaticUpdate = false
        var lastThemeID: String?
        var lastSyncedText = ""
        var lastAccessibilityID: String?
        var lastFocusNonce = 0

        init(parent: PromptNativeTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView else { return }
            let currentText = textView.string
            lastSyncedText = currentText
            let caret = textView.selectedRange().location
            parent.onTextAndCursorChange(currentText, caret)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView, !textView.hasMarkedText() else { return }
            let range = textView.selectedRange()
            guard range.length == 0 else { return }
            parent.onCursorChange(range.location)
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if parent.isAutocompleteVisible {
                switch commandSelector {
                case #selector(NSResponder.moveUp(_:)):
                    parent.onMoveUp()
                    return true
                case #selector(NSResponder.moveDown(_:)):
                    parent.onMoveDown()
                    return true
                case #selector(NSResponder.moveRight(_:)):
                    return parent.onOpenSubmenu()
                case #selector(NSResponder.moveLeft(_:)):
                    return parent.onCloseSubmenu()
                case #selector(NSResponder.insertTab(_:)),
                     #selector(NSResponder.insertNewline(_:)):
                    return parent.onConfirmAutocomplete()
                case #selector(NSResponder.cancelOperation(_:)):
                    parent.onDismissAutocomplete()
                    return true
                default:
                    return false
                }
            }

            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let isShiftPressed = NSApp.currentEvent?.modifierFlags.contains(.shift) == true
                if isShiftPressed {
                    return false
                }
                parent.onSubmit()
                return true
            }

            return false
        }
    }
}

/// Подкласс `NSTextView`, уважающий SwiftUI `@Environment(\.isEnabled)`, поддерживающий вставку файлов/картинок и
/// передачу Drag & Drop вложений без текстовой вставки пути.
private final class PromptComposerTextView: NSTextView {
    var isInteractionEnabled = true
    var onDropTargetedChange: (Bool) -> Void = { _ in }
    var onAttachPayloads: ([ComposerDropPayload]) -> Void = { _ in }

    override func resetCursorRects() {
        guard isInteractionEnabled else {
            discardCursorRects()
            return
        }
        super.resetCursorRects()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard isInteractionEnabled else { return }
        super.cursorUpdate(with: event)
    }

    override func mouseMoved(with event: NSEvent) {
        guard isInteractionEnabled else { return }
        super.mouseMoved(with: event)
    }

    override func paste(_ sender: Any?) {
        guard isInteractionEnabled else { return }
        let resolution = PromptComposerDropHelper.extractPasteboardPayloadsIfPreferred(from: NSPasteboard.general)
        if resolution.handled {
            onAttachPayloads(resolution.payloads)
            return
        }
        super.paste(sender)
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard isInteractionEnabled else { return [] }
        if PromptComposerDropHelper.containsAttachableContent(in: sender.draggingPasteboard) {
            onDropTargetedChange(true)
            return .copy
        }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard isInteractionEnabled else { return [] }
        if PromptComposerDropHelper.containsAttachableContent(in: sender.draggingPasteboard) {
            onDropTargetedChange(true)
            return .copy
        }
        return super.draggingUpdated(sender)
    }

    override func draggingExited(_ sender: any NSDraggingInfo?) {
        onDropTargetedChange(false)
        super.draggingExited(sender)
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard isInteractionEnabled else { return false }
        if PromptComposerDropHelper.containsAttachableContent(in: sender.draggingPasteboard) {
            return true
        }
        return super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        onDropTargetedChange(false)
        guard isInteractionEnabled else { return false }
        let pasteboard = sender.draggingPasteboard
        if PromptComposerDropHelper.containsAttachableContent(in: pasteboard) {
            let payloads = PromptComposerDropHelper.extractPasteboardPayloads(from: pasteboard)
            if !payloads.isEmpty {
                onAttachPayloads(payloads)
            }
            return true
        }
        return super.performDragOperation(sender)
    }
}
