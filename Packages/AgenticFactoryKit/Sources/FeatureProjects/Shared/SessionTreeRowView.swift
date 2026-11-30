// ABOUTME: FeatureProjects/Shared/SessionTreeRowView.swift
// ROLE: Компактная однострочная строка разговора без leading-иконки, с белым активным выделением и контекстным меню.
// BOUNDARIES: Pure SwiftUI поверх PresentationState и DesignSystem; без импортов AppKit, Engine* или DSTreeRow.
// CONTEXT: Рендерит кликабельные строки диалогов внутри ProjectsFolderTreeView и ConversationsListView.

package import PresentationState
import DesignSystem
import Domain
import SwiftUI

/// Компактная строка сессии: вложенное выравнивание без иконки, точка непрочитанного, белое выделение активного чата.
struct SessionTreeRowView: View, Equatable {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(WorkbenchEventDispatcher.self) private var dispatcher: WorkbenchEventDispatcher?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    let session: AgentSessionManifest
    let projectName: String?
    let leadingIndent: CGFloat
    let showsLeadingIcon: Bool
    let isSelected: Bool
    let isRunning: Bool

    @State private var isHovered = false
    @State private var isRenaming = false
    @State private var draftTitle = ""
    @FocusState private var isRenameFieldFocused: Bool

    init(
        session: AgentSessionManifest,
        projectName: String? = nil,
        leadingIndent: CGFloat = SidebarRowMetrics.nestedIndent,
        showsLeadingIcon: Bool = false,
        isSelected: Bool = false,
        isRunning: Bool = false
    ) {
        self.session = session
        self.projectName = projectName
        self.leadingIndent = leadingIndent
        self.showsLeadingIcon = showsLeadingIcon
        self.isSelected = isSelected
        self.isRunning = isRunning
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.session == rhs.session &&
            lhs.projectName == rhs.projectName &&
            lhs.leadingIndent == rhs.leadingIndent &&
            lhs.showsLeadingIcon == rhs.showsLeadingIcon &&
            lhs.isSelected == rhs.isSelected &&
            lhs.isRunning == rhs.isRunning
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        HStack(spacing: DSSpacing.xs) {
            if isRenaming {
                renameField
            } else {
                selectionButton
                trailingAccessory
                    .animation(DSAnimation.hover, value: isHovered)
            }
        }
        .padding(.leading, leadingIndent)
        .padding(.trailing, DSSpacing.xs)
        .frame(height: DSControlMetrics.compactHeight)
        .contentShape(.rect(cornerRadius: DSRadius.sm))
        .onHover { hovering in
            withAnimation(DSAnimation.hover) {
                isHovered = hovering
            }
        }
        .contextMenu {
            contextMenuItems
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.sessionRow(session.sessionID))
    }

