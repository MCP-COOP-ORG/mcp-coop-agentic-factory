// ABOUTME: FeatureOrchestration/Context/ContextGraphScrollWheelMonitor.swift
// ROLE: Безопасный локальный AppKit-монитор событий scrollWheel для тачпада (2-finger pan) и колеса мыши / Cmd-scroll (zoom) в пределах графа.
// BOUNDARIES: Изолирует NSEvent.addLocalMonitorForEvents строго внутри bounds собственного NSView при активном keyWindow; без утечек и кражи скролла у поповеров.
// CONTEXT: Подключается фоном к ContextGraphCanvasView для нативного macOS-управления камерой карты контекста.

internal import AppKit
import SwiftUI

/// Локальный монитор событий прокрутки, срабатывающий только над областью канваса графа в активном окне.
struct ContextGraphScrollWheelMonitor: NSViewRepresentable {
    let onScrollWheel: @MainActor (NSEvent) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(onScrollWheel: onScrollWheel)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.isInteractionEnabled = context.environment.isEnabled
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onScrollWheel = onScrollWheel
        context.coordinator.isInteractionEnabled = context.environment.isEnabled
        context.coordinator.attach(to: nsView)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.invalidate()
    }

    final class Coordinator: NSObject {
        var onScrollWheel: @MainActor (NSEvent) -> Bool
        var isInteractionEnabled: Bool = true
        private weak var hostView: NSView?
        private var monitorToken: Any?

        init(onScrollWheel: @escaping @MainActor (NSEvent) -> Bool) {
            self.onScrollWheel = onScrollWheel
        }

        func attach(to view: NSView) {
            hostView = view
            guard monitorToken == nil else { return }
            monitorToken = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { [weak self] event in
                guard let self,
                      self.isInteractionEnabled,
                      let view = self.hostView,
                      !view.isHiddenOrHasHiddenAncestor,
                      let window = unsafe view.window,
                      window.isKeyWindow,
                      event.window === window else {
                    return event
                }
                let localPoint = view.convert(event.locationInWindow, from: nil)
                guard view.bounds.contains(localPoint) else {
                    return event
                }
                return self.onScrollWheel(event) ? nil : event
            }
        }

        func invalidate() {
            if let monitorToken {
                NSEvent.removeMonitor(monitorToken)
                self.monitorToken = nil
            }
            hostView = nil
        }

        isolated deinit {
            invalidate()
        }
    }
}
