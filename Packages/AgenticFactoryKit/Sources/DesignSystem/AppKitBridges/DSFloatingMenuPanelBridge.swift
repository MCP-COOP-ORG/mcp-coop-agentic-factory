// ABOUTME: DesignSystem/AppKitBridges/DSFloatingMenuPanelBridge.swift
// ROLE: Неактивируемые нативные окна NSPanel поверх единого переиспользуемого слота FloatingMenuPanelSlot с изоляцией скролла.
// BOUNDARIES: Инкапсулирует internal import AppKit без бизнес-моделей, AnyView и утечки типов AppKit наружу.
// CONTEXT: Переиспользуемый AppKit-мост DesignSystem для автодополнения и контекстных меню поверх произвольного якоря.

internal import AppKit
package import SwiftUI

package extension View {
    /// Привязывает неактивируемое всплывающее окно меню в стиле Liquid Glass (и опциональное каскадное подменю справа по верхнему краю).
    func dsFloatingMenuPanel<PrimaryContent: View, SubmenuContent: View>(
        isPresented: Bool,
        hasSubmenu: Bool = false,
        primaryWidth: CGFloat = FloatingMenuPanelTokens.defaultPrimaryWidth,
        submenuWidth: CGFloat = FloatingMenuPanelTokens.defaultSubmenuWidth,
        anchorOffsetY: CGFloat = FloatingMenuPanelTokens.anchorGapY,
        layoutSignature: Int = 0,
        onWindowDismiss: (() -> Void)? = nil,
        @ViewBuilder primaryContent: @escaping () -> PrimaryContent,
        @ViewBuilder submenuContent: @escaping () -> SubmenuContent
    ) -> some View {
        background(
            DSFloatingMenuAnchorRepresentable(
                isPresented: isPresented,
                hasSubmenu: hasSubmenu,
                primaryWidth: primaryWidth,
                submenuWidth: submenuWidth,
                anchorOffsetY: anchorOffsetY,
                layoutSignature: layoutSignature,
                onWindowDismiss: onWindowDismiss,
                primaryContent: primaryContent,
                submenuContent: submenuContent
            )
            .allowsHitTesting(false)
        )
    }
}

private struct DSFloatingMenuAnchorRepresentable<PrimaryContent: View, SubmenuContent: View>: NSViewRepresentable {
    @Environment(\.theme) private var theme
    @Environment(\.locale) private var locale
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let isPresented: Bool
    let hasSubmenu: Bool
    let primaryWidth: CGFloat
    let submenuWidth: CGFloat
    let anchorOffsetY: CGFloat
    let layoutSignature: Int
    let onWindowDismiss: (() -> Void)?
    let primaryContent: () -> PrimaryContent
    let submenuContent: () -> SubmenuContent

    func makeCoordinator() -> FloatingMenuPanelCoordinator<PrimaryContent, SubmenuContent> {
        FloatingMenuPanelCoordinator()
    }

    func makeNSView(context: Context) -> FloatingMenuAnchorNSView {
        let view = FloatingMenuAnchorNSView()
        let coordinator = context.coordinator
        view.onWindowDetached = { coordinator.hideAllPanels() }
        return view
    }

    func updateNSView(_ nsView: FloatingMenuAnchorNSView, context: Context) {
        let languageManager = injectedLanguageManager ?? .shared
        context.coordinator.sync(
            anchorView: nsView,
            isPresented: isPresented,
            hasSubmenu: hasSubmenu,
            primaryWidth: primaryWidth,
            submenuWidth: submenuWidth,
            anchorOffsetY: anchorOffsetY,
            layoutSignature: layoutSignature,
            theme: theme,
            locale: locale,
            languageManager: languageManager,
            onWindowDismiss: onWindowDismiss,
            primaryContent: primaryContent,
            submenuContent: submenuContent
        )
    }

    static func dismantleNSView(
        _ nsView: FloatingMenuAnchorNSView,
        coordinator: FloatingMenuPanelCoordinator<PrimaryContent, SubmenuContent>
    ) {
        coordinator.teardown()
    }
}

private final class FloatingMenuAnchorNSView: NSView {
    var onWindowDetached: (() -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            onWindowDetached?()
        }
    }
}

