---
id: "mod:feature-projects"
entityType: "Module"
title: "Feature Projects"
summary: "Position-independent project catalog and conversation list widget supporting search, pinning, archiving, inline rename, and Scratch-to-Project promotion."
layer: "Features"
status: "active"
updated_at: "2026-11-30"
unit: "FeatureProjects"
execution: "main-actor"
visibility: "package"
constraints: ["package-visibility-only"]
allowed_deps: []
tags: ["project-tree", "session-catalog", "scratch-promotion"]
source_files:
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Conversations/ConversationsListView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Projects/ProjectsFolderTreeView.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/ProjectsCatalogWidget.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Shared/CompactCatalogRows.swift"
  - "Packages/AgenticFactoryKit/Sources/FeatureProjects/Shared/SessionTreeRowView.swift"
test_files: []
relations:
  - type: "USES"
    target: "[[mod-design-system]]"
  - type: "USES"
    target: "[[mod-presentation-state]]"
  - type: "IMPLEMENTS"
    target: "[[con-sidebar-projects-and-conversations]]"
---
# Feature Projects

Position-independent project catalog and conversation list widget supporting search, pinning, archiving, inline rename, and Scratch-to-Project promotion.

## 1. Architectural Role
- Exports ProjectsCatalogWidget with a tab-scoped compact header (search on the left, tab-specific new project/conversation action and sort/archive filter menu on the right) over single-project accordion tree and standalone Scratch/Pinned/Archived conversations.

## 2. Hard Invariants & Boundaries
- Reads `ProjectsStore`, `AppWorkspaceContext`, `WorkbenchEventDispatcher`, and `ModalRouter` via environment injection, uses 10pt card inner padding with neighboring HStack action buttons (avoiding tap/Menu gesture conflicts) and header-aligned hover foreground transitions without background fills, and avoids filesystem I/O or horizontal feature imports.

## 3. State & Data Rules
- Delegates accordion expansion (keeping the active project expanded while browsing others), 3-character search auto-expansion, running-first then recent-first sorting, and archive visibility (`showArchived` defaults to `true`) to `ProjectsStore`, renders the untrusted warning shield as a sibling `HStack` button dispatching `WorkbenchAction.requestProjectTrust` in `CompactProjectRowView` without toggling folder expansion, renders compact `DSActivityRing` strictly on running chat rows (`SessionTreeRowView`), and keeps inline rename focus local to `SessionTreeRowView`.
