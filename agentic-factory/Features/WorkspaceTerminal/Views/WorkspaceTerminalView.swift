//
//  WorkspaceTerminalView.swift
//  MCP Coop: Agentic Factory
//  Features/WorkspaceTerminal/Views
//  Карточка встроенного PTY-терминала рабочей области фиксированной высоты 220pt с единым оформлением .appBottomInputCardChrome (AC-1, AC-3, AC-6 / DRY / Zero Magic Numbers)
//

import AppKit
import SwiftTerm
import SwiftUI

/// Представление встроенного интерактивного терминала (`Features.WorkspaceTerminal`),
/// занимающее нижний слот рабочей области `WorkspaceView` наравне с `PromptComposerView` (`AC-1`, `AC-3`).
/// Карточка имеет фиксированную максимальную высоту `220pt` (`workspacePromptMaxHeight`) и использует
/// общий модификатор `.appBottomInputCardChrome(isFocused:)` для 100% визуального паритета с промпт-композером.
public struct WorkspaceTerminalView: View {
    @Bindable public var controller: WorkspaceTerminalSessionController

    @Environment(\.theme) private var theme

    public init(controller: WorkspaceTerminalSessionController) {
        self.controller = controller
    }

    public var body: some View {
        WorkspaceTerminalSurfaceRepresentable(
            controller: controller,
            theme: theme
        )
        .padding(.horizontal, theme.dimensions.workspaceTerminalHorizontalPadding)
        .padding(.vertical, theme.dimensions.workspaceTerminalVerticalPadding)
        .frame(
            maxWidth: .infinity,
            minHeight: theme.dimensions.workspacePromptMaxHeight,
            maxHeight: theme.dimensions.workspacePromptMaxHeight,
            alignment: .topLeading
        )
        .fixedSize(horizontal: false, vertical: true)
        .appBottomInputCardChrome(isFocused: controller.isFocused)
        .contentShape(
            RoundedRectangle(
                cornerRadius: theme.dimensions.workspacePromptCornerRadius,
                style: .continuous
            )
        )
        .onTapGesture {
            controller.focus()
        }
        .onAppear {
            controller.applyTheme(theme)
            controller.startShellIfNeeded()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceTerminalContainer)
    }
}

// MARK: - AppKit NSViewRepresentable мост для LocalProcessTerminalView

/// Легковесный `NSViewRepresentable`-контейнер, монтирующий живой `controller.terminalView`
/// без пересоздания PTY-процесса при переключении вкладок или тем оформления (`AC-5`, `AC-6`).
@MainActor
private struct WorkspaceTerminalSurfaceRepresentable: NSViewRepresentable {
    let controller: WorkspaceTerminalSessionController
    let theme: any ThemePalette

    func makeNSView(context: Context) -> WorkspaceTerminalHostNSView {
        let hostView = WorkspaceTerminalHostNSView()
        hostView.attach(controller: controller, theme: theme)
        return hostView
    }

    func updateNSView(_ nsView: WorkspaceTerminalHostNSView, context: Context) {
        nsView.attach(controller: controller, theme: theme)
    }
}

/// Прозрачный AppKit-хост, удерживающий `LocalProcessTerminalView` с авто-растягиванием по границам карточки.
@MainActor
private final class WorkspaceTerminalHostNSView: NSView {
    private weak var hostedTerminalView: LocalProcessTerminalView?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func attach(controller: WorkspaceTerminalSessionController, theme: any ThemePalette) {
        let terminalView = controller.terminalView
        terminalView.setAccessibilityIdentifier(AppAccessibilityIDs.workspaceTerminalSurface)
        controller.applyTheme(theme)

        if hostedTerminalView !== terminalView || terminalView.superview !== self {
            subviews.forEach { $0.removeFromSuperview() }
            terminalView.removeFromSuperview()
            terminalView.frame = bounds
            terminalView.autoresizingMask = [.width, .height]
            addSubview(terminalView)
            hostedTerminalView = terminalView
        }

        if controller.isFocused,
           let window,
           window.firstResponder !== terminalView {
            DispatchQueue.main.async { [weak controller] in
                controller?.focus()
            }
        }
    }

    override func layout() {
        super.layout()
        hostedTerminalView?.frame = bounds
    }
}