private final class NonActivatingMenuPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        level = .popUpMenu
        isFloatingPanel = true
        hidesOnDeactivate = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    }

    override func scrollWheel(with event: NSEvent) {
        // Не пропускаем необработанные события скролла за пределы панели.
    }
}

/// Единая переиспользуемая сущность слота всплывающего окна: сама отслеживает свою тему, локаль, ширину и видимость.
private final class FloatingMenuPanelSlot<Content: View> {
    let showsBottomTail: Bool
    private(set) var panel: NonActivatingMenuPanel?
    private var hosting: NSHostingView<FloatingMenuPanelSurface<Content>>?
    private var appliedThemeID: String?
    private var appliedLocaleID: String?
    private var appliedWidth: CGFloat = 0
    private var visibilityNonce: Int = 0

    init(showsBottomTail: Bool) {
        self.showsBottomTail = showsBottomTail
    }

    var isVisible: Bool {
        panel?.isVisible == true && (panel?.alphaValue ?? 0) > 0
    }

    func containsScreenPoint(_ point: NSPoint) -> Bool {
        guard let panel, panel.isVisible else { return false }
        return panel.frame.contains(point)
    }

    /// Синхронизирует поверхность слота и возвращает `true`, если геометрия окна требует пересчёта.
    func prepare(
        width: CGFloat,
        theme: ThemePalette,
        locale: Locale,
        languageManager: LanguageManager,
        content: () -> Content
    ) -> Bool {
        let appearance = NSAppearance(named: theme.colorScheme == .dark ? .darkAqua : .aqua)
        let needsRebuild = panel == nil
            || appliedThemeID != theme.id
            || appliedLocaleID != locale.identifier
            || appliedWidth != width

        func makeSurface() -> FloatingMenuPanelSurface<Content> {
            FloatingMenuPanelSurface(
                width: width,
                showsBottomTail: showsBottomTail,
                theme: theme,
                locale: locale,
                languageManager: languageManager,
                content: content()
            )
        }

        if let existingPanel = panel, let existingHosting = hosting {
            existingPanel.appearance = appearance
            if needsRebuild {
                existingHosting.rootView = makeSurface()
            }
        } else {
            let newPanel = NonActivatingMenuPanel()
            newPanel.appearance = appearance
            let newHosting = NSHostingView(rootView: makeSurface())
            newHosting.sizingOptions = [.intrinsicContentSize]
            newHosting.translatesAutoresizingMaskIntoConstraints = true
            newHosting.wantsLayer = true
            newHosting.layer?.backgroundColor = NSColor.clear.cgColor
            newPanel.contentView = newHosting
            panel = newPanel
            hosting = newHosting
        }

        appliedThemeID = theme.id
        appliedLocaleID = locale.identifier
        appliedWidth = width
        return needsRebuild
    }

    func measuredHeight() -> CGFloat {
        guard let hosting else { return FloatingMenuPanelTokens.minPanelHeight }
        hosting.invalidateIntrinsicContentSize()
        hosting.layoutSubtreeIfNeeded()
        return max(hosting.fittingSize.height, FloatingMenuPanelTokens.minPanelHeight)
    }

