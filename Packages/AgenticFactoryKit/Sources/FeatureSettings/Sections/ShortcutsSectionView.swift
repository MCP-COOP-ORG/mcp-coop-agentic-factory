// ABOUTME: FeatureSettings/Sections/ShortcutsSectionView.swift
// ROLE: Раздел настроек «Команды» (Shortcuts) для поиска, просмотра, записи, удаления и сброса глобальных горячих клавиш.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без AppKit и Engine*.
// CONTEXT: Интегрируется в SettingsModalWidget для централизованного управления сочетаниями клавиш приложения.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Идентификатор активной ячейки записи сочетания клавиш в разделе Shortcuts.
private enum ShortcutRecordingTarget: Equatable {
    case replace(command: AppShortcutCommandID, index: Int)
    case add(command: AppShortcutCommandID)
}

/// Действия строки команды шортката, обрабатываемые централизованно в `ShortcutsSectionView`.
private enum ShortcutRowAction {
    case validationFailed(KeyboardShortcutValidationIssue)
    case replace(index: Int, chord: KeyboardShortcutChord)
    case add(chord: KeyboardShortcutChord)
    case remove(index: Int)
    case reset
}

/// Раздел «Команды» (Shortcuts): поиск, группировка по категориям, рекордер сочетаний и индикация конфликтов.
struct ShortcutsSectionView: View {
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var searchQuery = ""
    @State private var recordingTarget: ShortcutRecordingTarget?
    @State private var validationIssue: KeyboardShortcutValidationIssue?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var configuration: KeyboardShortcutConfiguration {
        settingsStore.keyboardShortcuts
    }

