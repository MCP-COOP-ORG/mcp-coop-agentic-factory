// ABOUTME: FeatureProjects/Conversations/ConversationsListView.swift
// ROLE: Standalone conversations list with Pinned, Scratch, and collapsible Archived sections.
// BOUNDARIES: Pure SwiftUI view with local search filtering; delegates all mutations to ProjectsStore.
// CONTEXT: Модуль FeatureProjects (Conversations) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

struct ConversationsListView: View {

    let searchQuery: String

    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var isArchivedExpanded = false

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var matchingSessions: [AgentSessionManifest] {
        projectsStore.sortedSessions(matching: searchQuery)
    }

    private var pinnedSessions: [AgentSessionManifest] {
        matchingSessions.filter { !$0.isArchived && $0.isPinned }
    }

    private var scratchSessions: [AgentSessionManifest] {
        matchingSessions.filter { !$0.isArchived && !$0.isPinned && $0.projectID == nil }
    }

    private var archivedSessions: [AgentSessionManifest] {
        matchingSessions.filter(\.isArchived)
    }

    var body: some View {
        let pinned = pinnedSessions
        let scratch = scratchSessions
        let archived = archivedSessions

        if pinned.isEmpty && scratch.isEmpty && archived.isEmpty {
            emptyStateView
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DSSpacing.md) {
                    if !pinned.isEmpty {
                        sectionHeader(
                            title: AppStrings.Projects.pinnedSectionTitle(manager: languageManager),
                            accessibilityID: AppAccessibilityIDs.Projects.pinnedSection
                        )
                        ForEach(pinned) { session in
                            SessionTreeRowView(
                                manifest: session,
                                indentLevel: 0,
                                showPromoteAction: session.projectID == nil
                            )
                        }
                    }

                    if !scratch.isEmpty {
                        sectionHeader(
                            title: AppStrings.Projects.scratchSectionTitle(manager: languageManager),
                            accessibilityID: AppAccessibilityIDs.Projects.scratchSection
                        )
                        ForEach(scratch) { session in
                            SessionTreeRowView(
                                manifest: session,
                                indentLevel: 0,
                                showPromoteAction: true
                            )
                        }
                    }

                    if !archived.isEmpty {
                        archivedSection(sessions: archived)
                    }
                }
                .padding(.horizontal, DSSpacing.xs)
                .padding(.vertical, DSSpacing.sm)
            }
        }
    }

    private var emptyStateView: some View {
        DSEmptyState(
            systemImage: AppSymbols.chatBubble,
            title: AppStrings.Projects.emptyConversations(manager: languageManager),
            actionTitle: AppStrings.Projects.newConversationTitle(manager: languageManager),
            onAction: {
                Task { _ = await projectsStore.createScratchSession() }
            },
            accessibilityID: AppAccessibilityIDs.Projects.emptyState
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sectionHeader(title: String, accessibilityID: String) -> some View {
        Text(title)
            .font(DSTypography.captionMedium)
            .foregroundStyle(theme.textMuted)
            .padding(.horizontal, DSSpacing.sm)
            .optionalAccessibilityIdentifier(accessibilityID)
    }

    @ViewBuilder
    private func archivedSection(sessions: [AgentSessionManifest]) -> some View {
        DSTreeRow(
            title: AppStrings.Projects.archivedFolderTitle(manager: languageManager),
            systemImage: AppSymbols.archive,
            indentLevel: 0,
            isExpandable: true,
            isExpanded: isArchivedExpanded,
            badgeText: "\(sessions.count)",
            tone: .neutral,
            accessibilityID: AppAccessibilityIDs.Projects.archivedSection,
            onToggleExpand: {
                isArchivedExpanded.toggle()
            },
            onSelect: {
                isArchivedExpanded.toggle()
            }
        )

        if isArchivedExpanded {
            ForEach(sessions) { session in
                SessionTreeRowView(
                    manifest: session,
                    indentLevel: 1,
                    showPromoteAction: session.projectID == nil
                )
            }
        }
    }
}
