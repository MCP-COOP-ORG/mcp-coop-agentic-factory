// ABOUTME: FeatureSourceControl/Changes/WorkspaceCheckoutSelectorWidget.swift
// ROLE: Компактный селектор ветки Git и режима изоляции рабочей области (WorkspaceIsolationMode) с поповером переключения.
// BOUNDARIES: Чистый SwiftUI-виджет поверх SourceControlStore и ProjectsStore; без импортов Engine* и PlatformServices.
// CONTEXT: Встраивается в заголовок SourceControlChangesWidget и нижнюю панель композера промпта через AppComposition.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

package struct WorkspaceCheckoutSelectorWidget: View {
    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    @State private var isPopoverPresented = false

    package init() {}

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isScratchSession: Bool {
        projectsStore.selectedSession?.authority.mode.isScratch == true
    }

    private var chipTitle: String {
        if isScratchSession {
            return AppStrings.SourceControl.checkoutScratchBadge(manager: languageManager)
        }
        return sourceControlStore.branchName
            ?? AppStrings.isolationModeBadge(sourceControlStore.isolationMode, manager: languageManager)
    }

    private var chipCodePrefix: String? {
        guard !isScratchSession else { return nil }
        return AppStrings.isolationModeBadge(sourceControlStore.isolationMode, manager: languageManager)
    }

    private var chipTone: DSTone {
        if isScratchSession {
            return .warning
        }
        switch sourceControlStore.isolationMode {
        case .directCheckout:
            return .neutral
        case .isolatedSnapshot:
            return .teal
        }
    }

    package var body: some View {
        DSChip(
            text: chipTitle,
            codePrefix: chipCodePrefix,
            systemImage: AppSymbols.gitBranch,
            tone: chipTone,
            accessibilityID: AppAccessibilityIDs.SourceControl.checkoutSelectorButton
        ) {
            isPopoverPresented.toggle()
        }
        .optionalHelp(AppStrings.SourceControl.checkoutSelectorTooltip(manager: languageManager))
        .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
            DSPopoverContainer {
                if isScratchSession {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        Text(AppStrings.SourceControl.checkoutScratchHeader(manager: languageManager))
                            .font(DSTypography.cardTitle)
                            .foregroundStyle(theme.textPrimary)
                        Text(AppStrings.SourceControl.checkoutScratchSubtitle(manager: languageManager))
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(DSSpacing.xs)
                } else {
                    ForEach(WorkspaceIsolationMode.allCases, id: \.rawValue) { mode in
                        DSPopoverOptionRow(
                            title: AppStrings.isolationModeTitle(mode, manager: languageManager),
                            subtitle: AppStrings.isolationModeDescription(mode, manager: languageManager),
                            systemImage: AppSymbols.gitBranch,
                            isSelected: sourceControlStore.isolationMode == mode,
                            tone: mode == .isolatedSnapshot ? .teal : .neutral,
                            accessibilityID: AppAccessibilityIDs.SourceControl.checkoutOption(mode.rawValue)
                        ) {
                            isPopoverPresented = false
                            Task {
                                await sourceControlStore.switchIsolationMode(mode)
                            }
                        }
                    }
                }
            }
            .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.checkoutPopover)
        }
    }
}

#Preview("Workspace Checkout Selector") {
    WorkspaceCheckoutSelectorWidget()
        .environment(SourceControlStore.previewMock())
        .environment(ProjectsStore.previewMock())
        .environment(LanguageManager.shared)
        .appAppearanceEnvironment(palette: .warmGraphite, locale: .current)
        .padding()
}
