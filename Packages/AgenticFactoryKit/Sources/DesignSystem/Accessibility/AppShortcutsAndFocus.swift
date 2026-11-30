// ABOUTME: DesignSystem/Accessibility/AppShortcutsAndFocus.swift
// ROLE: Клавиатурные токены AppShortcuts, сброс firstResponder и политика автофокуса окна, а также протоколы FocusedValues.
// BOUNDARIES: Единственный файл в DesignSystem с internal import AppKit; запрещено экспортировать типы AppKit наружу.
// CONTEXT: Связывает глобальные горячие клавиши, фокус ввода SwiftUI и управление окном AppKit в оболочке приложения.

package import SwiftUI
#if os(macOS)
    internal import AppKit
#endif

/// Безопасный хелпер сброса активного `firstResponder` ключевого окна macOS.
package enum AppWindowFocus {
    package static func resignKeyWindowFirstResponder() {
        #if os(macOS)
            guard let window = NSApp?.keyWindow else { return }
            window.makeFirstResponder(window.initialFirstResponder)
        #endif
    }
}

package extension View {
    /// Запрещает AppKit автоматически переводить `firstResponder` окна в первое текстовое поле
    /// при открытии окна или закрытии всплывающих поповеров (`NSPopover`); фокус в полях — только по явному клику.
    func preventWindowAutoFocus() -> some View {
        #if os(macOS)
            background(WindowFocusAnchorRepresentable().frame(width: .zero, height: .zero))
        #else
            self
        #endif
    }
}

#if os(macOS)
    private struct WindowFocusAnchorRepresentable: NSViewRepresentable {
        func makeNSView(context: Context) -> FocusAnchorNSView {
            FocusAnchorNSView()
        }

        func updateNSView(_ nsView: FocusAnchorNSView, context: Context) {}
    }

    private final class FocusAnchorNSView: NSView {
        override var acceptsFirstResponder: Bool {
            true
        }

        override var focusRingType: NSFocusRingType {
            get { .none }
            set {}
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
            // NSView.window объявлен в AppKit как unowned(unsafe); доступ на MainActor безопасен в коллбэках жизненного
            // цикла view.
            guard let window = unsafe self.window else { return }
            window.initialFirstResponder = self
            claimInitialResponderIfNeeded(in: window)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidBecomeKey(_:)),
                name: NSWindow.didBecomeKeyNotification,
                object: window
            )
        }

        @objc
        private func windowDidBecomeKey(_ notification: Notification) {
            // NSView.window объявлен в AppKit как unowned(unsafe); доступ на MainActor безопасен при получении
            // уведомления окна.
            guard let window = unsafe self.window else { return }
            claimInitialResponderIfNeeded(in: window)
        }

        private func claimInitialResponderIfNeeded(in window: NSWindow) {
            if window.firstResponder === window || window.firstResponder == nil {
                window.makeFirstResponder(self)
            }
        }

        isolated deinit {
            NotificationCenter.default.removeObserver(self)
        }
    }
#endif

/// Абстрактный контракт управления фокусом глобального поиска навигации в цепочке респондеров окна.
package protocol NavigationSearchCommandHandling: AnyObject {
    /// Переводит фокус клавиатуры в поле поиска навигации.
    func focusSearch()
    /// Снимает фокус с поля поиска навигации.
    func unfocusSearch()
}

/// Абстрактный контракт переключения режима нижней панели ввода (композер промпта ↔ встроенный терминал).
package protocol BottomDockCommandHandling: AnyObject {
    /// Переключает активный режим нижней док-панели рабочей области.
    func toggleBottomInputMode()
}

/// Типизированные ключи `FocusedValues` для маршрутизации меню и глобальных шорткатов macOS.
package extension FocusedValues {
    /// Обработчик поиска навигации активного окна.
    @Entry var navigationSearchHandler: any NavigationSearchCommandHandling?
    /// Обработчик нижней док-панели активного окна.
    @Entry var bottomDockHandler: any BottomDockCommandHandling?
}

/// Единый реестр клавиш глобальных команд и навигационных сочетаний приложения.
package enum AppShortcuts: Sendable {
    package static let toggleNavigationKey: KeyEquivalent = "s"
    package static let newSessionKey: KeyEquivalent = "n"
    package static let searchKey: KeyEquivalent = "f"
    package static let settingsKey: KeyEquivalent = ","
    package static let pinSessionKey: KeyEquivalent = "p"
    package static let archiveSessionKey: KeyEquivalent = "a"
    package static let toggleBottomDockKey: KeyEquivalent = "j"
}
