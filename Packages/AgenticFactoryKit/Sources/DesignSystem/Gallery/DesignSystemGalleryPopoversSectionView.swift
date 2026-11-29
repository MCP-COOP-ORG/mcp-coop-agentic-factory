// ABOUTME: DesignSystem/Gallery/DesignSystemGalleryPopoversSectionView.swift
// ROLE: Секция витрины DesignSystem с живой демонстрацией 4 шаблонов поповеров и поверхностей Liquid Glass.
// BOUNDARIES: Чистый презентационный компонент галереи поверх примитивов и паттернов DesignSystem без сторов и AppKit.
// CONTEXT: Вынесена из DesignSystemGalleryView для удержания потолка строк и визуальной проверки DSPopover и оверлеев.

import SwiftUI

/// Интерактивная витрина всех 4 шаблонов поповеров (`Selector`, `Inspector`, `Confirm`, `Hover/Preview`) и оверлеев.
struct DesignSystemGalleryPopoversSectionView: View {
    private enum Tokens {
        static let selectorMaxVisibleItems = 4
        static let floatingPreviewWidth: CGFloat = 220
        static let statusDotSize: CGFloat = 6
    }

    @Environment(\.theme) private var theme

    private let manager: LanguageManager
    private let onTriggerBanner: (() -> Void)?
    private let onTriggerEscalation: (() -> Void)?
    private let onTriggerModal: (() -> Void)?

    @State private var isSelectorPresented = false
    @State private var isInspectorPresented = false
    @State private var popoverSelection = "default"
    @State private var confirmResetCount = 0

    init(
        manager: LanguageManager = .shared,
        onTriggerBanner: (() -> Void)? = nil,
        onTriggerEscalation: (() -> Void)? = nil,
        onTriggerModal: (() -> Void)? = nil
    ) {
        self.manager = manager
        self.onTriggerBanner = onTriggerBanner
        self.onTriggerEscalation = onTriggerEscalation
        self.onTriggerModal = onTriggerModal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            Text(AppStrings.DesignSystem.demoPopoverButton(manager: manager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)

            interactivePopoverTriggersRow
            floatingSurfacesShowcaseCard
            overlayTriggersRow
        }
    }

    private var interactivePopoverTriggersRow: some View {
        HStack(spacing: DSSpacing.md) {
            selectorTriggerButton
            inspectorTriggerButton
            confirmTriggerButton

            if confirmResetCount > 0 {
                DSBadge(text: "Reset x\(confirmResetCount)", tone: .neutral, isMonospaced: true)
            }
        }
    }

    private var selectorTriggerButton: some View {
        Button {
            isSelectorPresented.toggle()
        } label: {
            DSButtonLabel(
                AppStrings.DesignSystem.demoPopoverButton(manager: manager),
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(isActive: isSelectorPresented)
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoPopoverButton)
        .popover(isPresented: $isSelectorPresented, arrowEdge: .bottom) {
            selectorPopoverContent
        }
    }

    private var inspectorTriggerButton: some View {
        Button {
            isInspectorPresented.toggle()
        } label: {
            DSButtonLabel(
                "Inspector",
                leadingSymbol: AppSymbols.infoOutline,
                trailingSymbol: AppSymbols.chevronDown
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .info,
            size: .m,
            behavior: DSButtonBehavior(isActive: isInspectorPresented)
        )))
        .popover(isPresented: $isInspectorPresented, arrowEdge: .bottom) {
            inspectorPopoverContent
        }
    }

    private var confirmTriggerButton: some View {
        DSDestructiveConfirmIconButton(
            title: "Confirm",
            systemImage: AppSymbols.trash,
            tooltip: "Reset demo selection",
            confirmTitle: "Reset Demo Selection?",
            confirmMessage: "Restores the default sandbox policy selection in this preview.",
            confirmActionTitle: "Reset",
            cancelTitle: AppStrings.Modal.closeButton(manager: manager),
            onConfirm: {
                popoverSelection = "default"
                confirmResetCount += 1
            }
        )
    }

