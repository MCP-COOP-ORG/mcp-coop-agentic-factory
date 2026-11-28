// ABOUTME: FeatureChat/Composer/PromptComposerAttachmentStripView.swift
// ROLE: Компактная горизонтальная лента вложений (мини-превью картинок, иконки документов) и @-упоминаний справа от скрепки.
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem и CGImageSource; без AppKit-типов и бизнес-логики.
// CONTEXT: Встраивается в PromptComposerControlBarView без сдвига и сжатия правых управляющих кнопок.

internal import CoreGraphics
internal import ImageIO
import DesignSystem
import Domain
import PresentationState
import SwiftUI

private nonisolated enum AttachmentStripTokens {
    static let maxThumbnailPixelSize: CGFloat = 64
    static let thumbnailScale: CGFloat = 1
    static let firstImageIndex = 0
    static let mentionHorizontalPadding: CGFloat = 6
    static let mentionVerticalPadding: CGFloat = 3
    static let mentionTitleMaxWidth: CGFloat = 140
}

/// Горизонтальная прокручиваемая полоса вложений и `@`-упоминаний для панели управления композера.
struct PromptComposerAttachmentStripView: View {
    let attachments: [ComposerAttachmentDraft]
    let mentions: [AtMentionAttachment]
    let languageManager: LanguageManager
    let onRemoveAttachment: (UUID) -> Void
    let onRemoveMention: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(attachments) { attachment in
                    AttachmentThumbTileView(
                        attachment: attachment,
                        removeTooltip: AppStrings.PromptComposer.attachmentRemoveTooltip(manager: languageManager),
                        onRemove: {
                            onRemoveAttachment(attachment.id)
                        }
                    )
                }

                ForEach(mentions) { mention in
                    CompactMentionBadgeView(
                        mention: mention,
                        languageManager: languageManager,
                        onRemove: {
                            onRemoveMention(mention.id)
                        }
                    )
                }
            }
            .padding(.vertical, DSSpacing.xxs)
        }
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.attachmentStrip)
    }
}

private struct AttachmentThumbTileView: View {
    @Environment(\.theme) private var theme
    @State private var thumbnail: Image?
    @State private var isHovered = false

    let attachment: ComposerAttachmentDraft
    let removeTooltip: String
    let onRemove: () -> Void

    private var tileSize: CGFloat {
        DSControlMetrics.composerAttachmentThumbSize
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .fill(theme.surfaceElevated)

            if attachment.isImage, let thumbnail {
                thumbnail
                    .resizable()
                    .scaledToFill()
                    .frame(width: tileSize, height: tileSize)
                    .clipped()
            } else {
                Image(systemName: attachment.isImage ? AppSymbols.photo : AppSymbols.document)
                    .font(.system(size: DSControlMetrics.buttonSizeS, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .frame(width: tileSize, height: tileSize)
        .clipShape(RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .strokeBorder(isHovered ? theme.borderHover : theme.borderSubtle, lineWidth: DSStroke.subtle)
        )
        .overlay(alignment: .topTrailing) {
            HoverRemoveBadgeButton(
                isVisible: isHovered,
                tooltip: removeTooltip,
                accessibilityID: AppAccessibilityIDs.PromptComposer.attachmentRemoveButton(attachment.id),
                onRemove: onRemove
            )
        }
        .contentShape(RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous))
        .help(attachment.fileURL.path)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.attachmentChip(attachment.id))
        .task(id: attachment.fileURL) {
            guard attachment.isImage else {
                thumbnail = nil
                return
            }
            if let cgImage = await AttachmentThumbnailLoader.loadThumbnail(
                from: attachment.fileURL,
                maxPixelSize: AttachmentStripTokens.maxThumbnailPixelSize
            ) {
                thumbnail = Image(decorative: cgImage, scale: AttachmentStripTokens.thumbnailScale)
            } else {
                thumbnail = nil
            }
        }
    }
}

private struct CompactMentionBadgeView: View {
    @Environment(\.theme) private var theme
    @State private var isHovered = false

    let mention: AtMentionAttachment
    let languageManager: LanguageManager
    let onRemove: () -> Void

    private var tone: DSTone {
        theme.tone(for: mention.badge)
    }

    var body: some View {
        HStack(spacing: DSSpacing.xxs) {
            Text(AppStrings.atMentionBadgeLabel(mention.badge, manager: languageManager))
                .font(DSTypography.monoMicro)
                .foregroundStyle(theme.toneColor(for: tone))

            Text(mention.displayTitle)
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: AttachmentStripTokens.mentionTitleMaxWidth, alignment: .leading)
        }
        .padding(.horizontal, AttachmentStripTokens.mentionHorizontalPadding)
        .padding(.vertical, AttachmentStripTokens.mentionVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .fill(theme.subtleFillColor(for: tone))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: tone), lineWidth: DSStroke.subtle)
        )
        .overlay(alignment: .topTrailing) {
            HoverRemoveBadgeButton(
                isVisible: isHovered,
                tooltip: AppStrings.PromptComposer.atMentionChipRemoveTooltip(manager: languageManager),
                accessibilityID: nil,
                onRemove: onRemove
            )
        }
        .contentShape(RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous))
        .help(mention.displayTitle)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityIdentifier(AppAccessibilityIDs.PromptComposer.mentionChip(mention.id))
    }
}

private struct HoverRemoveBadgeButton: View {
    @Environment(\.theme) private var theme

    let isVisible: Bool
    let tooltip: String
    let accessibilityID: String?
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            Image(systemName: AppSymbols.clearText)
                .font(.system(size: DSControlMetrics.composerAttachmentRemoveSize, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .background(
                    Circle()
                        .fill(theme.surfaceElevated)
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .optionalAccessibilityIdentifier(accessibilityID)
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
        .animation(DSAnimation.hover, value: isVisible)
    }
}

private nonisolated enum AttachmentThumbnailLoader {
    @concurrent
    static func loadThumbnail(from url: URL, maxPixelSize: CGFloat) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(
            source,
            AttachmentStripTokens.firstImageIndex,
            options as CFDictionary
        )
    }
}
