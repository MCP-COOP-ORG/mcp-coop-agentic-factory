// ABOUTME: FeatureChat/Composer/PromptComposerControlBarView.swift
// ROLE: Нижняя панель управления композера промпта (вложения, чип Read-Only, права, диктовка и Send/Stop через DSButtonStyle).
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem без локальных цветов и теней; не импортирует FeatureSourceControl.
// CONTEXT: Встраивается в PromptComposerWidget, объединяя контролы черновика, переключатели режимов и инжектируемый LeadingControlAccessory.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum ControlBarPopoverTokens {
    static let attachmentWidth: CGFloat = 170
    static let disabledOptionOpacity: Double = 0.45
}

package struct PromptComposerControlBarView<LeadingControlAccessory: View>: View {
    private let onSubmit: (() -> Void)?
    private let leadingControlAccessory: LeadingControlAccessory

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(ModalRouter.self) private var modalRouter: ModalRouter?
    @Environment(LanguageManager.self) private var envLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var showAttachmentPopover = false
    @State private var showPermissionPopover = false

    package init(
        onSubmit: (() -> Void)? = nil,
        @ViewBuilder leadingControlAccessory: () -> LeadingControlAccessory
    ) {
        self.onSubmit = onSubmit
        self.leadingControlAccessory = leadingControlAccessory()
    }

    private var languageManager: LanguageManager {
        envLanguageManager ?? .shared
    }

    private var hasStripContent: Bool {
        !composerStore.attachments.isEmpty || !composerStore.selectedMentions.isEmpty
    }

    package var body: some View {
        HStack(spacing: DSSpacing.md) {
            attachmentButton
                .layoutPriority(1)

            if hasStripContent {
                PromptComposerAttachmentStripView(
                    attachments: composerStore.attachments,
                    mentions: composerStore.selectedMentions,
                    languageManager: languageManager,
                    onRemoveAttachment: { id in
                        composerStore.removeAttachment(id: id)
                    },
                    onRemoveMention: { id in
                        composerStore.removeMention(id: id)
                    }
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let stickyMode = chatSession.activeStickyMode {
                DSChip(
                    text: AppStrings.Chat.stickyModeChipTitle(slug: stickyMode.slug, manager: languageManager),
                    systemImage: AppSymbols.securityShield,
                    tone: .violet,
                    accessibilityID: AppAccessibilityIDs.PromptComposer.stickyReadOnlyChip,
                    removeAccessibilityID: AppAccessibilityIDs.PromptComposer.stickyReadOnlyDismissButton,
                    removeTooltip: AppStrings.Chat.stickyModeDismissTooltip(manager: languageManager),
                    onRemove: {
                        chatSession.dismissStickyMode()
                    }
                )
                .layoutPriority(1)
            }

            leadingControlAccessory
                .layoutPriority(1)

            if !hasStripContent {
                Spacer(minLength: DSSpacing.xs)
            }

            HStack(spacing: DSSpacing.md) {
                raceModeButton
                permissionModeButton
                voiceButton
                SubmitAndStopActionClusterView(
                    languageManager: languageManager,
                    onSubmit: onSubmit
                )
            }
            .layoutPriority(1)
        }
    }

    private var attachmentButton: some View {
        Button {
            showAttachmentPopover.toggle()
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.paperclip)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: showAttachmentPopover,
                tooltip: AppStrings.PromptComposer.addContextTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.addContextButton)
        .popover(isPresented: $showAttachmentPopover, arrowEdge: .top) {
            DSPopoverContainer(width: ControlBarPopoverTokens.attachmentWidth) {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    DSPopoverOptionRow(
                        title: AppStrings.PromptComposer.addContextFiles(manager: languageManager),
                        systemImage: AppSymbols.folder,
                        useSystemMenuHighlight: true,
                        accessibilityID: AppAccessibilityIDs.PromptComposer.addContextFiles
                    ) {
                        showAttachmentPopover = false
                        Task {
                            await composerStore.pickAttachments(mode: .files)
                        }
                    }

                    DSPopoverOptionRow(
                        title: AppStrings.PromptComposer.addContextImages(manager: languageManager),
                        systemImage: AppSymbols.photo,
                        useSystemMenuHighlight: true,
                        accessibilityID: AppAccessibilityIDs.PromptComposer.addContextImages
                    ) {
                        showAttachmentPopover = false
                        Task {
                            await composerStore.pickAttachments(mode: .images)
                        }
                    }
                }
            }
        }
    }

    private var raceModeButton: some View {
        let isProject = composerStore.isProjectWorkspaceActive
        let isEnabled = isProject && composerStore.isRaceModeEnabled
        let tooltip = isProject
            ? AppStrings.PromptComposer.raceModeTooltipActive(manager: languageManager)
            : AppStrings.PromptComposer.raceModeTooltipDisabled(manager: languageManager)
        return Button {
            composerStore.toggleRaceMode()
        } label: {
            ViewThatFits(in: .horizontal) {
                DSButtonLabel(
                    AppStrings.PromptComposer.raceModeTitle(manager: languageManager),
                    leadingSymbol: AppSymbols.flagCheckered
                )
                DSButtonLabel(leadingSymbol: AppSymbols.flagCheckered)
            }
        }
        .buttonStyle(.ds(.pill(
            tone: isEnabled ? .accent : .neutral,
            size: .s,
            behavior: DSButtonBehavior(isActive: isEnabled, tooltip: tooltip)
        )))
        .disabled(!isProject)
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.raceModeToggle)
    }

    private var permissionModeButton: some View {
        let mode = composerStore.localPermissionMode
        let badgeTitle = AppStrings.permissionModeBadge(mode, manager: languageManager)
            .truncatedToCharacterLimit(DSControlMetrics.barTitleCharacterLimit)
            .text

        return Button {
            showPermissionPopover.toggle()
        } label: {
            DSButtonLabel(
                badgeTitle,
                leadingSymbol: mode.symbolName,
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .buttonStyle(.ds(.bare(
            tone: permissionTone(mode),
            size: .m,
            behavior: DSButtonBehavior(
                isActive: showPermissionPopover,
                tooltip: AppStrings.PromptComposer.permissionsSelectorTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.permissionModeChip)
        .popover(isPresented: $showPermissionPopover, arrowEdge: .top) {
            DSPopoverContainer {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.PromptComposer.permissionsPopoverTitle(manager: languageManager))
                        .font(DSTypography.callout.weight(.medium))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, DSSpacing.sm)
                        .padding(.vertical, DSSpacing.xxs)

                    Divider()

                    ForEach(AgentLocalPermissionMode.allCases) { mode in
                        let isTurboBlocked = mode == .turbo && !chatSession.isMicroVMImageReady
                        let subtitle = isTurboBlocked
                            ? AppStrings.ZeroTrust.turboRequiresMicroVMHint(manager: languageManager)
                            : AppStrings.permissionModeDescription(mode, manager: languageManager)
                        DSPopoverOptionRow(
                            title: AppStrings.permissionModeTitle(mode, manager: languageManager),
                            subtitle: subtitle,
                            systemImage: mode.symbolName,
                            isSelected: mode == composerStore.localPermissionMode,
                            tone: permissionTone(mode),
                            useSystemMenuHighlight: true,
                            accessibilityID: AppAccessibilityIDs.PromptComposer.permissionModeOption(mode.rawValue)
                        ) {
                            selectPermissionMode(mode)
                        }
                        .opacity(isTurboBlocked ? ControlBarPopoverTokens.disabledOptionOpacity : 1)
                    }
                }
            }
        }
    }

    private var voiceButton: some View {
        let isRecording = composerStore.voiceState.isActive
        let isDenied = composerStore.voiceState.isPermissionDenied
        let tooltip: String = {
            if isRecording {
                return AppStrings.PromptComposer.voiceStopTooltip(manager: languageManager)
            }
            if isDenied {
                return AppStrings.PromptComposer.voicePermissionDeniedTooltip(manager: languageManager)
            }
            return AppStrings.PromptComposer.voiceTooltip(manager: languageManager)
        }()

        return Button {
            Task {
                if isRecording {
                    await composerStore.stopVoiceRecording()
                } else {
                    await composerStore.startVoiceRecording()
                }
            }
        } label: {
            DSButtonLabel(leadingSymbol: isRecording ? AppSymbols.stopCircle : AppSymbols.microphone)
        }
        .buttonStyle(.ds(.bare(
            tone: isRecording ? .danger : .neutral,
            size: .l,
            behavior: DSButtonBehavior(isActive: isRecording, tooltip: tooltip)
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.voiceButton)
    }

    private func selectPermissionMode(_ mode: AgentLocalPermissionMode) {
        showPermissionPopover = false
        if mode == .turbo, !chatSession.isMicroVMImageReady {
            modalRouter?.present(.settings(.general))
            return
        }
        composerStore.syncLocalPermissionMode(mode)
    }

    private func permissionTone(_ mode: AgentLocalPermissionMode) -> DSTone {
        switch mode {
        case .requestReview:
            .warning
        case .defaultMode:
            .neutral
        case .turbo:
            .danger
        }
    }
}

/// Изолированный кластер кнопок Stop и Send/Queue: перерисовывается только при смене `canSubmit` (`false <-> true`),
/// `isTurnInFlight` или размера очереди, не реагируя на посимвольный ввод текста.
private struct SubmitAndStopActionClusterView: View {
    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?

    let languageManager: LanguageManager
    let onSubmit: (() -> Void)?

    var body: some View {
        HStack(spacing: DSSpacing.md) {
            if chatSession.isTurnInFlight {
                stopTurnButton
            }
            submitActionButton
        }
    }

    private var stopTurnButton: some View {
        Button {
            Task {
                await chatSession.cancelTurn()
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.stopCircle)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .l,
            behavior: DSButtonBehavior(
                isActive: true,
                tooltip: AppStrings.PromptComposer.stopTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.sendStopButton)
    }

    private var submitActionButton: some View {
        let isQueueing = chatSession.isTurnInFlight
        let isReady = composerStore.canSubmit
        let symbolName = if isQueueing {
            isReady ? AppSymbols.queueFilled : AppSymbols.queue
        } else {
            isReady ? AppSymbols.sendFilled : AppSymbols.send
        }
        let tooltip = isQueueing
            ? AppStrings.PromptComposer.queueButtonTooltip(
                queuedCount: chatSession.queuedPrompts.count,
                manager: languageManager
            )
            : AppStrings.PromptComposer.sendTooltip(manager: languageManager)

        return Button {
            submitDraftAction()
        } label: {
            DSButtonLabel(leadingSymbol: symbolName)
        }
        .buttonStyle(.ds(.bare(
            tone: .accent,
            size: .l,
            behavior: DSButtonBehavior(isActive: isReady, tooltip: tooltip)
        )))
        .disabled(!isReady)
        .accessibilityIdentifier(
            isQueueing
                ? AppAccessibilityIDs.PromptComposer.queueButton
                : AppAccessibilityIDs.PromptComposer.sendStopButton
        )
    }

    private func submitDraftAction() {
        if let onSubmit {
            onSubmit()
        } else {
            dispatcher?.dispatch(.submitCurrentPrompt(sessionID: chatSession.activeSessionID))
        }
    }
}

package extension PromptComposerControlBarView where LeadingControlAccessory == EmptyView {
    init(onSubmit: (() -> Void)? = nil) {
        self.init(onSubmit: onSubmit) {
            EmptyView()
        }
    }
}
