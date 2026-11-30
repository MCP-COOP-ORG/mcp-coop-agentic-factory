// ABOUTME: FeatureTerminal/Views/WorkspaceTerminalWidget.swift
// ROLE: Готовый к встраиванию SwiftUI-виджет терминала PTY с панелью управления для активной сессии.
// BOUNDARIES: Чистый SwiftUI-виджет; не экспортирует типы SwiftTerm или AppKit наружу модуля FeatureTerminal.
// CONTEXT: Монтируется во вкладку .terminal нижней панели WorkbenchShell через AppComposition, связываясь с TerminalSessionPool.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private struct TerminalSessionSyncKey: Equatable {
    let sessionID: UUID
    let workingDirectoryPath: String
}

package struct WorkspaceTerminalWidget: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private let showsStatusBar: Bool
    private let pool = TerminalSessionPool.shared

    package init(showsStatusBar: Bool = true) {
        self.showsStatusBar = showsStatusBar
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        if let session = projectsStore.selectedSession {
            let workingDirectory = session.authority.rootDirectoryURL
            let _ = pool.activeSessionIDs
            let controller = pool.existingController(for: session.id)
            let syncKey = TerminalSessionSyncKey(
                sessionID: session.id,
                workingDirectoryPath: workingDirectory.path
            )

            VStack(spacing: .zero) {
                Group {
                    if let controller {
                        TerminalSurfaceRepresentable(
                            controller: controller,
                            theme: theme
                        )
                        .onTapGesture {
                            controller.focus()
                        }
                    } else {
                        Color.clear
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())

                if showsStatusBar {
                    DSDivider()

                    WorkspaceTerminalControlBarView()
                        .padding(.horizontal, DSSpacing.sm)
                        .padding(.vertical, DSSpacing.xs)
                }
            }
            .task(id: syncKey) {
                _ = pool.controller(
                    for: syncKey.sessionID,
                    workingDirectoryPath: syncKey.workingDirectoryPath
                )
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Terminal.container)
        } else {
            DSEmptyState(
                systemImage: AppSymbols.terminal,
                title: AppStrings.Terminal.noSessionTitle(manager: languageManager),
                subtitle: AppStrings.Terminal.noSessionSubtitle(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Terminal.emptyState
            )
        }
    }
}

/// Нижняя панель управления терминалом для слота `bottomBar` в `TabbedCardContainer`, консистентная с панелью чата.
package struct WorkspaceTerminalControlBarView: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private let pool = TerminalSessionPool.shared

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        if let session = projectsStore.selectedSession {
            let workingDirectory = session.authority.rootDirectoryURL
            let directoryName = workingDirectory.lastPathComponent
            let fullPath = workingDirectory.path
            let _ = pool.activeSessionIDs
            let controller = pool.existingController(for: session.id)
            let syncKey = TerminalSessionSyncKey(
                sessionID: session.id,
                workingDirectoryPath: fullPath
            )

            HStack(spacing: DSSpacing.xs) {
                WorkbenchBreadcrumbButton(
                    title: directoryName.isEmpty ? fullPath : directoryName,
                    systemImage: AppSymbols.folder,
                    characterLimit: DSControlMetrics.barTitleCharacterLimit,
                    isInteractive: false,
                    accessibilityID: AppAccessibilityIDs.Terminal.workingDirectoryBadge
                ) {}
                    .optionalHelp(fullPath)

                if let controller, !controller.isShellRunning {
                    DSBadge(
                        text: AppStrings.Terminal.previewModeBadge(manager: languageManager),
                        tone: .info
                    )
                }

                Spacer(minLength: DSSpacing.xs)

                terminalActionButtons(controller: controller, sessionID: session.id, fullPath: fullPath)
            }
            .task(id: syncKey) {
                _ = pool.controller(
                    for: syncKey.sessionID,
                    workingDirectoryPath: syncKey.workingDirectoryPath
                )
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.Terminal.statusBar)
        }
    }

    private func terminalActionButtons(
        controller: TerminalSessionController?,
        sessionID: UUID,
        fullPath: String
    ) -> some View {
        HStack(spacing: DSSpacing.md) {
            Button {
                controller?.clearBuffer()
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.trash)
            }
            .buttonStyle(.ds(.bare(
                tone: .danger,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Terminal.clearBufferTooltip(manager: languageManager)
                )
            )))
            .disabled(controller == nil)
            .accessibilityIdentifier(AppAccessibilityIDs.Terminal.clearButton)

            Button {
                let resolved = controller ?? pool.controller(
                    for: sessionID,
                    workingDirectoryPath: fullPath
                )
                resolved.restartShell()
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.refresh)
            }
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Terminal.restartShellTooltip(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Terminal.restartButton)
        }
    }
}

#Preview("Workspace Terminal") {
    WorkspaceTerminalWidget()
        .environment(ProjectsStore.previewMock())
        .environment(LanguageManager.shared)
        .appAppearanceEnvironment(palette: .warmGraphite, locale: .current)
        .frame(width: 680, height: 220)
        .padding()
}
