# FeatureChat

Autonomous `@MainActor` conversational widget combining the event-sourced agent timeline, collapsible tool/hook accordions, atomic checkpoint `Undo`, inline `/grill-me` and approval banners, and the multi-modal prompt composer (`/` commands, `@` mentions, attachments, voice dictation). Consumes `ChatSessionStore` via `@Environment` and uses shared `DSBanner` and `Primitives` from `DesignSystem`. Can be hosted as the primary center canvas or inside multi-pane tabs without layout changes.
