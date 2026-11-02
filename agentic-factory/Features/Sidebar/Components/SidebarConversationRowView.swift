//
//  SidebarConversationRowView.swift
//  MCP Coop: Agentic Factory
//  Features/Sidebar/Components
//  Переиспользуемая строка разговора в сайдбаре со строго фиксированной высотой (без скачков при hover), наклоном булавки Pin на 45° как у агентов и единым размером иконок (AC-3, AC-5, AC-6, AC-7 / DRY / SRP / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Строка папки проекта: Features/Sidebar/Components/SidebarProjectRowView.swift
//  - Подгруппа архива: Features/Sidebar/Components/SidebarArchivedGroupView.swift
//  - Стейт-машина сайдбара: Features/Sidebar/ViewModels/SidebarViewModel.swift
//

import SwiftUI

/// Единая строка разговора для секций `Projects`, `Conversations` и подгруппы `Archived (N)` (`AC-3`, `AC-6`, `AC-7`).
struct SidebarConversationRowView: View {
    let item: SidebarConversationItem
    @Bindable var viewModel: SidebarViewModel

    @Environment(\.theme) private var theme
    @State private var isHovered = false
    @FocusState private var isRenameFieldFocused: Bool

    private var itemIDString: String { item.id.uuidString }
    private var isRenaming: Bool { viewModel.renamingSessionID == item.id }
    private var isHighlighted: Bool { isHovered || item.isSelected || isRenaming }

    private var titleForegroundColor: Color {
        if isHighlighted || item.isUnread {
            return theme.textPrimary
        }
        return item.isArchived ? theme.textMuted : theme.textSecondary
    }

