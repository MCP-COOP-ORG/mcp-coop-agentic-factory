// ABOUTME: FeatureChat/Composer/PromptComposerControlBarView.swift
// ROLE: Нижняя панель управления композера промпта (вложения, чип Read-Only, права, диктовка и Send/Stop в .chromeless стиле).
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem без подложек у иконок; не импортирует FeatureSourceControl или SourceControlStore.
// CONTEXT: Модуль FeatureChat (Composer) пакета AgenticFactoryKit.

package import Domain
package import SwiftUI
import DesignSystem
import PresentationState

private enum ControlBarPopoverTokens {
    static let attachmentWidth: CGFloat = 170
    static let disabledOptionOpacity: Double = 0.45
}

package struct PromptComposerControlBarView<LeadingControlAccessory: View>: View {
    private let onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)?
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
        onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil,
        onSubmit: (() -> Void)? = nil,
        @ViewBuilder leadingControlAccessory: () -> LeadingControlAccessory
    ) {
        self.onPermissionModeSelected = onPermissionModeSelected
        self.onSubmit = onSubmit
        self.leadingControlAccessory = leadingControlAccessory()
    }

    private var languageManager: LanguageManager {
        envLanguageManager ?? .shared
    }

    package var body: some View {
        HStack(spacing: DSSpacing.md) {
            attachmentButton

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
            }

            leadingControlAccessory

            Spacer(minLength: DSSpacing.xs)

            HStack(spacing: DSSpacing.md) {
                permissionModeButton
                voiceButton
                if chatSession.isTurnInFlight {
                    stopTurnButton
                    enqueueTurnButton
                } else {
                    sendTurnButton
                }
            }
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
                            var isPopoverPresented = showPermissionPopover
                            composerStore.applyPermissionModeSelection(
                                mode,
                                isMicroVMImageReady: chatSession.isMicroVMImageReady,
                                isPopoverPresented: &isPopoverPresented,
                                modalRouter: modalRouter,
                                onPermissionModeSelected: onPermissionModeSelected
                            )
                            showPermissionPopover = isPopoverPresented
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
            DSButtonLabel(leadingSymbol: isRecording ? AppSymbols.stop : AppSymbols.microphone)
        }
        .buttonStyle(.ds(.bare(
            tone: isRecording ? .danger : .neutral,
            size: .m,
            behavior: DSButtonBehavior(isActive: isRecording, tooltip: tooltip)
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.voiceButton)
    }

    private var stopTurnButton: some View {
        Button {
            Task {
                await chatSession.cancelTurn()
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.stop)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: true,
                tooltip: AppStrings.PromptComposer.stopTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.sendStopButton)
    }

    private var enqueueTurnButton: some View {
        let queuedCount = chatSession.queuedPrompts.count
        return Button {
            submitDraftAction()
        } label: {
            DSButtonLabel(
                AppStrings.PromptComposer.queueButtonTitle(manager: languageManager),
                leadingSymbol: AppSymbols.textAppend
            )
        }
        .buttonStyle(.ds(.bare(
            tone: composerStore.canSubmit ? .accent : .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: composerStore.canSubmit,
                tooltip: AppStrings.PromptComposer.queueButtonTooltip(
                    queuedCount: queuedCount,
                    manager: languageManager
                )
            )
        )))
        .disabled(!composerStore.canSubmit)
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.queueButton)
    }

    private var sendTurnButton: some View {
        Button {
            submitDraftAction()
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.send)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(
                isActive: composerStore.canSubmit,
                tooltip: AppStrings.PromptComposer.sendTooltip(manager: languageManager)
            )
        )))
        .disabled(!composerStore.canSubmit)
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.sendStopButton)
    }

    private func submitDraftAction() {
        if let onSubmit {
            onSubmit()
        } else {
            composerStore.submitCurrentDraft(to: chatSession)
        }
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

package extension PromptComposerControlBarView where LeadingControlAccessory == EmptyView {
    init(
        onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.init(
            onPermissionModeSelected: onPermissionModeSelected,
            onSubmit: onSubmit
        ) {
            EmptyView()
        }
    }
}

extension PromptComposerStore {
    /// Единая точка отправки черновика промпта из виджета (Return) и нижней панели управления (Send) с авто-стопом
    /// диктовки.
    func submitCurrentDraft(to chatSession: ChatSessionStore) {
        let shouldStopVoice = voiceState.isActive
        guard let submission = consumeSubmission(actorTag: chatSession.selectedActorTag) else {
            return
        }
        if !shouldStopVoice {
            chatSession.submitOrEnqueue(submission)
            return
        }
        Task {
            await stopVoiceRecording()
            await chatSession.enqueueOrSubmit(submission)
        }
    }
}

extension PromptComposerStore {
    /// Применяет выбор режима прав: блокирует `.turbo` без готового образа Micro-VM, закрывает поповер и открывает
    /// настройки.
    @discardableResult
    func applyPermissionModeSelection(
        _ mode: AgentLocalPermissionMode,
        isMicroVMImageReady: Bool,
        isPopoverPresented: inout Bool,
        modalRouter: ModalRouter?,
        onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)? = nil
    ) -> Bool {
        isPopoverPresented = false
        if mode == .turbo, !isMicroVMImageReady {
            modalRouter?.present(.settings(.general))
            return false
        }
        localPermissionMode = mode
        onPermissionModeSelected?(mode)
        return true
    }
}
