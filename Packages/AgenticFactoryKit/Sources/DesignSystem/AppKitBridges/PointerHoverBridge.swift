// ABOUTME: DesignSystem/AppKitBridges/PointerHoverBridge.swift
// ROLE: Единый переиспользуемый модификатор курсора pointingHand для всех интерактивных элементов приложения.
// BOUNDARIES: Работает поверх нативного SwiftUI .pointerStyle(.link) вне системного NSToolbarView.
// CONTEXT: Подключается к кнопкам шапки, карточкам и интерактивным примитивам DesignSystem и Feature*.

package import SwiftUI

package extension View {
    /// Устанавливает курсор-указатель (`pointingHand`) строго в границах интерактивного элемента.
    func pointingHandCursor() -> some View {
        pointerStyle(.link)
    }

    /// Включает курсор руки при наведении, когда контрол интерактивен.
    func pointingHandCursor(enabled: Bool) -> some View {
        pointerStyle(enabled ? .link : .default)
    }

    /// Устанавливает курсор хвата (`openHand`) для области перетаскивания Drag & Drop.
    func dragHandleCursor(enabled: Bool = true) -> some View {
        pointerStyle(enabled ? .grabIdle : .default)
    }
}
