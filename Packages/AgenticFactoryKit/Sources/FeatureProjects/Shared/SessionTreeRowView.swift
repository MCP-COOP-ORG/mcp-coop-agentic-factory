// ABOUTME: FeatureProjects/Shared/SessionTreeRowView.swift
// ROLE: Reusable session row with inline rename, pin, archive, read state, and project promotion.
// BOUNDARIES: Pure SwiftUI row over DSTreeRow; delegates all mutations to ProjectsStore.
// CONTEXT: spec/swift6-modular-architecture-sdd.md

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct SessionTreeRowView: View {
    private enum Symbols {
        static let archive = "archivebox"
        static let unarchive = "tray.and.arrow.up"
        static let pencil = "pencil"
        static let trash = "trash"
        static let promote = "folder.badge.plus"
        static let markRead = "envelope.open"
        static let markUnread = "envelope.badge"
    }

    private enum Constants {
        static let justNowThresholdSeconds: TimeInterval = 60
    }

    let manifest: AgentSessionManifest
    let indentLevel: Int
    let showPromoteAction: Bool

    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var isRenaming = false
    @State private var draftTitle = ""
    @State private var isPromotePopoverPresented = false

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var isSelected: Bool {
        projectsStore.selectedSessionID == manifest.sessionID
    }

    var body: some View {
        if isRenaming {
            renameRow
        } else {
            displayRow
        }
    }

    private var renameRow: some View {
        HStack(spacing: DSSpacing.xs) {
            DSTextField(
                placeholder: AppStrings.Projects.conversationRename(manager: languageManager),
                text: $draftTitle,
                accessibilityID: AppAccessibilityIDs.Projects.sessionRenameField(manifest.sessionID),
                onSubmit: {
                    commitRename()
                }
            )
            DSIconButton(
                systemImage: AppSymbols.close,
                tooltip: AppStrings.Projects.searchClearTooltip(manager: languageManager),
                variant: .ghost,
                size: .compact
            ) {
                isRenaming = false
            }
        }
        .padding(.leading, CGFloat(indentLevel) * DSControlMetrics.treeIndentStep + DSSpacing.sm)
        .padding(.trailing, DSSpacing.xs)
        .padding(.vertical, DSSpacing.xxs)
    }

    private var displayRow: some View {
        DSTreeRow(
            title: manifest.title,
            subtitle: formattedTimestamp(manifest.updatedAt),
            systemImage: manifest.isPinned ? AppSymbols.pinFilled : AppSymbols.chatBubble,
            indentLevel: indentLevel,
            isSelected: isSelected,
            badgeText: manifest.isUnread ? AppStrings.Projects.unreadBadge(manager: languageManager) : nil,
            tone: manifest.isUnread ? .accent : .neutral,
            accessibilityID: AppAccessibilityIDs.Projects.sessionRow(manifest.sessionID),
            onSelect: {
                projectsStore.selectSession(manifest.sessionID)
                if manifest.isUnread {
                    Task { await projectsStore.markSessionRead(id: manifest.sessionID, isUnread: false) }
                }
            }
        ) {
            HStack(spacing: DSSpacing.xxs) {
                DSIconButton(
                    systemImage: manifest.isPinned ? AppSymbols.pinFilled : AppSymbols.pin,
                    tooltip: manifest.isPinned
                        ? AppStrings.Projects.conversationUnpin(manager: languageManager)
                        : AppStrings.Projects.conversationPin(manager: languageManager),
                    variant: .ghost,
                    size: .compact,
                    isActive: manifest.isPinned,
                    accessibilityID: AppAccessibilityIDs.Projects.sessionPinButton(manifest.sessionID)
                ) {
                    Task {
                        await projectsStore.setSessionPinned(
                            id: manifest.sessionID,
                            isPinned: !manifest.isPinned
                        )
                    }
                }

                if showPromoteAction && !projectsStore.projects.isEmpty {
                    DSIconButton(
                        systemImage: Symbols.promote,
                        tooltip: AppStrings.Projects.conversationMoveToProject(manager: languageManager),
                        variant: .ghost,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Projects.sessionMoveToProjectButton(manifest.sessionID)
                    ) {
                        isPromotePopoverPresented = true
                    }
                    .popover(isPresented: $isPromotePopoverPresented, arrowEdge: .trailing) {
                        promotePopoverContent
                    }
                }
            }
        }
        .contextMenu {
            sessionContextMenu
        }
    }

    private var promotePopoverContent: some View {
        DSPopoverContainer {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(AppStrings.Projects.conversationMoveToProject(manager: languageManager))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, DSSpacing.xs)

                ForEach(projectsStore.projects) { project in
                    DSPopoverOptionRow(
                        title: project.name,
                        subtitle: project.rootDirectoryPath,
                        systemImage: AppSymbols.folder,
                        accessibilityID: AppAccessibilityIDs.Projects.promoteProjectOption(project.id)
                    ) {
                        isPromotePopoverPresented = false
                        Task {
                            await projectsStore.promoteScratchToProject(
                                sessionID: manifest.sessionID,
                                projectID: project.id
                            )
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var sessionContextMenu: some View {
        Button {
            draftTitle = manifest.title
            isRenaming = true
        } label: {
            Label(
                AppStrings.Projects.conversationRename(manager: languageManager),
                systemImage: Symbols.pencil
            )
        }

        Button {
            Task {
                await projectsStore.setSessionPinned(
                    id: manifest.sessionID,
                    isPinned: !manifest.isPinned
                )
            }
        } label: {
            Label(
                manifest.isPinned
                    ? AppStrings.Projects.conversationUnpin(manager: languageManager)
                    : AppStrings.Projects.conversationPin(manager: languageManager),
                systemImage: manifest.isPinned ? AppSymbols.pinFilled : AppSymbols.pin
            )
        }

        Button {
            Task {
                await projectsStore.markSessionRead(
                    id: manifest.sessionID,
                    isUnread: !manifest.isUnread
                )
            }
        } label: {
            Label(
                manifest.isUnread
                    ? AppStrings.Projects.conversationMarkRead(manager: languageManager)
                    : AppStrings.Projects.conversationMarkUnread(manager: languageManager),
                systemImage: manifest.isUnread ? Symbols.markRead : Symbols.markUnread
            )
        }

        Button {
            Task {
                await projectsStore.setSessionArchived(
                    id: manifest.sessionID,
                    isArchived: !manifest.isArchived
                )
            }
        } label: {
            Label(
                manifest.isArchived
                    ? AppStrings.Projects.conversationUnarchive(manager: languageManager)
                    : AppStrings.Projects.conversationArchive(manager: languageManager),
                systemImage: manifest.isArchived ? Symbols.unarchive : Symbols.archive
            )
        }

        Divider()

        Button(role: .destructive) {
            Task { await projectsStore.deleteSession(id: manifest.sessionID) }
        } label: {
            Label(
                AppStrings.Projects.conversationDelete(manager: languageManager),
                systemImage: Symbols.trash
            )
        }
    }

    private func commitRename() {
        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        isRenaming = false
        guard !trimmed.isEmpty, trimmed != manifest.title else { return }
        Task {
            await projectsStore.renameSession(id: manifest.sessionID, newTitle: trimmed)
        }
    }

    private func formattedTimestamp(_ date: Date) -> String {
        if abs(Date().timeIntervalSince(date)) < Constants.justNowThresholdSeconds {
            return AppStrings.Projects.timeNow(manager: languageManager)
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.locale = languageManager.activeLocale
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#Preview("Session Row") {
    let store = ProjectsStore.previewMock()
    VStack(spacing: DSSpacing.xs) {
        if let first = store.sessions.first {
            SessionTreeRowView(manifest: first, indentLevel: 0, showPromoteAction: true)
        }
    }
    .environment(store)
    .environment(LanguageManager.shared)
    .padding()
    .frame(width: 280)
}
