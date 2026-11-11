//
//  LocalPermissionDomainModels.swift
//  MCP Coop: Agentic Factory
//  Domain/Models/Runtime
//  Чистые доменные модели 4 локальных режимов разрешений агента, вердиктов безконтекстного классификатора безопасности [DEC], решений гейта команд и пользовательских резолюций эскалации (SDD con-runtime-local-permissions AC-1..AC-8 / Clean Architecture / Sendable)
//

import Foundation

// MARK: - Канонические токены и нормализация доменов (Zero Magic Values)

/// Пространство имён канонических констант и чистых функций нормализации для подсистемы локальных разрешений (`AC-1..AC-7`).
nonisolated public enum LocalPermissionTokens: Sendable {
    public static let shellEscalationServerID = "local.shell.permission"
    public static let shellEscalationTitle = "Terminal Command Approval"
    public static let networkEscalationServerID = "local.network.proxy"
    public static let networkEscalationTitle = "Outbound Domain Access"

    public static let classifierDefaultTimeoutMilliseconds = 8_000
    public static let classifierMaxGoalCharacters = 1_200
    public static let classifierMaxCommandCharacters = 4_000

    public static let jsonKeyVerdict = "verdict"
    public static let jsonKeyReason = "reason"
    public static let verdictAllow = "allow"
    public static let verdictAsk = "ask"
    public static let verdictBlock = "block"

    private static let ipv6OpenBracket = "["
    private static let ipv6CloseBracket = "]"
    private static let trailingDot: Character = "."

    /// Нормализует одиночное доменное имя (`lowercase`, тримминг пробелов, снятие `[]` и завершающей точки `.` — `AC-7`).
    public static func normalizeDomain(_ rawDomain: String) -> String {
        var value = rawDomain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.hasPrefix(ipv6OpenBracket), value.hasSuffix(ipv6CloseBracket), value.count >= 2 {
            value = String(value.dropFirst().dropLast())
        }
        while value.last == trailingDot {
            value.removeLast()
        }
        return value
    }

    /// Нормализует и дедуплицирует список доменов с сохранением исходного порядка (`AC-7`).
    public static func normalizeDomainList(_ rawDomains: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        result.reserveCapacity(rawDomains.count)
        for item in rawDomains {
            let normalized = normalizeDomain(item)
            guard !normalized.isEmpty, seen.insert(normalized).inserted else { continue }
            result.append(normalized)
        }
        return result
    }
}

// MARK: - AC-1: 4 локальных режима разрешений агента (AgentLocalPermissionMode)

/// Режим автономности и подтверждения локальных терминальных команд в рамках сессии (`SDD AC-1`).
///
/// Критический инвариант `AC-1`: переключение режима влияет исключительно на локальный перехватчик
/// `CommandPermissionExecutionGate` и НИКОГДА не модифицирует JSON-схемы `AgentToolDefinition` / `toolsSignatureHash`
/// в запросах к LLM, гарантируя `100%` сохранность серверного префиксного KV-кэша.
nonisolated public enum AgentLocalPermissionMode: String, Codable, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    /// Запрашивает подтверждение пользователя перед каждой терминальной командой (`Request Review`).
    case requestReview
    /// Автоматически пропускает безопасные read-only команды внутри рабочей области, запрашивает подтверждение для мутаций и сети (`Default`).
    case defaultMode
    /// Прогоняет неоднозначные команды через изолированный безконтекстный классификатор `[DEC]`, но удерживает критические деструктивные команды на подтверждении (`Auto-Approve`).
    case autoApprove
    /// Пропускает безопасные и рабочие команды сборки/тестов без классификатора, но продолжает требовать подтверждения для критических деструктивных операций (`Turbo`).
    case turbo

    /// Значение режима разрешений по умолчанию для новых и восстановленных без явного выбора сессий (`AC-1`, `AC-8`).
    public static let defaultValue: Self = .defaultMode

    public var id: String { rawValue }

    /// Короткий заголовок режима для компактного переключателя в нижней панели композера (`AC-8`).
    public var displayTitle: String {
        switch self {
        case .requestReview:
            return "Request Review"
        case .defaultMode:
            return "Default"
        case .autoApprove:
            return "Auto-Approve"
        case .turbo:
            return "Turbo"
        }
    }

    /// Краткое пояснение политики безопасности режима для выпадающего меню композера (`AC-8`).
    public var shortSubtitle: String {
        switch self {
        case .requestReview:
            return "Confirm every terminal command before execution"
        case .defaultMode:
            return "Allow safe reads; confirm mutations & network"
        case .autoApprove:
            return "Verify mutations via stateless [DEC] safety audit"
        case .turbo:
            return "Auto-run workspace builds; guard destructive ops"
        }
    }

    /// Имя системного SF Symbol для визуальной индикации режима в композере (`AC-8`).
    public var symbolName: String {
        switch self {
        case .requestReview:
            return "eye.fill"
        case .defaultMode:
            return "shield.lefthalf.filled"
        case .autoApprove:
            return "sparkles"
        case .turbo:
            return "bolt.shield.fill"
        }
    }
}

// MARK: - AC-3: Вердикт безконтекстного классификатора безопасности [DEC]

/// Типизированный вердикт изолированного аудитора безопасности команд `StatelessCommandSafetyClassifier` (`AC-3`).
nonisolated public enum CommandSafetyClassifierVerdict: Sendable, Equatable, Hashable {
    /// Команда признана безопасной и релевантной цели пользователя — разрешить автоматический запуск.
    case allow(reason: String)
    /// Команда требует явного подтверждения пользователя (неоднозначный риск, таймаут или недоступность `[DEC]`).
    case ask(reason: String)
    /// Команда нарушает политику безопасности (эксфильтрация, разрушение данных, инъекция) — заблокировать сразу.
    case block(reason: String)

    /// Текстовое обоснование вердикта аудитора.
    public var reason: String {
        switch self {
        case let .allow(reason), let .ask(reason), let .block(reason):
            return reason
        }
    }
}

// MARK: - AC-4: Итоговое решение локального гейта команд

/// Финальное решение `CommandPermissionExecutionGate` перед передачей команды в `SandboxExecuting` (`AC-4`).
nonisolated public enum CommandPermissionGateDecision: Sendable, Equatable, Hashable {
    /// Исполнение команды в песочнице разрешено.
    case allow
    /// Исполнение команды отклонено с диагностическим объяснением для возврата в `AgentToolResult(isError: true)`.
    case deny(reason: String)
}

// MARK: - AC-7, AC-8: Резолюция эскалации от пользователя в UI-баннере

/// Выбор пользователя в баннере контролируемой эскалации (`Deny`, `Allow Once`, `Allow for Project` — `AC-7`, `AC-8`).
nonisolated public enum AgentEscalationResolution: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    /// Отклонить операцию или сетевое соединение.
    case deny
    /// Разрешить однократно (для команды — один вызов; для домена — в рамках текущей сессии).
    case approveOnce
    /// Разрешить и сохранить в паспорт активного проекта (`ProjectResourceConfig.allowedNetworkDomains`).
    case allowForProject

    /// Возвращает `true`, если пользователь одобрил операцию (`.approveOnce` или `.allowForProject`).
    public var isApproved: Bool {
        self != .deny
    }

    /// Обратно-совместимый маппинг булевого ответа (`true -> .approveOnce`, `false -> .deny`).
    public static func fromLegacyApproval(_ approved: Bool) -> Self {
        approved ? .approveOnce : .deny
    }
}
