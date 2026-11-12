# DesignSystem / Accessibility

Defines stable hierarchical `AppAccessibilityIDs`, centralized keyboard shortcuts (`AppShortcuts`), and strongly typed macOS responder-chain `@Entry` `FocusedValues`. Sharing this registry between `Feature*` views and `UITests` ensures locale-independent UI test selectors and conflict-free menu bar shortcuts. Never hardcode raw accessibility identifier strings inside feature views.
