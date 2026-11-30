// ABOUTME: AppComposition/DemoSeed/UIDemoSeedTokens.swift
// ROLE: Детерминированные константы, идентификаторы и мок-данные для сидирования UI-демо режима MCP COOP.
// BOUNDARIES: Чистые неизменяемые Sendable-константы без зависимостей от SwiftUI и сторонних пакетов; только DEBUG.
// CONTEXT: Единый источник истины для демо-профиля, активируемого при MCP_COOP_UI_DEMO_SEED=1.

#if DEBUG
    import Domain
    import Foundation

    /// Детерминированные идентификаторы и текстовые константы для сидирования демо-профиля.
    nonisolated enum UIDemoSeedTokens {
        // MARK: - Переменные окружения

        static let envKeyUIDemoSeed = "MCP_COOP_UI_DEMO_SEED"
        static let envKeyUILocale = "MCP_COOP_UI_LOCALE"
        static let envKeyDemoModal = "MCP_COOP_UI_DEMO_MODAL"
        static let defaultDemoLocale = "en"

        // MARK: - Демо slash-команды для модальных окон Zero-Trust

        static let slashDemoDryRun = "/demo-dry-run"
        static let slashDemoBrowser = "/demo-browser"
        static let slashDemoEscalateCmd = "/demo-escalate-cmd"
        static let slashDemoEscalateHook = "/demo-escalate-hook"
        static let slashDemoEscalateMCP = "/demo-escalate-mcp"

        // MARK: - Проекты

        static let projectOneID = UUID(uuidString: "A1111111-1111-4111-8111-111111111101") ?? UUID()
        static let projectTwoID = UUID(uuidString: "A1111111-1111-4111-8111-111111111102") ?? UUID()

        static let projectOneName = "AgenticFactory Demo"
        static let projectTwoName = "Sandbox Playground"

        // MARK: - Сессии

        static let sessionOneID = UUID(uuidString: "B2222222-2222-4222-8222-222222222201") ?? UUID()
        static let sessionTwoID = UUID(uuidString: "B2222222-2222-4222-8222-222222222202") ?? UUID()
        static let sessionThreeID = UUID(uuidString: "B2222222-2222-4222-8222-222222222203") ?? UUID()

        static let sessionOneTitle = "Architecture Verification & E2E Flow"
        static let sessionTwoTitle = "Zero-Trust Sandboxing Review"
        static let sessionThreeTitle = "Agentic Turn Telemetry & Quotas"

        // MARK: - Модели и телеметрия

        static let demoModelOneID = UUID(uuidString: "C3333333-3333-4333-8333-333333333301") ?? UUID()
        static let demoModelTwoID = UUID(uuidString: "C3333333-3333-4333-8333-333333333302") ?? UUID()

        static let demoModelOneTitle = "Claude 3.7 Sonnet (Thinking)"
        static let demoModelOneIdentifier = "anthropic/claude-3-7-sonnet"
        static let demoModelTwoTitle = "Gemini 2.5 Flash (Decision)"
        static let demoModelTwoIdentifier = "google/gemini-2.5-flash"

        static let demoTurnID = UUID(uuidString: "D4444444-4444-4444-8444-444444444401") ?? UUID()
        static let demoStepOneID = UUID(uuidString: "D4444444-4444-4444-8444-444444444402") ?? UUID()

        // MARK: - Сообщения и шаги

        static let welcomeUserPrompt = "Verify UI Test infrastructure and demo seeding contract."
        static let welcomeAgentReply = """
        UI test harness and deterministic EN demo seeding verified.
        All 7 functional slices are hydrated with zero-trust contracts and mock streaming.
        """
        static let mockReplyStreamPrefix = "Mock Agent: Processed prompt successfully in demo mode — "
    }
#endif