    private var filteredCategories: [(category: AppShortcutCategory, commands: [AppShortcutCommandID])] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return AppShortcutCategory.allCases.compactMap { category in
            let commands = AppShortcutCommandID.allCases.filter { command in
                guard command.category == category else { return false }
                guard !query.isEmpty else { return true }
                return matchesSearch(command, query: query)
            }
            return commands.isEmpty ? nil : (category, commands)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerRow

            DSTextField(
                placeholder: AppStrings.Settings.shortcutsSearchPlaceholder(manager: languageManager),
                text: $searchQuery,
                isSearch: true,
                clearTooltip: AppStrings.DesignSystem.clearInputTooltip(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Settings.shortcutsSearchField
            )

            if let validationIssue {
                DSBanner(
                    tone: .warning,
                    leadingSymbol: AppSymbols.statusWarning,
                    title: AppStrings.Settings.shortcutsTabTitle(manager: languageManager),
                    message: AppStrings.Settings.shortcutsValidationMessage(
                        for: validationIssue,
                        manager: languageManager
                    ),
                    onDismiss: {
                        self.validationIssue = nil
                    }
                )
            }

            if filteredCategories.isEmpty {
                DSSurfaceCard(padding: DSSpacing.md) {
                    DSEmptyState(
                        systemImage: AppSymbols.keyboard,
                        title: AppStrings.Settings.shortcutsEmptySearchTitle(manager: languageManager),
                        subtitle: AppStrings.Settings.shortcutsEmptySearchSubtitle(manager: languageManager)
                    )
                }
            } else {
                ForEach(filteredCategories, id: \.category) { section in
                    categorySection(section.category, commands: section.commands)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if recordingTarget != nil {
                recordingTarget = nil
            }
        }
        .onChange(of: searchQuery) { _, _ in
            recordingTarget = nil
        }
        .onDisappear {
            recordingTarget = nil
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.shortcutsTabTitle(manager: languageManager),
                subtitle: AppStrings.Settings.shortcutsSubtitle(manager: languageManager)
            )

            if configuration.hasAnyOverrides {
                Button {
                    recordingTarget = nil
                    validationIssue = nil
                    Task { await settingsStore.resetAllKeyboardShortcuts() }
                } label: {
                    Label(
                        AppStrings.Settings.shortcutsResetAllButton(manager: languageManager),
                        systemImage: AppSymbols.resetOverride
                    )
                }
                .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
                .accessibilityIdentifier(AppAccessibilityIDs.Settings.shortcutsResetAllButton)
            }
        }
    }

    private func categorySection(
        _ category: AppShortcutCategory,
        commands: [AppShortcutCommandID]
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.shortcutCategoryTitle(category, manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)

            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(Array(commands.enumerated()), id: \.element.id) { index, command in
                        if index > 0 {
                            DSDivider()
                        }
                        shortcutRow(for: command)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func shortcutRow(for command: AppShortcutCommandID) -> some View {
        ShortcutCommandRowView(
            command: command,
            configuration: configuration,
            recordingTarget: $recordingTarget
        ) { action in
            handleRowAction(action, for: command)
        }
    }

    private func handleRowAction(_ action: ShortcutRowAction, for command: AppShortcutCommandID) {
        switch action {
        case let .validationFailed(issue):
            validationIssue = issue
        case let .replace(index, chord):
            commitUpdate { await settingsStore.replaceKeyboardShortcut(at: index, with: chord, for: command) }
        case let .add(chord):
            commitUpdate { await settingsStore.addKeyboardShortcut(chord, for: command) }
        case let .remove(index):
            commitUpdate { await settingsStore.removeKeyboardShortcut(at: index, for: command) }
        case .reset:
            commitUpdate { await settingsStore.resetKeyboardShortcut(for: command) }
        }
    }

    private func commitUpdate(_ action: @escaping @MainActor () async -> Void) {
        validationIssue = nil
        recordingTarget = nil
        Task { await action() }
    }

    private func matchesSearch(_ command: AppShortcutCommandID, query: String) -> Bool {
        let title = AppStrings.Settings.shortcutCommandTitle(command, manager: languageManager).lowercased()
        if title.contains(query) {
            return true
        }
        return configuration.chords(for: command).contains { chord in
            chord.formattedDisplay.lowercased().contains(query)
                || chord.compactSearchToken.lowercased().contains(query)
                || chord.key.contains(query)
        }
    }
}

// MARK: - Строка одной команды

private struct ShortcutCommandRowView: View {
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let command: AppShortcutCommandID
    let configuration: KeyboardShortcutConfiguration
    @Binding var recordingTarget: ShortcutRecordingTarget?
    let onAction: (ShortcutRowAction) -> Void

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var chords: [KeyboardShortcutChord] {
        configuration.chords(for: command)
    }

    private var isAdding: Bool {
        recordingTarget == .add(command: command)
    }

    private var conflictCommandTitle: String? {
        for chord in chords {
            if let other = configuration.conflictingCommands(for: chord, excluding: command).first {
                return AppStrings.Settings.shortcutCommandTitle(other, manager: languageManager)
            }
        }
        return nil
    }

    var body: some View {
        SettingsCompactRow(
            title: AppStrings.Settings.shortcutCommandTitle(command, manager: languageManager)
        ) {
            HStack(alignment: .center, spacing: DSSpacing.sm) {
                if let conflictCommandTitle {
                    DSBadge(
                        text: AppStrings.Settings.shortcutsConflictBadge(
                            conflictCommandTitle,
                            manager: languageManager
                        ),
                        tone: .warning
                    )
                }

                chordsStack
                rowUtilityActions
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.shortcutRow(command))
    }

    private var chordsStack: some View {
        VStack(alignment: .trailing, spacing: DSSpacing.xs) {
            ForEach(Array(chords.enumerated()), id: \.offset) { index, chord in
                chordRow(index: index, chord: chord)
            }

            if isAdding || chords.isEmpty {
                addChordRecorder
            }
        }
    }

    private func chordRow(index: Int, chord: KeyboardShortcutChord) -> some View {
        HStack(spacing: DSSpacing.xs) {
            DSKeyboardShortcutRecorder(
                chord: chord,
                isRecording: recordingTarget == .replace(command: command, index: index),
                labels: DSKeyboardShortcutRecorderLabels(
                    recordingPlaceholder: AppStrings.Settings.shortcutsRecordingPlaceholder(manager: languageManager),
                    cancelTooltip: AppStrings.Settings.shortcutsCancelRecordingTooltip(manager: languageManager),
                    accessibilityID: AppAccessibilityIDs.Settings.shortcutRecorder(command, index: index)
                ),
                handlers: DSKeyboardShortcutRecorderHandlers(
                    onBeginRecording: { recordingTarget = .replace(command: command, index: index) },
                    onCapture: { onAction(.replace(index: index, chord: $0)) },
                    onValidationIssue: { onAction(.validationFailed($0)) },
                    onCancel: { recordingTarget = nil }
                )
            )

            Button {
                onAction(.remove(index: index))
            } label: {
                Image(systemName: AppSymbols.trash)
            }
            .buttonStyle(.ds(.bare(tone: .danger, size: .s)))
            .help(AppStrings.Settings.shortcutsRemoveTooltip(manager: languageManager))
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.shortcutDeleteButton(command, index: index))
        }
    }

    private var addChordRecorder: some View {
        DSKeyboardShortcutRecorder(
            chord: nil,
            isRecording: isAdding,
            labels: DSKeyboardShortcutRecorderLabels(
                recordingPlaceholder: isAdding
                    ? AppStrings.Settings.shortcutsRecordingPlaceholder(manager: languageManager)
                    : AppStrings.Settings.shortcutsUnassignedPlaceholder(manager: languageManager),
                cancelTooltip: AppStrings.Settings.shortcutsCancelRecordingTooltip(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Settings.shortcutRecorder(command, index: chords.count)
            ),
            handlers: DSKeyboardShortcutRecorderHandlers(
                onBeginRecording: { recordingTarget = .add(command: command) },
                onCapture: { onAction(.add(chord: $0)) },
                onValidationIssue: { onAction(.validationFailed($0)) },
                onCancel: { recordingTarget = nil }
            )
        )
    }

    private var rowUtilityActions: some View {
        HStack(spacing: DSSpacing.xxs) {
            if !chords.isEmpty,
               !isAdding,
               chords.count < KeyboardShortcutConfiguration.maxChordsPerCommand {
                Button {
                    recordingTarget = .add(command: command)
                } label: {
                    Image(systemName: AppSymbols.plus)
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                .help(AppStrings.Settings.shortcutsAddTooltip(manager: languageManager))
                .accessibilityIdentifier(AppAccessibilityIDs.Settings.shortcutAddButton(command))
            }

            if configuration.isCustomized(command) {
                Button {
                    onAction(.reset)
                } label: {
                    Image(systemName: AppSymbols.resetOverride)
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
                .help(AppStrings.Settings.shortcutsResetCommandTooltip(manager: languageManager))
                .accessibilityIdentifier(AppAccessibilityIDs.Settings.shortcutResetButton(command))
            }
        }
    }
}
