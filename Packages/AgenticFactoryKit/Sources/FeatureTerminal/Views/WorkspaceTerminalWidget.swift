// ABOUTME: Slot-ready SwiftUI widget hosting the interactive PTY terminal for the active session.
// ROLE: Connects ProjectsStore.selectedSession to TerminalSessionPool with a compact status bar.
// BOUNDARIES: Pure SwiftUI entry point; zero SwiftTerm or AppKit types exposed in package signatures.
// CONTEXT: Mounted in WorkbenchShell's bottom .terminal tab via AppComposition.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum Symbols {
    static let clearBuffer = "trash"
    static let restartShell = "arrow.clockwise"
}

package struct WorkspaceTerminalWidget: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var pool = TerminalSessionPool()

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        Group {
            if let session = projectsStore.selectedSession {
                let workingDirectory = session.authority.rootDirectoryURL
                let controller = pool.controller(
                    for: session.id,
                    workingDirectoryPath: workingDirectory.path
                )
                VStack(spacing: 0) {
                    TerminalSurfaceRepresentable(
                        controller: controller,
                        theme: theme
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.top, DSSpacing.xs)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        controller.focus()
                    }

                    DSDivider()

                    terminalStatusBar(
                        directoryName: workingDirectory.lastPathComponent,
                        fullPath: workingDirectory.path,
                        controller: controller
                    )
                }
                .background(theme.surfaceContent)
                .clipShape(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                        .strokeBorder(
                            controller.isFocused ? theme.borderStrong : theme.borderSubtle,
                            lineWidth: DSStroke.subtle
                        )
                )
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

    private func terminalStatusBar(
        directoryName: String,
        fullPath: String,
        controller: TerminalSessionController
    ) -> some View {
        HStack(spacing: DSSpacing.sm) {
            DSBadge(
                text: directoryName.isEmpty ? fullPath : directoryName,
                systemImage: AppSymbols.folder,
                tone: .neutral,
                isMonospaced: true,
                accessibilityID: AppAccessibilityIDs.Terminal.workingDirectoryBadge
            )
            .optionalHelp(fullPath)

            if !controller.isShellRunning {
                DSBadge(
                    text: AppStrings.Terminal.previewModeBadge(manager: languageManager),
                    tone: .info
                )
            }

            Spacer(minLength: 0)

            DSIconButton(
                systemImage: Symbols.clearBuffer,
                tooltip: AppStrings.Terminal.clearBufferTooltip(manager: languageManager),
                variant: .ghost,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Terminal.clearButton
            ) {
                controller.clearBuffer()
            }

            DSIconButton(
                systemImage: Symbols.restartShell,
                tooltip: AppStrings.Terminal.restartShellTooltip(manager: languageManager),
                variant: .ghost,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Terminal.restartButton
            ) {
                controller.restartShell()
            }
        }
        .padding(.horizontal, DSSpacing.sm)
        .padding(.vertical, DSSpacing.xs)
        .background(theme.surfaceElevated)
        .accessibilityIdentifier(AppAccessibilityIDs.Terminal.statusBar)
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
