// ABOUTME: DesignSystem/Tokens/ThemePalette.swift
// ROLE: Семантическая палитра темы (24 цветовых слота), система тонов DSTone, мапперы Domain и ключи Environment.
// BOUNDARIES: Запрещены экзистенциалы any ThemePalette и хардкод цветов во View; зависит только от Domain и SwiftUI.
// CONTEXT: Базовая модель темы в DesignSystem, передаваемая через EnvironmentValues.theme во все экраны и компоненты.

package import Domain
package import SwiftUI

/// Имена векторных SVG-паттернов фона в `DesignSystemAssets.xcassets` (`Bundle.module`).
package enum AppBackgroundAssetTokens {
    package static let lightPatternName = "MathBackgroundPatternLight"
    package static let darkPatternName = "MathBackgroundPatternDark"
    package static let chatWelcomeLogoName = "ChatWelcomeLogo"
}

/// Семантический тон компонента дизайн-системы, транслируемый в цвета текущей `ThemePalette`.
package nonisolated enum DSTone: String, CaseIterable, Sendable {
    case neutral
    case accent
    case success
    case info
    case warning
    case danger
    case violet
    case teal

    /// Единый канонический тон когнитивной роли модели (`Thinking` / `Decision` / `Execution`).
    package static func cognitiveNodeTone(for kind: AgentModelModuleKind) -> DSTone {
        switch kind {
        case .thinking: .violet
        case .decision: .accent
        case .execution: .teal
        }
    }
}

/// Полная семантическая палитра темы окна `MCP COOP` (`22` цветовых слота + метаданные).
package struct ThemePalette: Sendable, Equatable {
    private enum DefaultTokens {
        static let shadowHex: UInt32 = 0x000000
        static let tabActiveIconHex: UInt32 = 0x0A84FF
        static let avatarMonogramLength = 2
        static let roleHashMultiplier = 31
        static let subAgentRoleTones: [DSTone] = [.violet, .teal, .info, .warning, .success]
    }

    package let id: String
    package let colorScheme: ColorScheme
    package let backgroundPatternAssetName: String

    // Поверхности (6)
    package let surfaceWindow: Color
    package let surfaceContent: Color
    package let surfaceElevated: Color
    package let surfaceInput: Color
    package let surfaceHover: Color
    package let surfaceSelected: Color

    // Текст (4)
    package let textPrimary: Color
    package let textSecondary: Color
    package let textMuted: Color
    package let textOnAccent: Color

    // Контуры и тень (6)
    package let borderStrong: Color
    package let borderSubtle: Color
    package let borderHover: Color
    package let divider: Color
    package let cardShadowColor: Color
    package let modalBackdrop: Color

    // Акценты и статусы (7)
    package let accentPrimary: Color
    package let accentViolet: Color
    package let accentTeal: Color
    package let statusSuccess: Color
    package let statusInfo: Color
    package let statusWarning: Color
    package let statusError: Color
    package let tabActiveIcon: Color

    package init(
        id: String,
        colorScheme: ColorScheme,
        backgroundPatternAssetName: String,
        surfaceWindow: Color,
        surfaceContent: Color,
        surfaceElevated: Color,
        surfaceInput: Color,
        surfaceHover: Color,
        surfaceSelected: Color,
        textPrimary: Color,
        textSecondary: Color,
        textMuted: Color,
        textOnAccent: Color,
        borderStrong: Color,
        borderSubtle: Color,
        borderHover: Color,
        divider: Color,
        cardShadowColor: Color = Color(hex: DefaultTokens.shadowHex),
        modalBackdrop: Color = Color(hex: DefaultTokens.shadowHex, opacity: DSOpacity.modalBackdrop),
        accentPrimary: Color,
        accentViolet: Color,
        accentTeal: Color,
        statusSuccess: Color,
        statusInfo: Color,
        statusWarning: Color,
        statusError: Color,
        tabActiveIcon: Color = Color(hex: DefaultTokens.tabActiveIconHex)
    ) {
        self.id = id
        self.colorScheme = colorScheme
        self.backgroundPatternAssetName = backgroundPatternAssetName
        self.surfaceWindow = surfaceWindow
        self.surfaceContent = surfaceContent
        self.surfaceElevated = surfaceElevated
        self.surfaceInput = surfaceInput
        self.surfaceHover = surfaceHover
        self.surfaceSelected = surfaceSelected
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.textMuted = textMuted
        self.textOnAccent = textOnAccent
        self.borderStrong = borderStrong
        self.borderSubtle = borderSubtle
        self.borderHover = borderHover
        self.divider = divider
        self.cardShadowColor = cardShadowColor
        self.modalBackdrop = modalBackdrop
        self.accentPrimary = accentPrimary
        self.accentViolet = accentViolet
        self.accentTeal = accentTeal
        self.statusSuccess = statusSuccess
        self.statusInfo = statusInfo
        self.statusWarning = statusWarning
        self.statusError = statusError
        self.tabActiveIcon = tabActiveIcon
    }
}