    private var selectorPopoverContent: some View {
        DSPopoverContainer(surface: .nativeGlass) {
            DSScrollablePopoverList(itemCount: 2, maxVisibleItems: Tokens.selectorMaxVisibleItems) {
                DSPopoverOptionRow(
                    title: "Default Policy",
                    subtitle: "Balanced sandbox",
                    systemImage: AppSymbols.securityShield,
                    isSelected: popoverSelection == "default",
                    tone: .accent
                ) {
                    popoverSelection = "default"
                    isSelectorPresented = false
                }
                DSPopoverOptionRow(
                    title: "Strict Isolation",
                    subtitle: "Read-only workspace",
                    systemImage: AppSymbols.bolt,
                    isSelected: popoverSelection == "strict",
                    tone: .warning
                ) {
                    popoverSelection = "strict"
                    isSelectorPresented = false
                }
            }
        }
    }

    private var inspectorPopoverContent: some View {
        DSPopoverContainer(width: DSControlMetrics.popoverInspectorWidth, surface: .nativeGlass) {
            DSPopoverHeader(
                systemImage: AppSymbols.shieldCheck,
                title: "Sandbox Passport",
                subtitle: "Native inspector template",
                tone: .info
            ) {
                DSBadge(text: popoverSelection.uppercased(), tone: .success, isMonospaced: true)
            }

            Text(verbatim: "Unified inspector popover template built on DSPopoverContainer and DSPopoverHeader.")
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: DSSpacing.xs) {
                DSChip(text: "nativeGlass", codePrefix: "SURFACE", tone: .info)
                DSChip(text: "SE-0458", codePrefix: "SWIFT", tone: .teal)
            }

            DSDivider()

            HStack {
                Spacer(minLength: 0)
                Button {
                    isInspectorPresented = false
                } label: {
                    DSButtonLabel(AppStrings.Modal.closeButton(manager: manager))
                }
                .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
            }
        }
        .onExitCommand {
            isInspectorPresented = false
        }
    }

    private var floatingSurfacesShowcaseCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                Text(verbatim: "Floating Surfaces (.floatingGlass & .floatingCapsule)")
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)

                HStack(alignment: .top, spacing: DSSpacing.lg) {
                    floatingGlassPreviewCard
                    floatingCapsulePreviewBadge
                }
            }
        }
    }

    private var floatingGlassPreviewCard: some View {
        DSPopoverContainer(
            width: Tokens.floatingPreviewWidth,
            surface: .floatingGlass(showsBottomTail: true)
        ) {
            DSPopoverHeader(
                systemImage: AppSymbols.contextGraph,
                title: "DesignSystem",
                tone: .teal
            )
            .showsDivider(false)
            Text(verbatim: "Floating glass hover card with bottom tail and matte backing.")
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var floatingCapsulePreviewBadge: some View {
        DSPopoverContainer(width: nil, surface: .floatingCapsule) {
            HStack(spacing: DSSpacing.xs) {
                Circle()
                    .fill(theme.accentPrimary)
                    .frame(width: Tokens.statusDotSize, height: Tokens.statusDotSize)
                Text(verbatim: "Turn #14")
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
                Text(verbatim: "12.4k (42%)")
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
            }
            .fixedSize()
        }
    }

    @ViewBuilder
    private var overlayTriggersRow: some View {
        if onTriggerBanner != nil || onTriggerEscalation != nil || onTriggerModal != nil {
            HStack(spacing: DSSpacing.md) {
                if let onTriggerBanner {
                    Button(action: onTriggerBanner) {
                        DSButtonLabel(
                            AppStrings.DesignSystem.demoBannerButton(manager: manager),
                            leadingSymbol: AppSymbols.statusInfo
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoBannerButton)
                }
                if let onTriggerEscalation {
                    Button(action: onTriggerEscalation) {
                        DSButtonLabel(
                            AppStrings.DesignSystem.demoEscalationButton(manager: manager),
                            leadingSymbol: AppSymbols.securityShield
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoEscalationButton)
                }
                if let onTriggerModal {
                    Button(action: onTriggerModal) {
                        DSButtonLabel(
                            AppStrings.DesignSystem.demoModalButton(manager: manager),
                            leadingSymbol: AppSymbols.openExternalApp
                        )
                    }
                    .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.DesignSystem.demoModalButton)
                }
            }
        }
    }
}
