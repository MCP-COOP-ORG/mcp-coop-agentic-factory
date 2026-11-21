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

    let text: String
    let cursorUTF16Offset: Int?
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

        let textView = NSTextView()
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

        applyAppearance(to: textView)
        textView.string = text

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }

        applyAppearance(to: textView)
        textView.setAccessibilityIdentifier(accessibilityID)

        guard !textView.hasMarkedText() else { return }

        context.coordinator.isProgrammaticUpdate = true
        defer { context.coordinator.isProgrammaticUpdate = false }

        if textView.string != text {
            textView.string = text
        }

        if let targetOffset = cursorUTF16Offset {
            let clamped = min(max(0, targetOffset), textView.string.utf16.count)
            let currentRange = textView.selectedRange()
            if currentRange.length == 0, currentRange.location != clamped {
                textView.setSelectedRange(NSRange(location: clamped, length: 0))
            }
        }
    }

    private func applyAppearance(to textView: NSTextView) {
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

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptNativeTextEditor
        weak var textView: NSTextView?
        var isProgrammaticUpdate = false

        init(parent: PromptNativeTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate, let textView else { return }
            let caret = textView.selectedRange().location
            parent.onTextAndCursorChange(textView.string, caret)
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
