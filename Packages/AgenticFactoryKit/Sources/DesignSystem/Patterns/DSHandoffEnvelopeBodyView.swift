// ABOUTME: DesignSystem/Patterns/DSHandoffEnvelopeBodyView.swift
// ROLE: Переиспользуемое тело инспектора конверта HandoffEnvelope (#H-N) и канонический тон HandoffOutcomeStatus.
// BOUNDARIES: Чистое SwiftUI-представление поверх Domain и DesignSystem; запрещены сетевые/дисковые вызовы и PresentationState.
// CONTEXT: Устраняет дублирование рендера summary/anchors/openRisks/modifiedPaths между поповерами чата и диагностики.

package import Domain
package import SwiftUI

package extension HandoffOutcomeStatus {
    /// Канонический семантический тон `DSTone` для статуса завершения хэндоффа.
    var dsTone: DSTone {
        switch self {
        case .completed: .success
        case .partial: .warning
        case .architecturalBlocker: .danger
        }
    }

    /// Канонический символ `AppSymbols` для статуса завершения хэндоффа.
    var dsSymbol: String {
        switch self {
        case .completed: AppSymbols.statusSuccess
        case .partial: AppSymbols.statusWarning
        case .architecturalBlocker: AppSymbols.statusError
        }
    }
}

/// Единое тело поповера `HandoffEnvelope` с отображением сводки, якорей, открытых рисков и изменённых файлов.
package struct DSHandoffEnvelopeBodyView: View {
    private enum Tokens {
        static let maxAnchorsVisible = 6
        static let maxRisksVisible = 6
        static let maxFilesVisible = 6
    }

    @Environment(\.theme) private var theme

    package let envelope: HandoffEnvelope?
    package let isLoading: Bool
    package let languageManager: LanguageManager

    package init(
        envelope: HandoffEnvelope?,
        isLoading: Bool,
        languageManager: LanguageManager = .shared
    ) {
        self.envelope = envelope
        self.isLoading = isLoading
        self.languageManager = languageManager
    }

    package var body: some View {
        if let envelope {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(envelope.summary)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !envelope.exactAnchors.isEmpty {
                    anchorsSection(envelope.exactAnchors)
                }

                if !envelope.openRisks.isEmpty {
                    risksSection(envelope.openRisks)
                }

                if !envelope.modifiedRelativePaths.isEmpty {
                    modifiedFilesSection(envelope.modifiedRelativePaths)
                }
            }
        } else if isLoading {
            HStack(spacing: DSSpacing.xs) {
                ProgressView()
                    .controlSize(.small)
                Text(AppStrings.SquadHandoffs.chipBodyLoading(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
            }
        } else {
            Text(AppStrings.SquadHandoffs.chipBodyUnavailable(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
        }
    }

    private func anchorsSection(_ anchors: [HandoffExactAnchor]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            ForEach(Array(anchors.prefix(Tokens.maxAnchorsVisible).enumerated()), id: \.offset) { _, anchor in
                Text(anchor.formattedReference)
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.accentPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private func risksSection(_ risks: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            ForEach(Array(risks.prefix(Tokens.maxRisksVisible).enumerated()), id: \.offset) { _, risk in
                Text(risk)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func modifiedFilesSection(_ paths: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(AppStrings.SquadHandoffs.chipModifiedFilesHeader(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            ForEach(paths.prefix(Tokens.maxFilesVisible), id: \.self) { path in
                Text(path)
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }
}
