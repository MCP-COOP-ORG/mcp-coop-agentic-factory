# CommonFoundation / Formatting

Houses pure, locale-explicit formatters for byte counts, token metrics, monotonic durations, and ISO-8601 or relative timestamps. All formatters are `Sendable` value types safe to invoke from any background thread without touching `@MainActor`. UI-facing localized copy belongs in `DesignSystem/Localization` instead.