    var body: some View {
        HStack(spacing: theme.dimensions.sidebar.rowTrailingAccessorySpacing) {
            if isRenaming {
                TextField(item.title, text: $viewModel.renameDraftText)
                    .textFieldStyle(.plain)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.textPrimary)
                    .focused($isRenameFieldFocused)
                    .onSubmit(viewModel.commitRenameConversation)
                    .onExitCommand(perform: viewModel.cancelRenameConversation)
                    .accessibilityIdentifier(AppAccessibilityIDs.sidebarConversationRenameField(id: itemIDString))
                    .onAppear { isRenameFieldFocused = true }
            } else {
                Button {
                    viewModel.selectConversation(id: item.id)
                } label: {
                    HStack(spacing: theme.dimensions.sidebarRowIconTextSpacing) {
                        if item.isUnread {
                            Circle()
                                .fill(theme.statusInfo)
                                .frame(
                                    width: theme.dimensions.sidebar.unreadIndicatorDotSize,
                                    height: theme.dimensions.sidebar.unreadIndicatorDotSize
                                )
                        }

                        AppTruncatedTextView(
                            item.title,
                            font: theme.typography.body,
                            foregroundStyle: titleForegroundColor,
                            truncationMode: .tail,
                            tooltipText: item.title
                        )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AppAccessibilityIDs.sidebarConversationRow(id: itemIDString))

                trailingStatusOrActions
            }
        }
        .frame(height: theme.dimensions.sidebar.rowContentHeight)
        .padding(.horizontal, theme.dimensions.sidebarRowInnerHorizontalPadding)
        .padding(.vertical, theme.dimensions.sidebarRowVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: theme.dimensions.buttonCornerRadius, style: .continuous)
                .fill(isHighlighted ? theme.surfaceHover : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu { conversationMenuContent }
    }

    // MARK: - Правая часть строки: время и наклонённый Pin (45°) в покое или 3 кнопки при ховере (AC-6)

    @ViewBuilder
    private var trailingStatusOrActions: some View {
        if isHovered {
            HStack(spacing: theme.dimensions.iconGroupSpacing) {
                AppIconMenu(
                    systemImage: AppSymbols.moreActions,
                    tooltip: AppStrings.sidebarConversationMoreActionsTooltip,
                    controlSize: .regular,
                    imageScale: .medium
                ) {
                    conversationMenuContent
                }
                .accessibilityIdentifier(AppAccessibilityIDs.sidebarConversationMoreButton(id: itemIDString))

                AppIconButton(
                    systemImage: item.isPinned ? AppSymbols.tilePinFilled : AppSymbols.tilePinOutline,
                    tooltip: item.isPinned ? AppStrings.sidebarConversationUnpin : AppStrings.sidebarConversationPin,
                    controlSize: .regular,
                    imageScale: .medium,
                    symbolRotationDegrees: item.isPinned
                        ? AppAnimations.tilePinnedTiltDegrees
                        : AppAnimations.tileUnpinnedTiltDegrees
                ) {
                    viewModel.togglePinConversation(id: item.id)
                }
                .accessibilityIdentifier(AppAccessibilityIDs.sidebarConversationPinButton(id: itemIDString))

                AppIconButton(
                    systemImage: item.isArchived ? AppSymbols.unarchive : AppSymbols.archive,
                    tooltip: item.isArchived ? AppStrings.sidebarConversationUnarchive : AppStrings.sidebarConversationArchive,
                    controlSize: .regular,
                    imageScale: .medium
                ) {
                    viewModel.toggleArchiveConversation(id: item.id)
                }
                .accessibilityIdentifier(AppAccessibilityIDs.sidebarConversationArchiveButton(id: itemIDString))
            }
            .frame(height: theme.dimensions.sidebar.rowContentHeight, alignment: .center)
        } else {
            HStack(spacing: theme.dimensions.iconGroupSpacing) {
                if item.isPinned {
                    Image(systemName: AppSymbols.tilePinFilled)
                        .font(theme.typography.body)
                        .imageScale(.medium)
                        .foregroundStyle(theme.textSecondary.opacity(AppAnimations.tilePinPinnedGrayOpacity))
                        .rotationEffect(.degrees(AppAnimations.tilePinnedTiltDegrees))
                        .frame(
                            width: theme.dimensions.sidebar.iconSlotSize,
                            height: theme.dimensions.sidebar.iconSlotSize,
                            alignment: .center
                        )
                }

                Text(item.relativeTimeText)
                    .font(theme.typography.sidebarRelativeTime)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(height: theme.dimensions.sidebar.rowContentHeight, alignment: .center)
            }
            .frame(height: theme.dimensions.sidebar.rowContentHeight, alignment: .center)
        }
    }

    // MARK: - Общее меню действий разговора (••• и ПКМ — AC-7, 100% DRY)

    @ViewBuilder
    private var conversationMenuContent: some View {
        Button {
            viewModel.beginRenamingConversation(item)
        } label: {
            Label(AppStrings.sidebarConversationRename, systemImage: AppSymbols.rename)
        }

        Button {
            viewModel.togglePinConversation(id: item.id)
        } label: {
            Label(
                item.isPinned ? AppStrings.sidebarConversationUnpin : AppStrings.sidebarConversationPin,
                systemImage: item.isPinned ? AppSymbols.tilePinFilled : AppSymbols.tilePinOutline
            )
        }
        .keyboardShortcut(AppShortcuts.pinConversationKey, modifiers: [.command, .option])

        Button {
            viewModel.toggleUnreadConversation(id: item.id)
        } label: {
            Label(
                item.isUnread ? AppStrings.sidebarConversationMarkRead : AppStrings.sidebarConversationMarkUnread,
                systemImage: item.isUnread ? AppSymbols.markRead : AppSymbols.markUnread
            )
        }

        Divider()

        Menu {
            Button(AppStrings.sidebarConversationCopyName) { viewModel.copyConversationName(item) }
            Button(AppStrings.sidebarConversationCopyID) { viewModel.copyConversationID(item) }
            if item.projectName != nil {
                Button(AppStrings.sidebarConversationCopyProjectName) { viewModel.copyConversationProjectName(item) }
            }
        } label: {
            Label(AppStrings.sidebarConversationCopyMenu, systemImage: AppSymbols.copy)
        }

        if item.isScratch, !viewModel.projects.isEmpty {
            Menu {
                ForEach(viewModel.projects) { project in
                    Button(project.name) {
                        viewModel.moveConversationToProject(conversationID: item.id, project: project)
                    }
                }
            } label: {
                Label(AppStrings.sidebarConversationMoveToProjectMenu, systemImage: AppSymbols.moveToProject)
            }
        }

        Divider()

        Button {
            viewModel.toggleArchiveConversation(id: item.id)
        } label: {
            Label(
                item.isArchived ? AppStrings.sidebarConversationUnarchive : AppStrings.sidebarConversationArchive,
                systemImage: item.isArchived ? AppSymbols.unarchive : AppSymbols.archive
            )
        }
        .keyboardShortcut(AppShortcuts.archiveConversationKey, modifiers: [.command, .option])

        Button(role: .destructive) {
            viewModel.deleteConversation(id: item.id)
        } label: {
            Label(AppStrings.sidebarConversationDelete, systemImage: AppSymbols.delete)
        }
    }
}
