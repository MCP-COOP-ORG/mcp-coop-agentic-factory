// ABOUTME: FeatureProjects/Conversations/ConversationsListView.swift
// ROLE: Компактный список автономных (Scratch) разговоров с группами Pinned, Scratch и Archived.
// BOUNDARIES: Pure SwiftUI поверх PresentationState и DesignSystem; без дублирования проектных чатов и боковых отступов.
// CONTEXT: Отображается во вкладке разговоров ProjectsCatalogWidget, управляя быстрым переключением и группировкой сессий.

package import PresentationState
import DesignSystem
import Domain
import SwiftUI

/// Список автономных разговоров: `Pinned`, `Scratch` и сохраняемый блок `Archived`.
struct ConversationsListView: View {
    @Environment(ProjectsStore.self) private var projectsStore
    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let pinned = projectsStore.pinnedSessions
        let scratch = projectsStore.standaloneUnpinnedSessions
        let archived = projectsStore.archivedSessions
        let showsArchived = !archived.isEmpty && (projectsStore.showArchived || projectsStore.isSearchActive)

        if pinned.isEmpty, scratch.isEmpty, !showsArchived {
            DSEmptyState(
                systemImage: AppSymbols.chatBubble,
                title: AppStrings.Projects.emptyConversations(manager: languageManager),
                accessibilityID: AppAccessibilityIDs.Projects.emptyState
            )
        } else {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                    if !pinned.isEmpty {
                        conversationSection(
                            title: AppStrings.Projects.pinnedSectionTitle(manager: languageManager),
                            sessions: pinned,
                            accessibilityID: AppAccessibilityIDs.Projects.pinnedSection
                        )
                    }

                    if !scratch.isEmpty {
                        conversationSection(
                            title: AppStrings.Projects.scratchSectionTitle(manager: languageManager),
                            sessions: scratch,
                            accessibilityID: AppAccessibilityIDs.Projects.scratchSection
                        )
                    }

                    if showsArchived {
                        ArchivedSessionsDisclosureSection(
                            sessions: archived,
                            projectName: nil,
                            isExpanded: projectsStore.isConversationsArchivedExpanded(),
                            headerLeadingPadding: DSSpacing.xs,
                            rowLeadingIndent: DSSpacing.md,
                            showsLeadingIcon: true,
                            toggleAccessibilityID: nil
                        ) {
                            withAnimation(DSAnimation.panelSpring) {
                                projectsStore.toggleStandaloneArchivedExpansion()
                            }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(AppAccessibilityIDs.Projects.archivedSection)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .animation(DSAnimation.listReorder, value: pinned.map(\.sessionID))
                .animation(DSAnimation.listReorder, value: scratch.map(\.sessionID))
                .animation(DSAnimation.listReorder, value: archived.map(\.sessionID))
                .animation(DSAnimation.panelSpring, value: projectsStore.isStandaloneArchivedExpanded)
            }
            .scrollBounceBehavior(.basedOnSize)
            .compositingGroup()
            .clipShape(Rectangle())
        }
    }

    private func conversationSection(
        title: String,
        sessions: [AgentSessionManifest],
        accessibilityID: String
    ) -> some View {
        let selectedSessionID = workspaceContext?.selectedSessionID ?? projectsStore.selectedSessionID
        let runningSessionIDs = workspaceContext?.runningSessionIDs ?? projectsStore.runningSessionIDs

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(title)
                .font(DSTypography.microBadge)
                .foregroundStyle(theme.textMuted)
                .padding(.horizontal, DSSpacing.xs)
                .padding(.bottom, DSSpacing.xxs)

            ForEach(sessions) { session in
                SessionTreeRowView(
                    session: session,
                    projectName: nil,
                    leadingIndent: DSSpacing.xs,
                    showsLeadingIcon: true,
                    isSelected: selectedSessionID == session.sessionID,
                    isRunning: runningSessionIDs.contains(session.sessionID)
                )
                .equatable()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityID)
    }
}
