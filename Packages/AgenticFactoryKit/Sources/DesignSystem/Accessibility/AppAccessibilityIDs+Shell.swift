// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+Shell.swift
// ROLE: Канонические accessibility-идентификаторы кнопок шапки и вкладок всех четырёх слотов WorkbenchShell.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, DesignSystem/Accessibility и Shell)

import Foundation

package extension AppAccessibilityIDs {
    /// Идентификаторы управляющих элементов и вкладок каркаса `WorkbenchShell`.
    enum Shell {
        private enum Tokens {
            static let scope = "shell"
            static let workbenchRoot = "workbenchRoot"
            static let toggleLeftSidebar = "toggleLeftSidebar"
            static let swapSidebarsLeading = "swapSidebarsLeading"
            static let search = "search"
            static let settings = "settings"
            static let swapSidebarsTrailing = "swapSidebarsTrailing"
            static let toggleRightSidebar = "toggleRightSidebar"

            static let leadingSidebarTab = "leadingSidebar.tab"
            static let trailingSidebarTab = "trailingSidebar.tab"
            static let centerMainTab = "centerMain.tab"
            static let centerBottomTab = "centerBottom.tab"
        }

        package static let workbenchRoot = scopedID(Tokens.scope, Tokens.workbenchRoot)
        static let toggleLeftSidebar = scopedID(Tokens.scope, Tokens.toggleLeftSidebar)
        static let swapSidebarsLeading = scopedID(Tokens.scope, Tokens.swapSidebarsLeading)
        static let search = scopedID(Tokens.scope, Tokens.search)
        static let settings = scopedID(Tokens.scope, Tokens.settings)
        static let swapSidebarsTrailing = scopedID(Tokens.scope, Tokens.swapSidebarsTrailing)
        static let toggleRightSidebar = scopedID(Tokens.scope, Tokens.toggleRightSidebar)

        static func leadingSidebarTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.leadingSidebarTab, item: rawSlug)
        }

        static func trailingSidebarTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.trailingSidebarTab, item: rawSlug)
        }

        static func centerMainTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.centerMainTab, item: rawSlug)
        }

        static func centerBottomTab(_ rawSlug: String) -> String {
            scopedID(Tokens.scope, Tokens.centerBottomTab, item: rawSlug)
        }
    }
}
