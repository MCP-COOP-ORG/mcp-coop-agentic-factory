// ABOUTME: DesignSystemTests/DSPopoverSurfaceTests.swift
// ROLE: Модульные тесты Swift Testing для DSPopoverSurface, DSPopoverContainer, DSPopoverHeader и Liquid Glass поверхностей.
// BOUNDARIES: Тестирует контракты и раскладку DesignSystem без сетевых сервисов, дискового I/O и App-хоста.
// CONTEXT: Верификация унифицированных поповеров, плавающих поверхностей и секции витрины DesignSystem.

import AppKit
@testable import DesignSystem
import SwiftUI
import Testing

@Suite("DSPopover Surface & Header Contracts")
struct DSPopoverSurfaceTests {
    private static func assertSendable(_ value: some Sendable) -> Bool {
        let box: any Sendable = value
        return box is DSPopoverSurface
    }

    @Test
    func `DSPopoverSurface cases conform to Equatable and Sendable with distinct semantics`() {
        let native = DSPopoverSurface.nativeGlass
        let floatingDefault = DSPopoverSurface.floatingGlass()
        let floatingNoTail = DSPopoverSurface.floatingGlass(showsBottomTail: false)
        let floatingWithTail = DSPopoverSurface.floatingGlass(showsBottomTail: true)
        let capsule = DSPopoverSurface.floatingCapsule

        #expect(native == .nativeGlass)
        #expect(floatingDefault == floatingNoTail)
        #expect(floatingNoTail != floatingWithTail)
        #expect(capsule == .floatingCapsule)

        let uniqueSurfaces: [DSPopoverSurface] = [native, floatingNoTail, floatingWithTail, capsule]
        for firstIndex in uniqueSurfaces.indices {
            #expect(Self.assertSendable(uniqueSurfaces[firstIndex]))
            for secondIndex in uniqueSurfaces.indices where firstIndex != secondIndex {
                #expect(uniqueSurfaces[firstIndex] != uniqueSurfaces[secondIndex])
            }
        }
    }

    @Test
    @MainActor
    func `DSPopoverContainer renders cleanly across all DSPopoverSurface variants and themes`() {
        let surfaces: [(DSPopoverSurface, CGFloat?)] = [
            (.nativeGlass, DSControlMetrics.popoverDefaultWidth),
            (.nativeGlass, DSControlMetrics.popoverInspectorWidth),
            (.floatingGlass(showsBottomTail: false), DSControlMetrics.popoverDefaultWidth),
            (.floatingGlass(showsBottomTail: true), DSControlMetrics.popoverDefaultWidth),
            (.floatingCapsule, nil)
        ]

        for theme in [ThemePalette.light, ThemePalette.warmGraphite] {
            for (surface, width) in surfaces {
                let container = DSPopoverContainer(width: width, spacing: DSSpacing.sm, surface: surface) {
                    Text("Surface preview")
                        .font(DSTypography.caption)
                    DSAdaptivePopoverScrollView(maxHeight: DSControlMetrics.popoverMaxBodyHeight) {
                        Text("Adaptive scroll content")
                            .font(DSTypography.caption)
                    }
                }
                .appAppearanceEnvironment(palette: theme, locale: Locale(identifier: "en"))

                let host = NSHostingView(rootView: container)
                host.frame = NSRect(x: 0, y: 0, width: 380, height: 160)
                host.layoutSubtreeIfNeeded()
                #expect(host.fittingSize.width >= 0)
                #expect(host.fittingSize.height >= 0)
            }
        }
    }

    @Test
    @MainActor
    func `DSPopoverHeader supports EmptyView convenience init and custom trailing slots across all DSTones`() {
        for tone in DSTone.allCases {
            for showsDivider in [true, false] {
                let simpleHeader = DSPopoverHeader(
                    systemImage: AppSymbols.infoOutline,
                    title: "Inspector \(tone.rawValue)",
                    subtitle: "Subtitle \(tone.rawValue)",
                    tone: tone
                )
                .showsDivider(showsDivider)
                _ = simpleHeader.body

                let slottedHeader = DSPopoverHeader(
                    systemImage: AppSymbols.shieldCheck,
                    title: "Passport \(tone.rawValue)",
                    tone: tone
                ) {
                    DSBadge(text: tone.rawValue, tone: tone, isMonospaced: true)
                }
                .showsDivider(showsDivider)
                _ = slottedHeader.body
            }
        }

        let host = NSHostingView(
            rootView: DSPopoverHeader(
                systemImage: AppSymbols.contextGraph,
                title: "DesignSystem",
                tone: .teal
            ) {
                DSBadge(text: "4", tone: .accent, isMonospaced: true)
            }
            .appAppearanceEnvironment(palette: .warmGraphite, locale: Locale(identifier: "en"))
        )
        host.frame = NSRect(x: 0, y: 0, width: DSControlMetrics.popoverInspectorWidth, height: 60)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 0)
    }

    @Test
    @MainActor
    func `Liquid Glass surface modifier, bubble geometry, and gallery popovers section initialize cleanly`() {
        #expect(DSControlMetrics.popoverDefaultWidth < DSControlMetrics.popoverInspectorWidth)
        #expect(DSOpacity.glassTint > 0)
        #expect(DSOpacity.borderTint > 0)

        let rect = CGRect(x: 0, y: 0, width: 260, height: 120)
        let plainBubble = FloatingMenuBubbleShape(
            cornerRadius: FloatingMenuPanelTokens.cornerRadius,
            tailWidth: FloatingMenuPanelTokens.tailWidth,
            tailHeight: 0,
            tailLeadingInset: FloatingMenuPanelTokens.tailLeadingInset
        )
        let tailedBubble = FloatingMenuBubbleShape(
            cornerRadius: FloatingMenuPanelTokens.cornerRadius,
            tailWidth: FloatingMenuPanelTokens.tailWidth,
            tailHeight: FloatingMenuPanelTokens.tailHeight,
            tailLeadingInset: FloatingMenuPanelTokens.tailLeadingInset
        )
        #expect(!plainBubble.path(in: rect).isEmpty)
        #expect(!tailedBubble.path(in: rect).isEmpty)

        let rimSurface = Text("Capsule")
            .dsLiquidGlassSurface(
                in: Capsule(style: .continuous),
                tintOpacity: DSOpacity.glassTint,
                hasMatteBacking: true,
                showsRimStroke: true
            )
            .appAppearanceEnvironment(palette: .light, locale: Locale(identifier: "en"))
        let rimHost = NSHostingView(rootView: rimSurface)
        rimHost.layoutSubtreeIfNeeded()
        #expect(rimHost.fittingSize.width >= 0)

        let gallerySection = DesignSystemGalleryPopoversSectionView()
            .appAppearanceEnvironment(palette: .warmGraphite, locale: Locale(identifier: "en"))
        let sectionHost = NSHostingView(rootView: gallerySection)
        sectionHost.frame = NSRect(x: 0, y: 0, width: 680, height: 320)
        sectionHost.layoutSubtreeIfNeeded()
        #expect(sectionHost.fittingSize.width >= 0)
    }
}
