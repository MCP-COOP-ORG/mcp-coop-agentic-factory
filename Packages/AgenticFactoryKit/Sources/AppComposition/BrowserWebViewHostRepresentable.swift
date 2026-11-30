// ABOUTME: AppComposition/BrowserWebViewHostRepresentable.swift
// ROLE: Тонкий @MainActor NSViewRepresentable для монтирования живого WKWebView из BrowserSessionRegistry в XL-модалку с AppKit-блокировкой ввода в режиме Observe.
// BOUNDARIES: Единственная точка в AppComposition, связывающая AppKit-хост с FeatureDiagnostics через слот viewportContent; без import WebKit.
// CONTEXT: Встраивает живой веб-интерфейс в модальные окна инспектора диагностики и сессий браузера.

internal import AppKit
import Domain
import EngineSandbox
import Foundation
import SwiftUI

/// Контейнер `NSView`, блокирующий AppKit hit-testing и скролл при отключённом интерактивном перехвате.
@MainActor
private final class BrowserHostContainerView: NSView {
    var isInteractive: Bool = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        isInteractive ? super.hitTest(point) : nil
    }

    override func scrollWheel(with event: NSEvent) {
        if isInteractive {
            super.scrollWheel(with: event)
        }
    }
}

/// Мост `NSViewRepresentable` для безопасного отображения эфемерного `WKWebView` внутри `BrowserTakeoverModalWidget`.
@MainActor
struct BrowserWebViewHostRepresentable: NSViewRepresentable {
    let sessionID: UUID
    let registry: BrowserSessionRegistry
    let isInteractive: Bool
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSView {
        let container = BrowserHostContainerView(frame: .zero)
        container.isInteractive = isInteractive
        applyLayerClipping(to: container)
        attachWebViewIfAvailable(to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let container = nsView as? BrowserHostContainerView {
            container.isInteractive = isInteractive
        }
        applyLayerClipping(to: nsView)
        attachWebViewIfAvailable(to: nsView)
    }

    private func applyLayerClipping(to container: NSView) {
        container.wantsLayer = true
        container.layer?.masksToBounds = true
        container.layer?.cornerCurve = .continuous
        container.layer?.cornerRadius = cornerRadius
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        for subview in nsView.subviews {
            subview.removeFromSuperview()
        }
    }

    private func attachWebViewIfAvailable(to container: NSView) {
        guard let provider = registry.session(for: sessionID) as? any HardenedWebViewProviding else {
            return
        }
        let hostView = provider.hostView
        // Чтение unowned-свойства NSView.superview безопасно на @MainActor для живого WKWebView.
        guard (unsafe hostView.superview) !== container else { return }

        hostView.removeFromSuperview()
        hostView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hostView)
        NSLayoutConstraint.activate([
            hostView.topAnchor.constraint(equalTo: container.topAnchor),
            hostView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            hostView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostView.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
    }
}
