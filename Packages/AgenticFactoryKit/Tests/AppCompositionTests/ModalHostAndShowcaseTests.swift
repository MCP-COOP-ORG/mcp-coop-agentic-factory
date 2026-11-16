// ABOUTME: AppCompositionTests/ModalHostAndShowcaseTests.swift
// ROLE: Интеграционные тесты связки AppEnvironmentContainer и ModalRouter для баннеров, FIFO-эскалаций и модалок.
// BOUNDARIES: Использует изолированные временные директории и UserDefaults suite без запуска главного окна .app.
// CONTEXT: Верификация жизненного цикла ModalRouter и регистрации системного таймаута тултипов в AppEnvironmentContainer.

import AppComposition
import DesignSystem
import Domain
import Foundation
import PresentationState
import Testing

@Suite("ModalHost and Showcase Integration")
@MainActor
struct ModalHostAndShowcaseTests {
    @Test("AppEnvironmentContainer configures tooltip delay in injected UserDefaults")
    func configuresToolTipDelay() throws {
        let suiteName = "ModalHostAndShowcaseTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-modal-host-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        _ = AppEnvironmentContainer(profileRootURL: tempRoot, userDefaults: defaults)
        #expect(defaults.integer(forKey: AppSystemDefaults.initialToolTipDelayKey) == AppSystemDefaults.initialToolTipDelayMilliseconds)
    }

    @Test("ModalRouter handles banner lifecycle, FIFO escalation queue, and modal sheets")
    func modalRouterLifecycle() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("af-modal-router-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let container = AppEnvironmentContainer(profileRootURL: tempRoot)
        let router = container.workbench.modalRouter

        // 1. Баннер
        let banner = WorkbenchAlertBanner(
            severity: .warning,
            code: "E_TEST",
            title: "Test Warning",
            message: "Banner body"
        )
        router.showBanner(banner)
        #expect(router.activeBanner?.id == banner.id)
        router.dismissBanner()
        #expect(router.activeBanner == nil)

        // 2. FIFO-очередь из двух эскалаций
        var resolutions: [AgentEscalationResolution] = []
        let first = WorkbenchEscalationRequest.commandPermission(
            sessionID: UUID(),
            commandLine: "rm -rf build",
            verdict: .ask(reason: "Deletes folder")
        )
        let hook = AgentHookDescriptor(
            id: "hook-1",
            eventKind: .preToolUse,
            title: "Pre-Tool Guard",
            source: .externalScript(scriptPath: "/tmp/hook.sh", expectedSHA256: "expected")
        )
        let second = WorkbenchEscalationRequest.untrustedHook(
            sessionID: UUID(),
            hook: hook,
            actualSHA256: "actual"
        )

        router.enqueueEscalation(first) { resolutions.append($0) }
        router.enqueueEscalation(second) { resolutions.append($0) }

        #expect(router.escalationQueueCount == 2)
        #expect(router.pendingEscalation?.id == first.id)

        router.resolveActiveEscalation(.approveOnce)
        #expect(router.escalationQueueCount == 1)
        #expect(router.pendingEscalation?.id == second.id)

        router.resolveActiveEscalation(.deny)
        #expect(router.escalationQueueCount == 0)
        #expect(router.pendingEscalation == nil)
        #expect(resolutions == [.approveOnce, .deny])

        // 3. Модальный лист
        router.present(.settings)
        #expect(router.activeSheet == .settings)
        router.dismissSheet()
        #expect(router.activeSheet == nil)
    }
}