    func setFrame(_ frame: NSRect, animated: Bool) {
        guard let panel else { return }
        if animated && panel.isVisible && panel.alphaValue > 0 {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = FloatingMenuPanelTokens.morphDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    func show(attachedTo parentWindow: NSWindow) {
        guard let panel else { return }
        visibilityNonce &+= 1
        if panel.parent !== parentWindow {
            panel.parent?.removeChildWindow(panel)
            parentWindow.addChildWindow(panel, ordered: .above)
        }
        if !panel.isVisible || panel.alphaValue < 1 {
            if !panel.isVisible {
                panel.alphaValue = 0
                panel.orderFront(nil)
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = FloatingMenuPanelTokens.appearDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide(animated: Bool = true) {
        guard let panel, panel.isVisible else { return }
        visibilityNonce &+= 1
        let expectedNonce = visibilityNonce
        if !animated {
            panel.alphaValue = 0
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = FloatingMenuPanelTokens.dismissDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self, weak panel] in
            MainActor.assumeIsolated {
                guard let self, let panel, self.visibilityNonce == expectedNonce else { return }
                panel.parent?.removeChildWindow(panel)
                panel.orderOut(nil)
            }
        }
    }

    func teardown() {
        hide(animated: false)
        panel = nil
        hosting = nil
        appliedThemeID = nil
        appliedLocaleID = nil
        appliedWidth = 0
    }
}

private final class FloatingMenuPanelCoordinator<PrimaryContent: View, SubmenuContent: View> {
    private let primarySlot: FloatingMenuPanelSlot<PrimaryContent>
    private let submenuSlot: FloatingMenuPanelSlot<SubmenuContent>
    private weak var observedParentWindow: NSWindow?
    private var windowObservers: [any NSObjectProtocol] = []
    private var scrollWheelMonitor: Any?
    private var onWindowDismiss: (() -> Void)?
    private var lastLayoutSignature: Int?

    init() {
        self.primarySlot = FloatingMenuPanelSlot(showsBottomTail: true)
        self.submenuSlot = FloatingMenuPanelSlot(showsBottomTail: false)
    }

    func sync(
        anchorView: NSView,
        isPresented: Bool,
        hasSubmenu: Bool,
        primaryWidth: CGFloat,
        submenuWidth: CGFloat,
        anchorOffsetY: CGFloat,
        layoutSignature: Int,
        theme: ThemePalette,
        locale: Locale,
        languageManager: LanguageManager,
        onWindowDismiss: (() -> Void)?,
        primaryContent: () -> PrimaryContent,
        submenuContent: () -> SubmenuContent
    ) {
        self.onWindowDismiss = onWindowDismiss

        guard isPresented, let parentWindow = anchorView.window else {
            hideAllPanels()
            lastLayoutSignature = nil
            return
        }

        ensureWindowObservers(for: parentWindow)
        ensureScrollWheelMonitor()

        let screenFrame = parentWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        let anchorRect = parentWindow.convertToScreen(anchorView.convert(anchorView.bounds, to: nil))
        let signatureChanged = lastLayoutSignature != layoutSignature

        let primaryRebuilt = primarySlot.prepare(
            width: primaryWidth,
            theme: theme,
            locale: locale,
            languageManager: languageManager,
            content: primaryContent
        )
        let primaryWasVisible = primarySlot.isVisible
        let primaryFrame: NSRect
        if primaryRebuilt || !primaryWasVisible || signatureChanged {
            primaryFrame = computeClampedFrame(
                originX: anchorRect.minX,
                originY: anchorRect.maxY + anchorOffsetY,
                width: primaryWidth,
                height: primarySlot.measuredHeight(),
                screenFrame: screenFrame
            )
            primarySlot.setFrame(primaryFrame, animated: primaryWasVisible)
        } else {
            primaryFrame = primarySlot.panel?.frame ?? .zero
        }
        primarySlot.show(attachedTo: parentWindow)

        if hasSubmenu {
            let submenuWasVisible = submenuSlot.isVisible
            let submenuRebuilt = submenuSlot.prepare(
                width: submenuWidth,
                theme: theme,
                locale: locale,
                languageManager: languageManager,
                content: submenuContent
            )
            if submenuRebuilt || !submenuWasVisible || signatureChanged {
                let submenuHeight = submenuSlot.measuredHeight()
                var originX = primaryFrame.maxX + FloatingMenuPanelTokens.submenuGapX
                if let screenFrame, originX + submenuWidth + FloatingMenuPanelTokens.screenMargin > screenFrame.maxX {
                    originX = primaryFrame.minX - submenuWidth - FloatingMenuPanelTokens.submenuGapX
                }
                let submenuFrame = computeClampedFrame(
                    originX: originX,
                    originY: primaryFrame.maxY - submenuHeight,
                    width: submenuWidth,
                    height: submenuHeight,
                    screenFrame: screenFrame
                )
                submenuSlot.setFrame(submenuFrame, animated: submenuWasVisible)
            }
            submenuSlot.show(attachedTo: parentWindow)
        } else {
            submenuSlot.hide()
        }

        lastLayoutSignature = layoutSignature
    }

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

    private func computeClampedFrame(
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

    private func ensureScrollWheelMonitor() {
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

    private func removeScrollWheelMonitor() {
        if let scrollWheelMonitor {
            NSEvent.removeMonitor(scrollWheelMonitor)
            self.scrollWheelMonitor = nil
        }
    }

    private func ensureWindowObservers(for parentWindow: NSWindow) {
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

    private func removeWindowObservers() {
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
        observedParentWindow = nil
    }
}
