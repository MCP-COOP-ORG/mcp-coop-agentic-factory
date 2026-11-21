// ABOUTME: DesignSystem/AppKitBridges/DSFloatingMenuPanelBridge+Lifecycle.swift
// ROLE: Управление жизненным циклом окон NSPanel, геометрией позиционирования и мониторами событий прокрутки и фокуса.
// BOUNDARIES: Инкапсулирует internal import AppKit без бизнес-моделей, AnyView и утечки типов AppKit наружу.
// CONTEXT: Выделяет обработчики скрытия, очистки ресурсов, расчёта границ экрана и наблюдателей окна из координатора меню.

internal import AppKit
import SwiftUI

extension FloatingMenuPanelCoordinator {
    func hideAllPanels() {
        removeScrollWheelMonitor()
        submenuSlot.hide()
        primarySlot.hide()
    }

    func teardown() {
        removeScrollWheelMonitor()
        removeWindowObservers()
        submenuSlot.teardown()
        primarySlot.teardown()
    }

    func computeClampedFrame(
        originX: CGFloat,
        originY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        screenFrame: NSRect?
    ) -> NSRect {
        var x = originX
        var y = originY
        if let screenFrame {
            let margin = FloatingMenuPanelTokens.screenMargin
            x = min(max(x, screenFrame.minX + margin), screenFrame.maxX - width - margin)
            y = min(max(y, screenFrame.minY + margin), screenFrame.maxY - height - margin)
        }
        return NSRect(x: x, y: y, width: width, height: height)
    }

    func ensureScrollWheelMonitor() {
        guard scrollWheelMonitor == nil else { return }
        scrollWheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            let screenPoint = NSEvent.mouseLocation
            let overMenu = self.primarySlot.containsScreenPoint(screenPoint)
                || self.submenuSlot.containsScreenPoint(screenPoint)
            if overMenu,
               event.window !== self.primarySlot.panel,
               event.window !== self.submenuSlot.panel {
                return nil
            }
            return event
        }
    }

    func removeScrollWheelMonitor() {
        if let scrollWheelMonitor {
            NSEvent.removeMonitor(scrollWheelMonitor)
            self.scrollWheelMonitor = nil
        }
    }

    func ensureWindowObservers(for parentWindow: NSWindow) {
        guard observedParentWindow !== parentWindow else { return }
        removeWindowObservers()
        observedParentWindow = parentWindow

        let names: [Notification.Name] = [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification]
        windowObservers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: parentWindow, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.hideAllPanels()
                    self?.onWindowDismiss?()
                }
            }
        }
    }

    func removeWindowObservers() {
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
        observedParentWindow = nil
    }
}
