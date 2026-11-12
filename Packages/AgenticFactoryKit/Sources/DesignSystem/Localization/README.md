# DesignSystem / Localization

Houses `LanguageManager`, typed string namespaces (`AppStrings`), domain-error message mappers, and live BCP-47 locale bundle switching (`System`, `English`, `Russian`) without app restarts. Resolves localized `.lproj` bundles directly from `DesignSystem`'s `Bundle.module`. Guarantee 100% English and Russian key parity for every user-facing string added here.
