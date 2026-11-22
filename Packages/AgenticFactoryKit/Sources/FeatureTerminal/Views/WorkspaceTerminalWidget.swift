// ABOUTME: Slot-ready SwiftUI widget hosting the interactive PTY terminal for the active session.
// ROLE: Connects ProjectsStore.selectedSession to TerminalSessionPool with a decoupled bottom control bar (WorkspaceTerminalControlBarView).
// BOUNDARIES: Pure SwiftUI entry point; zero SwiftTerm or AppKit types exposed in package signatures.
// CONTEXT: Mounted in WorkbenchShell's bottom .terminal tab via AppComposition.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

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
            let controller = pool.controller(
                for: session.id,
                workingDirectoryPath: workingDirectory.path
            )
            VStack(spacing: .zero) {
                TerminalSurfaceRepresentable(
                    controller: controller,
                    theme: theme
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {
                    controller.focus()
                }

                if showsStatusBar {
                    DSDivider()

                    WorkspaceTerminalControlBarView()
                        .padding(.horizontal, DSSpacing.sm)
                        .padding(.vertical, DSSpacing.xs)
                }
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
            let controller = pool.controller(for: session.id, workingDirectoryPath: fullPath)

            HStack(spacing: DSSpacing.xs) {
                WorkbenchBreadcrumbButton(
                    title: directoryName.isEmpty ? fullPath : directoryName,
                    systemImage: AppSymbols.folder,
                    characterLimit: DSControlMetrics.barTitleCharacterLimit,
                    isInteractive: false,
                    accessibilityID: AppAccessibilityIDs.Terminal.workingDirectoryBadge
                ) {}
                    .optionalHelp(fullPath)

                if !controller.isShellRunning {
                    DSBadge(
                        text: AppStrings.Terminal.previewModeBadge(manager: languageManager),
                        tone: .info
                    )
                }

                Spacer(minLength: DSSpacing.xs)

                HStack(spacing: DSSpacing.md) {
                    Button {
                        controller.clearBuffer()
                    } label: {
                        DSButtonLabel(leadingSymbol: AppSymbols.trash)
                    }
                    .buttonStyle(.ds(.bare(
                        tone: .neutral,
                        size: .m,
                        behavior: DSButtonBehavior(
                            tooltip: AppStrings.Terminal.clearBufferTooltip(manager: languageManager)
                        )
                    )))
                    .accessibilityIdentifier(AppAccessibilityIDs.Terminal.clearButton)

                    Button {
                        controller.restartShell()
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
            .accessibilityIdentifier(AppAccessibilityIDs.Terminal.statusBar)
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
