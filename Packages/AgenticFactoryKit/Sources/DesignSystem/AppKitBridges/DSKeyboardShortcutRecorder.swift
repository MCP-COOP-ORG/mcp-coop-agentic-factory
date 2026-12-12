// ABOUTME: DesignSystem/AppKitBridges/DSKeyboardShortcutRecorder.swift
// ROLE: Переиспользуемый контрол записи и отображения горячих клавиш с перехватом NSEvent до NSMenu и поддержкой RU/EN раскладок.
// BOUNDARIES: Инкапсулирует internal import AppKit без утечки типов AppKit наружу; использует только ThemePalette и Domain.KeyboardShortcutChord.
// CONTEXT: Обеспечивает запись кастомных сочетаний клавиш в FeatureSettings и конвертацию доменных аккордов в SwiftUI.KeyboardShortcut.

package import Domain
package import SwiftUI
#if os(macOS)
    internal import AppKit
#endif

// MARK: - Маппинг клавиш (ANSI keyCode -> доменный ключ и SwiftUI.KeyboardShortcut)

/// Детерминированный конвертер между доменными аккордами, ANSI `keyCode` и `SwiftUI.KeyboardShortcut`.
package enum DSKeyboardShortcutMapper {
    private enum ANSIKeyCode: UInt16, CaseIterable {
        case a = 0, s = 1, d = 2, f = 3, h = 4, g = 5, z = 6, x = 7
        case c = 8, v = 9, b = 11, q = 12, w = 13, e = 14, r = 15
        case y = 16, t = 17, digit1 = 18, digit2 = 19, digit3 = 20, digit4 = 21, digit6 = 22
        case digit5 = 23, equal = 24, digit9 = 25, digit7 = 26, minus = 27, digit8 = 28, digit0 = 29
        case rightBracket = 30, o = 31, u = 32, leftBracket = 33, i = 34, p = 35, returnKey = 36
        case l = 37, j = 38, quote = 39, k = 40, semicolon = 41, backslash = 42, comma = 43
        case slash = 44, n = 45, m = 46, period = 47, tab = 48, space = 49
        case grave = 50, delete = 51, left = 123, right = 124, down = 125, up = 126

        var canonicalName: String {
            switch self {
            case .digit0: "0"
            case .digit1: "1"
            case .digit2: "2"
            case .digit3: "3"
            case .digit4: "4"
            case .digit5: "5"
            case .digit6: "6"
            case .digit7: "7"
            case .digit8: "8"
            case .digit9: "9"
            case .equal: "="
            case .minus: "-"
            case .leftBracket: "["
            case .rightBracket: "]"
            case .quote: "'"
            case .semicolon: ";"
            case .backslash: "\\"
            case .comma: ","
            case .slash: "/"
            case .period: "."
            case .grave: "`"
            case .returnKey: KeyboardShortcutSpecialKey.returnKey.rawValue
            case .tab: KeyboardShortcutSpecialKey.tab.rawValue
            case .space: KeyboardShortcutSpecialKey.space.rawValue
            case .delete: KeyboardShortcutSpecialKey.delete.rawValue
            case .left: KeyboardShortcutSpecialKey.left.rawValue
            case .right: KeyboardShortcutSpecialKey.right.rawValue
            case .down: KeyboardShortcutSpecialKey.down.rawValue
            case .up: KeyboardShortcutSpecialKey.up.rawValue
            default: "\(self)"
            }
        }
    }

    private enum Tokens {
        static let escapeKeyCode: UInt16 = 53
        static let ansiKeyCodeMap: [UInt16: String] = Dictionary(
            uniqueKeysWithValues: ANSIKeyCode.allCases.map { ($0.rawValue, $0.canonicalName) }
        )
    }

    /// Проверяет, является ли аппаратный код клавишей `Escape`.
    package static func isEscapeKeyCode(_ keyCode: UInt16) -> Bool {
        keyCode == Tokens.escapeKeyCode
    }

    /// Преобразует физический ANSI `keyCode` в канонический ключ независимо от активной раскладки (RU/EN).
    package static func canonicalKey(forKeyCode keyCode: UInt16) -> String? {
        Tokens.ansiKeyCodeMap[keyCode]
    }

    /// Конвертирует доменный `KeyboardShortcutChord` в нативный `SwiftUI.KeyboardShortcut`.
    package static func swiftUIShortcut(for chord: KeyboardShortcutChord) -> KeyboardShortcut? {
        guard let equivalent = keyEquivalent(for: chord.key) else {
            return nil
        }
        var modifiers: EventModifiers = []
        for modifier in chord.modifiers {
            switch modifier {
            case .control: modifiers.insert(.control)
            case .option: modifiers.insert(.option)
            case .shift: modifiers.insert(.shift)
            case .command: modifiers.insert(.command)
            }
        }
        return KeyboardShortcut(equivalent, modifiers: modifiers)
    }

    private static func keyEquivalent(for key: String) -> KeyEquivalent? {
        if let special = KeyboardShortcutSpecialKey(rawValue: key) {
            return specialKeyEquivalent(for: special)
        }
        guard key.count == 1, let scalar = key.first else {
            return nil
        }
        return KeyEquivalent(scalar)
    }

    private static func specialKeyEquivalent(for key: KeyboardShortcutSpecialKey) -> KeyEquivalent {
        switch key {
        case .up: .upArrow
        case .down: .downArrow
        case .left: .leftArrow
        case .right: .rightArrow
        case .returnKey: .return
        case .tab: .tab
        case .space: .space
        case .delete: .delete
        }
    }
}

