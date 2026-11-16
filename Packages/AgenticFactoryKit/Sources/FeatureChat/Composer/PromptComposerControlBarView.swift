// ABOUTME: FeatureChat/Composer/PromptComposerControlBarView.swift
// ROLE: Нижняя панель управления композера промпта (вложения, слот ветки/worktree, права, диктовка и Send/Stop).
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem; не импортирует FeatureSourceControl или SourceControlStore.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, FeatureChat)

import DesignSystem
import Domain
import PresentationState
import SwiftUI

private enum ControlBarSymbols {
    static let paperclip = "paperclip"
    static let photo = "photo"
}

struct PromptComposerControlBarView<LeadingControlAccessory: View>: View {
    let languageManager: LanguageManager
    @Binding var selectedPermissionMode: AgentLocalPermissionMode
    let onPermissionModeSelected: ((AgentLocalPermissionMode) -> Void)?
    let onSubmit: () -> Void
    let leadingControlAccessory: LeadingControlAccessory

    @Environment(PromptComposerStore.self) private var composerStore
    @Environment(ChatSessionStore.self) private var chatSession

    @State private var showAttachmentPopover = false
    @State private var showPermissionPopover = false

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            attachmentButton

            leadingControlAccessory

            permissionModeButton

            Spacer(minLength: DSSpacing.xs)

            voiceButton

            sendStopButton
        }
    }

    private var attachmentButton: some View {
        DSIconButton(
            systemImage: ControlBarSymbols.paperclip,
            tooltip: AppStrings.PromptComposer.addContextTooltip(manager: languageManager),
            variant: .ghost,
            size: .compact,
            isActive: showAttachmentPopover,
            accessibilityID: AppAccessibilityIDs.PromptComposer.addContextButton
        ) {
            showAttachmentPopover.toggle()
        }
        .popover(isPresented: $showAttachmentPopover, arrowEdge: .top) {
            DSPopoverContainer {
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    DSPopoverOptionRow(
                        title: AppStrings.PromptComposer.addContextFiles(manager: languageManager),
                        systemImage: AppSymbols.folder,
                        accessibilityID: AppAccessibilityIDs.PromptComposer.addContextFiles
                    ) {
                        showAttachmentPopover = false
                        Task {
                            await composerStore.pickAttachments(mode: .files)
                        }
                    }

                    DSPopoverOptionRow(
                        title: AppStrings.PromptComposer.addContextImages(manager: languageManager),
                        systemImage: ControlBarSymbols.photo,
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
        DSChip(
            text: AppStrings.permissionModeBadge(selectedPermissionMode, manager: languageManager),
            systemImage: selectedPermissionMode.symbolName,
            tone: permissionTone(selectedPermissionMode),
            accessibilityID: AppAccessibilityIDs.PromptComposer.permissionModeChip,
            onTap: {
                showPermissionPopover.toggle()
            }
        )
        .optionalHelp(AppStrings.PromptComposer.permissionsSelectorTooltip(manager: languageManager))
        .popover(isPresented: $showPermissionPopover, arrowEdge: .top) {
            DSPopoverContainer {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(AppStrings.PromptComposer.permissionsPopoverTitle(manager: languageManager))
                        .font(DSTypography.captionMedium)

                    DSDivider()

                    ForEach(AgentLocalPermissionMode.allCases) { mode in
                        DSPopoverOptionRow(
                            title: AppStrings.permissionModeTitle(mode, manager: languageManager),
                            subtitle: AppStrings.permissionModeDescription(mode, manager: languageManager),
                            systemImage: mode.symbolName,
                            isSelected: mode == selectedPermissionMode,
                            tone: permissionTone(mode),
                            accessibilityID: AppAccessibilityIDs.PromptComposer.permissionModeOption(mode.rawValue)
                        ) {
                            selectedPermissionMode = mode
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
            variant: isRecording ? .outlined : .ghost,
            size: .compact,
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
            variant: .outlined,
            size: .compact,
            isActive: isInFlight || composerStore.canSubmit,
            accessibilityID: AppAccessibilityIDs.PromptComposer.sendStopButton
        ) {
            if isInFlight {
                Task {
                    await chatSession.cancelTurn()
                }
            } else {
                onSubmit()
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
