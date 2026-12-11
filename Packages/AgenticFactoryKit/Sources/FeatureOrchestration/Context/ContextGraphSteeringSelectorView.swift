// ABOUTME: FeatureOrchestration/Context/ContextGraphSteeringSelectorView.swift
// ROLE: Компактный селектор режима доступа (Default / Write / Read / Freeze) узла графа контекста в паспорте узла.
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem, AppWorkspaceContext и WorkbenchEventDispatcher; без импортов Engine*.
// CONTEXT: Позволяет пользователю задавать или снимать политику контекстного скоупа миссии на уровне активной чат-сессии.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Компактная панель выбора политики доступа узла графа `.context/` для активной сессии.
struct ContextGraphSteeringSelectorView: View {
    private enum Tokens {
        static let defaultAccessibilityKey = "default"
    }

    private enum ModeOption: CaseIterable {
        case defaultMode
        case writable
        case readOnly
        case frozen

        var mode: ContextNodeAccessMode? {
            switch self {
            case .defaultMode: nil
            case .writable: .writable
            case .readOnly: .readOnly
            case .frozen: .frozen
            }
        }

        var tone: DSTone {
            switch self {
            case .defaultMode: .neutral
            case .writable: .success
            case .readOnly: .info
            case .frozen: .warning
            }
        }

        var symbol: String {
            switch self {
            case .defaultMode: AppSymbols.steeringDefault
            case .writable: AppSymbols.pencil
            case .readOnly: AppSymbols.readOnly
            case .frozen: AppSymbols.steeringFreeze
            }
        }

        var accessibilityKey: String {
            mode?.rawValue ?? Tokens.defaultAccessibilityKey
        }

        func title(manager: LanguageManager) -> String {
            switch self {
            case .defaultMode: AppStrings.ContextGraph.nodeSteeringDefault(manager: manager)
            case .writable: AppStrings.ContextGraph.nodeSteeringWrite(manager: manager)
            case .readOnly: AppStrings.ContextGraph.nodeSteeringRead(manager: manager)
            case .frozen: AppStrings.ContextGraph.nodeSteeringFreeze(manager: manager)
            }
        }
    }

    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let nodeID: String

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var selectedSessionID: UUID? {
        workspaceContext?.selectedSessionID
    }

    private var currentMode: ContextNodeAccessMode? {
        workspaceContext?.steeringScope(for: selectedSessionID).policy(for: nodeID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.ContextGraph.nodeSteeringTitle(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textMuted)

            HStack(spacing: DSSpacing.xs) {
                ForEach(ModeOption.allCases, id: \.accessibilityKey) { option in
                    let isSelected = currentMode == option.mode
                    Button {
                        guard let selectedSessionID else { return }
                        dispatcher?.dispatch(
                            .setContextSteeringPolicy(
                                sessionID: selectedSessionID,
                                nodeID: nodeID,
                                mode: option.mode
                            )
                        )
                    } label: {
                        DSButtonLabel(
                            option.title(manager: languageManager),
                            leadingSymbol: option.symbol
                        )
                    }
                    .buttonStyle(.ds(.pill(
                        tone: option.tone,
                        size: .s,
                        behavior: DSButtonBehavior(isActive: isSelected)
                    )))
                    .disabled(selectedSessionID == nil)
                    .accessibilityIdentifier(
                        AppAccessibilityIDs.Orchestration.contextGraphSteeringModeButton(option.accessibilityKey)
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.contextGraphSteeringSection)
    }
}
