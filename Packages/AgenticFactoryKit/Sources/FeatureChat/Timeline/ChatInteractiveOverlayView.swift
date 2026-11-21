// ABOUTME: FeatureChat/Timeline/ChatInteractiveOverlayView.swift
// ROLE: Нижнее плавающее окно интерактивов (/grill-me, /learn, /plan) без затемнения фона с возможностью сворачивания.
// BOUNDARIES: Читает только @Environment(ChatSessionStore.self) и DesignSystem; не блокирует скролл ленты выше.
// CONTEXT: Модуль FeatureChat (Timeline) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Плавающий нижний оверлей для интерактивных сценариев `/grill-me`, `/learn` и подтверждения `/plan`.
struct ChatInteractiveOverlayView: View {
    private enum Tokens {
        static let customOptionID = "custom"
        static let grillBadge = "/grill-me"
        static let learnBadge = "/learn"
        static let planBadge = "/plan"
    }

    @Environment(ChatSessionStore.self) private var chatSession
    @Environment(\.theme) private var theme

    @State private var customGrillAnswer = ""
    @State private var editableLearnScope: HarnessScope = .local

    let kind: ChatInteractiveOverlayKind
    let languageManager: LanguageManager

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            overlayHeader

            if !chatSession.isInteractiveOverlayMinimized {
                overlayContent
            }
        }
        .padding(.horizontal, DSSpacing.md)
        .padding(.vertical, chatSession.isInteractiveOverlayMinimized ? DSSpacing.xs : DSSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DSChatMetrics.overlayCornerRadius, style: .continuous)
                .fill(theme.surfaceContent)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSChatMetrics.overlayCornerRadius, style: .continuous)
                .strokeBorder(theme.borderStrong, lineWidth: DSStroke.subtle)
        )
        .shadow(
            color: theme.cardShadowColor.opacity(DSChatMetrics.overlayShadowOpacity),
            radius: DSChatMetrics.overlayShadowRadius,
            x: .zero,
            y: DSChatMetrics.overlayShadowOffsetY
        )
        .padding(.horizontal, DSSpacing.md)
        .padding(.bottom, DSSpacing.sm)
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.interactiveOverlay)
    }

    private var overlayHeader: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(text: badgeText, tone: badgeTone, isMonospaced: true)
            Text(verbatim: headerTitle)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 0)

            DSIconButton(
                systemImage: chatSession.isInteractiveOverlayMinimized ? AppSymbols.chevronUp : AppSymbols.chevronDown,
                tooltip: chatSession.isInteractiveOverlayMinimized
                    ? AppStrings.Chat.overlayExpand(manager: languageManager)
                    : AppStrings.Chat.overlayMinimize(manager: languageManager),
                variant: .chromeless,
                size: .compact,
                iconSize: DSControlMetrics.barIconSize,
                accessibilityID: AppAccessibilityIDs.Chat.overlayMinimizeButton
            ) {
                withAnimation(DSAnimation.micro) {
                    chatSession.setInteractiveOverlayMinimized(!chatSession.isInteractiveOverlayMinimized)
                }
            }
        }
        .frame(minHeight: chatSession.isInteractiveOverlayMinimized ? DSChatMetrics.overlayMinimizedHeight : nil)
    }

    @ViewBuilder
    private var overlayContent: some View {
        switch kind {
        case let .grill(payload):
            grillContent(payload)
        case let .learn(proposal):
            learnContent(proposal)
        case .planProceed:
            planProceedContent
        }
    }

    private func grillContent(_ payload: InteractiveGrillQuestionPayload) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(verbatim: payload.question)
                .font(DSTypography.body)
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            grillOptionsList(for: payload)
            grillCustomAnswerRow
        }
    }

    private func grillOptionsList(for payload: InteractiveGrillQuestionPayload) -> some View {
        ForEach(payload.options) { option in
            Button {
                Task {
                    await chatSession.submitGrillAnswers(selectedOptionID: option.id)
                }
            } label: {
                HStack(spacing: DSSpacing.xs) {
                    Text(verbatim: option.title)
                        .font(DSTypography.bodyMedium)
                        .foregroundStyle(theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if option.isRecommended {
                        DSBadge(
                            text: AppStrings.Chat.grillRecommended(manager: languageManager),
                            tone: .accent
                        )
                    }
                }
                .dsElevatedInteractiveRow()
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .accessibilityIdentifier(AppAccessibilityIDs.Chat.grillOption(option.id))
        }
    }

    private var grillCustomAnswerRow: some View {
        HStack(spacing: DSSpacing.xs) {
            DSTextField(
                placeholder: AppStrings.Chat.grillHeader(manager: languageManager),
                text: $customGrillAnswer,
                accessibilityID: AppAccessibilityIDs.Chat.grillCustomAnswerField
            )
            DSButton(
                title: AppStrings.Chat.undoConfirm(manager: languageManager),
                variant: .primary,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Chat.grillSubmitButton
            ) {
                let answer = customGrillAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !answer.isEmpty else { return }
                customGrillAnswer = ""
                Task {
                    await chatSession.submitGrillAnswers(
                        selectedOptionID: Tokens.customOptionID,
                        customAnswer: answer
                    )
                }
            }
        }
    }

    private func learnContent(_ proposal: HarnessLearnProposal) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(verbatim: proposal.summary)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            DSCodeScrollSurface(text: proposal.markdownContent)

            HStack(spacing: DSSpacing.xs) {
                Spacer(minLength: 0)
                DSButton(
                    title: AppStrings.Chat.learnDismissButton(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Chat.learnDismissButton
                ) {
                    chatSession.dismissLearnProposal()
                }
                DSButton(
                    title: AppStrings.Chat.learnSaveButton(manager: languageManager),
                    variant: .primary,
                    size: .compact,
                    accessibilityID: AppAccessibilityIDs.Chat.learnSaveButton
                ) {
                    var updated = proposal
                    updated.recommendedScope = editableLearnScope
                    Task {
                        _ = await chatSession.acceptLearnProposal(updated)
                    }
                }
            }
        }
        .onAppear {
            editableLearnScope = proposal.recommendedScope
        }
    }

    private var planProceedContent: some View {
        HStack(spacing: DSSpacing.sm) {
            Text(AppStrings.Chat.planProceedTooltip(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            DSButton(
                title: AppStrings.Chat.planProceedButton(manager: languageManager),
                leadingSymbol: AppSymbols.wandAndStars,
                variant: .primary,
                size: .compact,
                accessibilityID: AppAccessibilityIDs.Chat
                    .planProceedButton(chatSession.pendingPlanConfirmationMessageID ?? UUID())
            ) {
                let prompt = AppStrings.Chat.planProceedPrompt(manager: languageManager)
                Task {
                    await chatSession.confirmPlanProceed(prompt: prompt)
                }
            }
        }
    }

    private var badgeText: String {
        switch kind {
        case .grill: Tokens.grillBadge
        case .learn: Tokens.learnBadge
        case .planProceed: Tokens.planBadge
        }
    }

    private var badgeTone: DSTone {
        switch kind {
        case .grill: .accent
        case .learn: .teal
        case .planProceed: .violet
        }
    }

    private var headerTitle: String {
        switch kind {
        case .grill:
            AppStrings.Chat.grillHeader(manager: languageManager)
        case let .learn(proposal):
            AppStrings.Chat.learnBannerTitle(
                kind: proposal.kind,
                slug: proposal.suggestedSlug,
                manager: languageManager
            )
        case .planProceed:
            AppStrings.Chat.planProceedButton(manager: languageManager)
        }
    }
}