    private var selectionButton: some View {
        Button {
            if let dispatcher {
                dispatcher.dispatch(.selectSession(session.sessionID))
            } else {
                projectsStore.selectSession(session.sessionID)
            }
            if session.isUnread {
                Task { await projectsStore.markSessionReadIfNeeded(id: session.sessionID) }
            }
        } label: {
            HStack(spacing: DSSpacing.sm) {
                if showsLeadingIcon {
                    Image(systemName: AppSymbols.chatBubble)
                        .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                        .foregroundStyle(isSelected ? theme
                            .tabActiveIcon : (isHovered ? theme.textPrimary : theme.textSecondary))
                }

                if isRunning {
                    DSActivityRing(
                        isActive: true,
                        tone: .accent,
                        size: DSActivityRing.SizeTokens.compact
                    )
                } else if session.isUnread {
                    Circle()
                        .fill(theme.statusInfo)
                        .frame(width: SidebarRowMetrics.unreadDotSize, height: SidebarRowMetrics.unreadDotSize)
                }

                Text(session.title)
                    .font(isSelected ? DSTypography.bodyMedium : DSTypography.body)
                    .foregroundStyle(isSelected || isHovered ? theme.textPrimary : theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
        .help(session.title)
    }

    private var renameField: some View {
        TextField("", text: $draftTitle)
            .textFieldStyle(.plain)
            .font(DSTypography.callout)
            .foregroundStyle(theme.textPrimary)
            .focused($isRenameFieldFocused)
            .padding(.horizontal, DSSpacing.xs)
            .padding(.vertical, DSSpacing.xxs)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .fill(theme.surfaceInput)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                    .stroke(theme.accentPrimary, lineWidth: DSStroke.subtle)
            )
            .onAppear {
                isRenameFieldFocused = true
            }
            .onSubmit {
                commitRename()
            }
            .onExitCommand {
                cancelRename()
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Projects.sessionRenameField(session.sessionID))
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        if isHovered {
            hoverActionButtons
        } else {
            HStack(spacing: DSSpacing.xs) {
                if session.isPinned {
                    Image(systemName: AppSymbols.pinFilled)
                        .font(DSTypography.microBadge)
                        .foregroundStyle(theme.textMuted)
                        .rotationEffect(.degrees(SidebarRowMetrics.pinBadgeAngle))
                }
                Text(relativeTimestampLabel(for: session.updatedAt))
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textMuted)
            }
        }
    }

    private var hoverActionButtons: some View {
        HStack(spacing: DSSpacing.md) {
            Menu {
                contextMenuItems
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.gripDots)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.ds(.bare(
                tone: .neutral,
                size: .m,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Projects.conversationMoreActionsTooltip(manager: languageManager)
                )
            )))

            hoverIconButton(
                systemImage: session.isPinned ? AppSymbols.pinFilled : AppSymbols.pin,
                isActive: session.isPinned,
                tooltip: session.isPinned
                    ? AppStrings.Projects.conversationUnpin(manager: languageManager)
                    : AppStrings.Projects.conversationPin(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Projects.sessionPinButton(session.sessionID)
            ) {
                await projectsStore.setSessionPinned(id: session.sessionID, isPinned: !session.isPinned)
            }

            hoverIconButton(
                systemImage: session.isArchived ? AppSymbols.unarchive : AppSymbols.archive,
                tooltip: session.isArchived
                    ? AppStrings.Projects.conversationUnarchive(manager: languageManager)
                    : AppStrings.Projects.conversationArchive(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Projects.sessionArchiveButton(session.sessionID)
            ) {
                await projectsStore.setSessionArchived(id: session.sessionID, isArchived: !session.isArchived)
            }
        }
    }

    private func hoverIconButton(
        systemImage: String,
        isActive: Bool = false,
        tooltip: String,
        accessibilityID: String,
        action: @escaping @MainActor () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            DSButtonLabel(leadingSymbol: systemImage)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .m,
            behavior: DSButtonBehavior(isActive: isActive, tooltip: tooltip)
        )))
        .accessibilityIdentifier(accessibilityID)
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        Button {
            beginRename()
        } label: {
            Label(AppStrings.Projects.conversationRename(manager: languageManager), systemImage: AppSymbols.pencil)
        }

        Button {
            Task { await projectsStore.setSessionPinned(id: session.sessionID, isPinned: !session.isPinned) }
        } label: {
            Label(
                session.isPinned
                    ? AppStrings.Projects.conversationUnpin(manager: languageManager)
                    : AppStrings.Projects.conversationPin(manager: languageManager),
                systemImage: session.isPinned ? AppSymbols.pinFilled : AppSymbols.pin
            )
        }

        Button {
            Task { await projectsStore.markSessionRead(id: session.sessionID, isUnread: !session.isUnread) }
        } label: {
            Label(
                session.isUnread
                    ? AppStrings.Projects.conversationMarkRead(manager: languageManager)
                    : AppStrings.Projects.conversationMarkUnread(manager: languageManager),
                systemImage: session.isUnread ? AppSymbols.markRead : AppSymbols.markUnread
            )
        }

        Menu {
            Button {
                projectsStore.copyToPasteboard(session.title)
            } label: {
                Text(AppStrings.Projects.conversationCopyName(manager: languageManager))
            }

            Button {
                projectsStore.copyToPasteboard(session.sessionID.uuidString)
            } label: {
                Text(AppStrings.Projects.conversationCopyID(manager: languageManager))
            }

            if let projectName {
                Button {
                    projectsStore.copyToPasteboard(projectName)
                } label: {
                    Text(AppStrings.Projects.conversationCopyProjectName(manager: languageManager))
                }
            }
        } label: {
            Label(AppStrings.Projects.conversationCopyMenu(manager: languageManager), systemImage: AppSymbols.copy)
        }

        if session.projectID == nil, !projectsStore.projects.isEmpty {
            Menu {
                ForEach(projectsStore.projects) { project in
                    Button(project.name) {
                        Task {
                            await projectsStore.promoteScratchToProject(
                                sessionID: session.sessionID,
                                projectID: project.id
                            )
                        }
                    }
                    .accessibilityIdentifier(AppAccessibilityIDs.Projects.promoteProjectOption(project.id))
                }
            } label: {
                Label(
                    AppStrings.Projects.conversationMoveToProject(manager: languageManager),
                    systemImage: AppSymbols.promote
                )
            }
            .accessibilityIdentifier(AppAccessibilityIDs.Projects.sessionMoveToProjectButton(session.sessionID))
        }

        Divider()

        Button {
            Task { await projectsStore.setSessionArchived(id: session.sessionID, isArchived: !session.isArchived) }
        } label: {
            Label(
                session.isArchived
                    ? AppStrings.Projects.conversationUnarchive(manager: languageManager)
                    : AppStrings.Projects.conversationArchive(manager: languageManager),
                systemImage: session.isArchived ? AppSymbols.unarchive : AppSymbols.archive
            )
        }

        Button(role: .destructive) {
            if let dispatcher {
                dispatcher.dispatch(.deleteSession(session.sessionID))
            } else {
                Task { await projectsStore.deleteSession(id: session.sessionID) }
            }
        } label: {
            Label(AppStrings.Projects.conversationDelete(manager: languageManager), systemImage: AppSymbols.trash)
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Projects.sessionDeleteButton(session.sessionID))
    }

    private func beginRename() {
        draftTitle = session.title
        isRenaming = true
    }

    private func commitRename() {
        let candidate = draftTitle
        isRenaming = false
        Task { await projectsStore.renameSession(id: session.sessionID, newTitle: candidate) }
    }

    private func cancelRename() {
        isRenaming = false
        draftTitle = session.title
    }

    private func relativeTimestampLabel(for date: Date) -> String {
        let elapsed = max(0, Int(Date().timeIntervalSince(date)))
        if elapsed < SharedUnitTokens.secondsPerMinute {
            return AppStrings.Projects.timeNow(manager: languageManager)
        }
        if elapsed < SharedUnitTokens.secondsPerHour {
            return "\(elapsed / SharedUnitTokens.secondsPerMinute)m"
        }
        if elapsed < SharedUnitTokens.secondsPerDay {
            return "\(elapsed / SharedUnitTokens.secondsPerHour)h"
        }
        return "\(elapsed / SharedUnitTokens.secondsPerDay)d"
    }
}
