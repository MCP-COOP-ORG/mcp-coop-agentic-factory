// ABOUTME: DesignSystem/Accessibility/AppShortcutsAndFocus.swift
// ROLE: Клавиатурные токены AppShortcuts, сброс firstResponder окна и layout-агностичные протоколы FocusedValues.
// BOUNDARIES: Единственный файл в DesignSystem с internal import AppKit; запрещено экспортировать типы AppKit наружу.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Слайс 3A.1)

package import SwiftUI
#if os(macOS)
internal import AppKit
#endif

/// Безопасный хелпер сброса активного `firstResponder` ключевого окна macOS.
package enum AppWindowFocus {
    package static func resignKeyWindowFirstResponder() {
        #if os(macOS)
        NSApp?.keyWindow?.makeFirstResponder(nil)
        #endif
    }
}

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
    @Entry var navigationSearchHandler: (any NavigationSearchCommandHandling)?
    /// Обработчик нижней док-панели активного окна.
    @Entry var bottomDockHandler: (any BottomDockCommandHandling)?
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
