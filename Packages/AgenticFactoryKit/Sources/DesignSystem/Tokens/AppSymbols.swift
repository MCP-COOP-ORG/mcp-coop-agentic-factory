// ABOUTME: DesignSystem/Tokens/AppSymbols.swift
// ROLE: Централизованный реестр имён SF Symbols для всех контуров UI и конфигурация задержки системных тултипов.
// BOUNDARIES: Запрещены строковые литералы SF Symbols в View.body; pure nonisolated константы без SwiftUI.
// CONTEXT: Единый справочник системных символов и настроек тултипов для DesignSystem и всех UI-модулей.

package import Domain
package import Foundation

/// Централизованный каталог имён SF Symbols дизайн-системы и фич-модулей.
package nonisolated enum AppSymbols {
    // Навигация, поиск, тулбар верстака и общие действия
    package static let search = "magnifyingglass"
    package static let clearText = "xmark.circle.fill"
    package static let close = "xmark"
    package static let settings = "gearshape"
    package static let leftSidebarOpen = "rectangle.lefthalf.inset.filled"
    package static let leftSidebarClosed = "sidebar.leading"
    package static let rightSidebarOpen = "rectangle.righthalf.inset.filled"
    package static let rightSidebarClosed = "sidebar.trailing"
    package static let swapSidebars = "arrow.left.arrow.right.square"
    package static let chevronRight = "chevron.right"
    package static let chevronDown = "chevron.down"
    package static let checkmark = "checkmark"
    package static let plus = "plus"

    // Темы оформления
    package static let themeSystem = "circle.lefthalf.filled"
    package static let themeLight = "sun.max.fill"
    package static let themeDark = "moon.stars.fill"

    // Статусы и безопасность
    package static let statusSuccess = "checkmark.circle.fill"
    package static let statusInfo = "info.circle.fill"
    package static let statusWarning = "exclamationmark.triangle.fill"
    package static let statusError = "xmark.octagon.fill"
    package static let securityShield = "exclamationmark.shield.fill"
    package static let verifyShield = "checkmark.shield"

    // Плитки оркестрации и аксессуары
    package static let pin = "pin"
    package static let pinFilled = "pin.fill"
    package static let infoOutline = "info.circle"
    package static let cpu = "cpu"
    package static let serverRack = "server.rack"
    package static let link = "link"
    package static let bolt = "bolt.fill"
    package static let gripDots = "ellipsis"

    // Деревья файлов и контекста
    package static let folder = "folder"
    package static let document = "doc.text"

    // Чат, промпт и терминал
    package static let send = "arrow.forward.circle"
    package static let sendFilled = "arrow.forward.circle.fill"
    package static let queue = "list.bullet.circle"
    package static let queueFilled = "list.bullet.circle.fill"
    package static let microphone = "mic.circle"
    package static let stop = "stop.fill"
    package static let stopCircle = "stop.circle"
    package static let terminal = "terminal"
    package static let chatBubble = "text.bubble"
    package static let sparkles = "sparkles"

    // Git и внешние IDE
    package static let gitBranch = "arrow.triangle.branch"
    package static let undo = "arrow.uturn.backward"
    package static let openExternalApp = "arrow.up.forward.app"

    // Автообновления приложения
    package static let updateAvailable = "arrow.down.circle.fill"
    package static let updateRestart = "arrow.triangle.2.circlepath.circle.fill"

    // Когнитивные роли моделей (Thinking / Decision / Execution)
    package static let cognitiveThinking = "brain.head.profile"
    package static let cognitiveDecision = "arrow.triangle.branch"
    package static let cognitiveExecution = "bolt.fill"

    /// Возвращает канонический SF Symbol для когнитивной роли модели.
    package static func cognitiveNodeSymbol(for kind: AgentModelModuleKind) -> String {
        switch kind {
        case .thinking: cognitiveThinking
        case .decision: cognitiveDecision
        case .execution: cognitiveExecution
        }
    }
}

/// Системные параметры `UserDefaults` для отзывчивости нативных подсказок macOS.
package nonisolated enum AppSystemDefaults {
    package static let initialToolTipDelayKey = "NSInitialToolTipDelay"
    package static let initialToolTipDelayMilliseconds = 120

    /// Устанавливает быструю задержку показа `.help(...)` тултипов (`120 мс`) в переданном `UserDefaults`.
    package static func configureToolTipDelay(in userDefaults: UserDefaults = .standard) {
        userDefaults.set(initialToolTipDelayMilliseconds, forKey: initialToolTipDelayKey)
    }
}