package extension ThemePalette {
    /// Возвращает светлую палитру для выбранного варианта светлой темы.
    static func lightPalette(for variant: AppLightThemeVariant) -> ThemePalette {
        switch variant {
        case .classic: .light
        case .parchment: .parchment
        }
    }

    /// Возвращает тёмную палитру для выбранного варианта тёмной темы.
    static func darkPalette(for variant: AppDarkThemeVariant) -> ThemePalette {
        switch variant {
        case .warmGraphite: .warmGraphite
        case .blueprint: .blueprint
        }
    }

    /// Возвращает основной цвет текста/иконки для переданного семантического тона.
    func toneColor(for tone: DSTone) -> Color {
        switch tone {
        case .neutral: textSecondary
        case .accent: accentPrimary
        case .success: statusSuccess
        case .info: statusInfo
        case .warning: statusWarning
        case .danger: statusError
        case .violet: accentViolet
        case .teal: accentTeal
        }
    }

    /// Возвращает полупрозрачную заливку плашки/бейджа для переданного тона.
    func subtleFillColor(for tone: DSTone) -> Color {
        switch tone {
        case .neutral: surfaceElevated
        default: toneColor(for: tone).opacity(DSOpacity.tintSubtle)
        }
    }

    /// Возвращает цвет обводки плашки/бейджа для переданного тона.
    func subtleBorderColor(for tone: DSTone) -> Color {
        switch tone {
        case .neutral: borderSubtle
        default: toneColor(for: tone).opacity(DSOpacity.borderTint)
        }
    }

    /// Преобразует статус подключения MCP-сервера в семантический тон `DSTone`.
    func tone(for status: MCPServerRuntimeStatus) -> DSTone {
        switch status {
        case .connected: .success
        case .authRequired: .warning
        case .error: .danger
        case .connecting: .info
        case .disconnected: .neutral
        }
    }

    /// Преобразует уровень лога агента в семантический тон `DSTone`.
    func tone(for level: AgentLogLevel) -> DSTone {
        switch level {
        case .success: .success
        case .info: .info
        case .warning: .warning
        case .error: .danger
        }
    }

    /// Преобразует бейдж `@mention` в семантический тон `DSTone`.
    func tone(for badge: AtMentionBadgeKind) -> DSTone {
        switch badge {
        case .file, .directory: .info
        case .symbol: .violet
        case .contextNode, .mcpResource: .teal
        case .git: .warning
        case .subagent: .accent
        case .artifact: .success
        }
    }

    /// Преобразует категорию `@mention` в семантический тон `DSTone` через её дефолтный бейдж.
    func tone(for category: AtMentionCategoryKind) -> DSTone {
        tone(for: category.defaultBadge)
    }

    /// Преобразует тип сущности графа контекста в семантический тон `DSTone`.
    func tone(for kind: ContextEntityKind) -> DSTone {
        switch kind {
        case .index: .accent
        case .system: .violet
        case .module: .info
        case .contract: .teal
        case .workflow: .success
        case .decision: .warning
        }
    }

    /// Возвращает цвет узла графа контекста в текущей палитре темы.
    func color(for kind: ContextEntityKind) -> Color {
        toneColor(for: tone(for: kind))
    }

    /// Семантический тон бейджа агента в групповой ленте чата и плитках оркестрации.
    func tone(for actorTag: AgentActorTag) -> DSTone {
        if actorTag.isDefaultRoot {
            return .accent
        }
        let hash = actorTag.roleSlug.utf8.reduce(0) { partial, byte in
            (partial &* DefaultTokens.roleHashMultiplier) &+ Int(byte)
        }
        let palette = DefaultTokens.subAgentRoleTones
        return palette[abs(hash) % palette.count]
    }

    /// Короткая монограмма роли (`CO`, `BA`, `QA`…) для круглого аватара `DSAgentAvatar` и `DSTileTitleBadge`.
    func actorAvatarLabel(for actorTag: AgentActorTag) -> String {
        let words = actorTag.defaultRoleTitle
            .split(whereSeparator: { $0.isWhitespace })
            .filter { !$0.isEmpty }
        if words.count >= DefaultTokens.avatarMonogramLength {
            let initials = words.prefix(DefaultTokens.avatarMonogramLength).compactMap(\.first)
            return String(initials).uppercased()
        }
        let single = actorTag.defaultRoleTitle.filter { $0.isLetter || $0.isNumber }
        let prefix = String(single.prefix(DefaultTokens.avatarMonogramLength)).uppercased()
        return prefix.isEmpty ? actorTag.roleSlug.prefix(DefaultTokens.avatarMonogramLength).uppercased() : prefix
    }
}

package extension Color {
    private enum HexMetrics {
        static let redShift: UInt32 = 16
        static let greenShift: UInt32 = 8
        static let channelMask: UInt32 = 0xFF
        static let maxChannelValue: Double = 255.0
    }

    /// Создаёт цвет из 24-битного шестнадцатеричного числа (`0xRRGGBB`) с опциональной прозрачностью.
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> HexMetrics.redShift) & HexMetrics.channelMask) / HexMetrics.maxChannelValue
        let green = Double((hex >> HexMetrics.greenShift) & HexMetrics.channelMask) / HexMetrics.maxChannelValue
        let blue = Double(hex & HexMetrics.channelMask) / HexMetrics.maxChannelValue
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

package extension EnvironmentValues {
    /// Активная палитра темы в окружении SwiftUI.
    @Entry var theme: ThemePalette = .warmGraphite
}

package extension View {
    /// Устанавливает палитру темы, локаль и системную цветовую схему для корневого окна и модалок.
    func appAppearanceEnvironment(palette: ThemePalette, locale: Locale) -> some View {
        self
            .environment(\.theme, palette)
            .environment(\.locale, locale)
            .preferredColorScheme(palette.colorScheme)
    }
}
