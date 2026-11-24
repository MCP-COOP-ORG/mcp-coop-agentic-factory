// ABOUTME: FeatureSettings/Sandbox/SettingsMicroVMCardView.swift
// ROLE: Карточка управления OCI-образом Tier 2 Micro-VM (статус загрузки/готовности, digest, размер, скачивание и удаление).
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без импортов EngineSandbox, Virtualization или Containerization.
// CONTEXT: Встраивается в RuntimeSandboxSectionView единого окна настроек.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Карточка статуса и обслуживания OCI-образа для изолированного контура Tier 2 Micro-VM.
struct SettingsMicroVMCardView: View {
    private enum Tokens {
        static let digestPrefixLength = 19
        static let statusBadgeMaxLines = 2
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isOperationBusy: Bool {
        settingsStore.isOCIOperationInFlight || settingsStore.ociImageStatus.isBusy
    }

    private var isUnavailable: Bool {
        if case .unavailable = settingsStore.ociImageStatus {
            return true
        }
        return false
    }

    private var statusTone: DSTone {
        switch settingsStore.ociImageStatus {
        case .notInstalled:
            .neutral
        case .pulling:
            .info
        case .ready:
            .success
        case .unavailable:
            .warning
        case .failed:
            .danger
        }
    }

    var body: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                headerRow
                statusDetailsRow
                actionButtonsRow
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task {
            await settingsStore.refreshOCIImageStatus()
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: DSSpacing.sm) {
            Label(
                AppStrings.ZeroTrust.ociSectionTitle(manager: languageManager),
                systemImage: AppSymbols.shieldCheck
            )
            .font(DSTypography.cardTitle)
            .foregroundStyle(theme.textPrimary)

            Spacer(minLength: DSSpacing.xs)

            DSBadge(
                text: AppStrings.ZeroTrust.ociStatusTitle(settingsStore.ociImageStatus, manager: languageManager),
                tone: statusTone
            )
            .lineLimit(Tokens.statusBadgeMaxLines)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.ociStatusBadge)
        }
    }

    @ViewBuilder
    private var statusDetailsRow: some View {
        switch settingsStore.ociImageStatus {
        case let .pulling(progress):
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                ProgressView(value: min(max(progress, 0), 1))
                    .progressViewStyle(.linear)
                Text(AppStrings.ZeroTrust.ociPullStageSubtitle(progress: progress, manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
            }
        case let .ready(_, digest, totalBytes):
            HStack(spacing: DSSpacing.md) {
                Text(String(digest.prefix(Tokens.digestPrefixLength)))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .textSelection(.enabled)

                Text(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
            }
        case .notInstalled, .unavailable, .failed:
            EmptyView()
        }
    }

    private var actionButtonsRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Button {
                Task { await settingsStore.pullOCIImage() }
            } label: {
                DSButtonLabel(
                    AppStrings.ZeroTrust.ociPullButton(manager: languageManager),
                    leadingSymbol: AppSymbols.downloadCircle
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .disabled(isOperationBusy || isUnavailable)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.ociPullImageButton)

            Button {
                Task { await settingsStore.removeOCIImage() }
            } label: {
                DSButtonLabel(
                    AppStrings.ZeroTrust.ociRemoveButton(manager: languageManager),
                    leadingSymbol: AppSymbols.trash
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .disabled(isOperationBusy || !settingsStore.ociImageStatus.isReady)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.ociRemoveImageButton)
        }
    }
}
