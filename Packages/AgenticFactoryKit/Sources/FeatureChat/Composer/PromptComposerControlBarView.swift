// ABOUTME: FeatureChat/Composer/PromptComposerControlBarView.swift
// ROLE: Нижняя панель управления композера промпта (вложения, чип Read-Only, права, диктовка и Send/Stop в .chromeless стиле).
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem без подложек у иконок; не импортирует FeatureSourceControl или SourceControlStore.
// CONTEXT: Модуль FeatureChat (Composer) пакета AgenticFactoryKit.

import DesignSystem
package import Domain
import PresentationState
package import SwiftUI

private enum ControlBarPopoverTokens {
    static let attachmentWidth: CGFloat = 170
}

package struct PromptComposerControlBarView<LeadingControlAccessory: View>: View {
    private let onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)?
    private let onSubmit: (() -> Void)?
    private let leadingControlAccessory: LeadingControlAccessory

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession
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
        HStack(spacing: DSSpacing.xs) {
            attachmentButton

            if let stickyMode = chatSession.activeStickyMode {
                DSChip(
                    text: AppStrings.Chat.stickyModeChipTitle(slug: stickyMode.slug, manager: languageManager),
                    systemImage: AppSymbols.securityShield,
                    tone: .violet,
                    accessibilityID: AppAccessibilityIDs.PromptComposer.stickyReadOnlyChip,
                    onRemove: {
                        chatSession.dismissStickyMode()
                    }
                )
            }

            leadingControlAccessory

            Spacer(minLength: DSSpacing.xs)

            permissionModeButton

            voiceButton

            sendStopButton
        }
    }

    private var attachmentButton: some View {
        DSIconButton(
            systemImage: AppSymbols.paperclip,
            tooltip: AppStrings.PromptComposer.addContextTooltip(manager: languageManager),
            variant: .chromeless,
            size: .compact,
            iconSize: DSControlMetrics.barIconSize,
            isActive: showAttachmentPopover,
            accessibilityID: AppAccessibilityIDs.PromptComposer.addContextButton
        ) {
            showAttachmentPopover.toggle()
        }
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
        WorkbenchBreadcrumbButton(
            title: AppStrings.permissionModeBadge(composerStore.localPermissionMode, manager: languageManager),
            systemImage: composerStore.localPermissionMode.symbolName,
            characterLimit: DSControlMetrics.barTitleCharacterLimit,
            accessibilityID: AppAccessibilityIDs.PromptComposer.permissionModeChip
        ) {
            showPermissionPopover.toggle()
        }
        .optionalHelp(AppStrings.PromptComposer.permissionsSelectorTooltip(manager: languageManager))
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
                        DSPopoverOptionRow(
                            title: AppStrings.permissionModeTitle(mode, manager: languageManager),
                            subtitle: AppStrings.permissionModeDescription(mode, manager: languageManager),
                            systemImage: mode.symbolName,
                            isSelected: mode == composerStore.localPermissionMode,
                            tone: permissionTone(mode),
                            useSystemMenuHighlight: true,
                            accessibilityID: AppAccessibilityIDs.PromptComposer.permissionModeOption(mode.rawValue)
                        ) {
                            composerStore.localPermissionMode = mode
                            showPermissionPopover = false
                            onPermissionModeSelected?(mode)
                        }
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

        return DSIconButton(
            systemImage: isRecording ? AppSymbols.stop : AppSymbols.microphone,
            tooltip: tooltip,
            variant: .chromeless,
            size: .compact,
            iconSize: DSControlMetrics.barIconSize,
            tone: isRecording ? .danger : nil,
            isActive: isRecording,
            accessibilityID: AppAccessibilityIDs.PromptComposer.voiceButton
        ) {
            Task {
                if isRecording {
                    await composerStore.stopVoiceRecording()
                } else {
                    await composerStore.startVoiceRecording()
                }
            }
        }
    }

    private var sendStopButton: some View {
        let isInFlight = chatSession.isTurnInFlight
        return DSIconButton(
            systemImage: isInFlight ? AppSymbols.stop : AppSymbols.send,
            tooltip: isInFlight
                ? AppStrings.PromptComposer.stopTooltip(manager: languageManager)
                : AppStrings.PromptComposer.sendTooltip(manager: languageManager),
            variant: .chromeless,
            size: .compact,
            iconSize: DSControlMetrics.barIconSize,
            tone: isInFlight ? .danger : nil,
            isActive: isInFlight || composerStore.canSubmit,
            accessibilityID: AppAccessibilityIDs.PromptComposer.sendStopButton
        ) {
            if isInFlight {
                Task {
                    await chatSession.cancelTurn()
                }
            } else if let onSubmit {
                onSubmit()
            } else {
                composerStore.submitCurrentDraft(to: chatSession)
            }
        }
        .disabled(!isInFlight && !composerStore.canSubmit)
    }

    private func permissionTone(_ mode: AgentLocalPermissionMode) -> DSTone {
        switch mode {
        case .requestReview:
            return .warning
        case .defaultMode:
            return .neutral
        case .autoApprove:
            return .info
        case .turbo:
            return .danger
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
    /// Единая точка отправки черновика промпта из виджета (Return) и нижней панели управления (Send) с авто-стопом диктовки.
    func submitCurrentDraft(to chatSession: ChatSessionStore) {
        guard !chatSession.isTurnInFlight else { return }
        let shouldStopVoice = voiceState.isActive
        guard let submission = consumeSubmission(actorTag: chatSession.selectedActorTag) else {
            return
        }
        Task {
            if shouldStopVoice {
                await stopVoiceRecording()
            }
            await chatSession.submitTurn(submission)
        }
    }
}