package extension KeyboardShortcutChord {
    /// Нативное представление сочетания для модификатора `.keyboardShortcut(...)` в SwiftUI.
    var swiftUIKeyboardShortcut: KeyboardShortcut? {
        DSKeyboardShortcutMapper.swiftUIShortcut(for: self)
    }
}

// MARK: - Локальный монитор NSEvent на время записи

#if os(macOS)
    @MainActor
    private final class ShortcutKeyCaptureSession {
        private var keyDownMonitor: Any?
        private var resignObserver: any NSObjectProtocol?

        func start(
            onKeyDown: @escaping @MainActor (NSEvent) -> Bool,
            onCancel: @escaping @MainActor () -> Void
        ) {
            stop()
            keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                onKeyDown(event) ? nil : event
            }
            resignObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification,
                object: nil,
                queue: .main
            ) { _ in
                Task { @MainActor in
                    onCancel()
                }
            }
        }

        func stop() {
            if let keyDownMonitor {
                NSEvent.removeMonitor(keyDownMonitor)
                self.keyDownMonitor = nil
            }
            if let resignObserver {
                NotificationCenter.default.removeObserver(resignObserver)
                self.resignObserver = nil
            }
        }

        isolated deinit {
            stop()
        }
    }
#endif

// MARK: - UI-контрол рекордера

/// Текстовые метки и идентификатор доступности для `DSKeyboardShortcutRecorder`.
package struct DSKeyboardShortcutRecorderLabels: Sendable, Equatable {
    package let recordingPlaceholder: String
    package let cancelTooltip: String
    package let accessibilityID: String?

    package init(
        recordingPlaceholder: String,
        cancelTooltip: String,
        accessibilityID: String? = nil
    ) {
        self.recordingPlaceholder = recordingPlaceholder
        self.cancelTooltip = cancelTooltip
        self.accessibilityID = accessibilityID
    }
}

/// Обработчики жизненного цикла записи сочетания клавиш в `DSKeyboardShortcutRecorder`.
package struct DSKeyboardShortcutRecorderHandlers {
    package let onBeginRecording: () -> Void
    package let onCapture: (KeyboardShortcutChord) -> Void
    package let onValidationIssue: (KeyboardShortcutValidationIssue) -> Void
    package let onCancel: () -> Void

    package init(
        onBeginRecording: @escaping () -> Void,
        onCapture: @escaping (KeyboardShortcutChord) -> Void,
        onValidationIssue: @escaping (KeyboardShortcutValidationIssue) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onBeginRecording = onBeginRecording
        self.onCapture = onCapture
        self.onValidationIssue = onValidationIssue
        self.onCancel = onCancel
    }
}

/// Интерактивная капсула отображения и записи сочетания клавиш в стиле `DesignSystem`.
package struct DSKeyboardShortcutRecorder: View {
    private enum Tokens {
        static let horizontalPadding: CGFloat = 10
        static let minWidth: CGFloat = 78
    }

    @Environment(\.theme) private var theme
    @State private var isHovered = false
    #if os(macOS)
        @State private var captureSession = ShortcutKeyCaptureSession()
    #endif

    private let chord: KeyboardShortcutChord?
    private let isRecording: Bool
    private let labels: DSKeyboardShortcutRecorderLabels
    private let handlers: DSKeyboardShortcutRecorderHandlers

    package init(
        chord: KeyboardShortcutChord?,
        isRecording: Bool,
        labels: DSKeyboardShortcutRecorderLabels,
        handlers: DSKeyboardShortcutRecorderHandlers
    ) {
        self.chord = chord
        self.isRecording = isRecording
        self.labels = labels
        self.handlers = handlers
    }

    package var body: some View {
        HStack(spacing: DSSpacing.xs) {
            if isRecording {
                Text(labels.recordingPlaceholder)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.accentPrimary)
                    .lineLimit(1)

                Button {
                    handlers.onCancel()
                } label: {
                    Image(systemName: AppSymbols.close)
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                .help(labels.cancelTooltip)
            } else {
                Text(chord?.formattedDisplay ?? labels.recordingPlaceholder)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(chord == nil ? theme.textMuted : theme.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Tokens.horizontalPadding)
        .padding(.vertical, DSSpacing.xs)
        .frame(minWidth: Tokens.minWidth)
        .background(backgroundFill, in: RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .strokeBorder(borderColor, lineWidth: isRecording ? DSStroke.focused : DSStroke.subtle)
        )
        .contentShape(RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous))
        .onTapGesture {
            if !isRecording {
                handlers.onBeginRecording()
            }
        }
        .onHover { hovering in
            isHovered = hovering
        }
        .optionalAccessibilityIdentifier(labels.accessibilityID)
        .onAppear {
            syncCaptureSession(active: isRecording)
        }
        .onChange(of: isRecording) { _, active in
            syncCaptureSession(active: active)
        }
        .onDisappear {
            syncCaptureSession(active: false)
        }
    }

    private var backgroundFill: Color {
        if isRecording {
            return theme.surfaceSelected
        }
        return isHovered ? theme.surfaceHover : theme.surfaceElevated
    }

    private var borderColor: Color {
        if isRecording {
            return theme.accentPrimary
        }
        return isHovered ? theme.borderStrong : theme.borderSubtle
    }

    private func syncCaptureSession(active: Bool) {
        #if os(macOS)
            if active {
                captureSession.start(
                    onKeyDown: { event in
                        handleKeyDown(event)
                    },
                    onCancel: {
                        handlers.onCancel()
                    }
                )
            } else {
                captureSession.stop()
            }
        #endif
    }

    #if os(macOS)
        private func handleKeyDown(_ event: NSEvent) -> Bool {
            let modifiers = extractModifiers(from: event.modifierFlags)
            if DSKeyboardShortcutMapper.isEscapeKeyCode(event.keyCode), modifiers.isEmpty {
                handlers.onCancel()
                return true
            }
            guard let key = DSKeyboardShortcutMapper.canonicalKey(forKeyCode: event.keyCode) else {
                return true
            }
            let captured = KeyboardShortcutChord(key: key, modifiers: modifiers)
            if let issue = captured.validate() {
                handlers.onValidationIssue(issue)
                return true
            }
            handlers.onCapture(captured)
            return true
        }

        private func extractModifiers(from flags: NSEvent.ModifierFlags) -> [KeyboardShortcutModifier] {
            var result: [KeyboardShortcutModifier] = []
            if flags.contains(.control) {
                result.append(.control)
            }
            if flags.contains(.option) {
                result.append(.option)
            }
            if flags.contains(.shift) {
                result.append(.shift)
            }
            if flags.contains(.command) {
                result.append(.command)
            }
            return result
        }
    #endif
}
