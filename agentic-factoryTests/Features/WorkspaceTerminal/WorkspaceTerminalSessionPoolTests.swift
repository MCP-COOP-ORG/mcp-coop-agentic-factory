//
//  WorkspaceTerminalSessionPoolTests.swift
//  agentic-factoryTests
//  Features/WorkspaceTerminal
//  Модульные тесты пула сессий терминала WorkspaceTerminalSessionPool, контроллера сессии и адаптера тем WorkspaceTerminalThemeAdapter (AC-4, AC-5, AC-6 / Swift Testing / Zero Magic Tokens)
//

import AppKit
import Foundation
import SwiftTerm
import Testing
@testable import MCP_Coop_Agentic_Factory

@MainActor
@Suite("WorkspaceTerminalSessionPool & ThemeAdapter Tests")
struct WorkspaceTerminalSessionPoolTests {
    private enum TestTokens {
        static let projectAPath = "/tmp/proj-a"
        static let projectBPath = "/tmp/proj-b"
        static let worktreeAPath = "/tmp/worktree-a"
        static let expectedANSIColorsCount = 16
        static let initialRestartCount = 0
        static let singleRestartCount = 1
        static let exitCodeZero: Int32 = 0
    }

    @Test("Переиспользование одного экземпляра терминала внутри одного чата sessionID (AC-5)")
    func reusesSingleControllerInstanceWithinSameSessionID() {
        let pool = WorkspaceTerminalSessionPool(autoStartProcesses: false)
        let sessionA = UUID()

        let first = pool.controller(for: sessionA, rootDirectoryPath: TestTokens.projectAPath)
        let second = pool.controller(for: sessionA, rootDirectoryPath: TestTokens.projectAPath)

        #expect(first === second)
        #expect(pool.activeSessionIDs == [sessionA])
        #expect(first.rootDirectoryPath == TestTokens.projectAPath)
        #expect(first.processRestartCount == TestTokens.initialRestartCount)
    }

    @Test("Изоляция терминалов между разными чатами sessionA vs sessionB (AC-5)")
    func isolatesControllersAcrossDifferentConversations() {
        let pool = WorkspaceTerminalSessionPool(autoStartProcesses: false)
        let sessionA = UUID()
        let sessionB = UUID()

        let controllerA = pool.controller(for: sessionA, rootDirectoryPath: TestTokens.projectAPath)
        let controllerB = pool.controller(for: sessionB, rootDirectoryPath: TestTokens.projectBPath)

        #expect(controllerA !== controllerB)
        #expect(controllerA.terminalView !== controllerB.terminalView)
        #expect(pool.activeSessionIDs == [sessionA, sessionB])
        #expect(controllerA.rootDirectoryPath == TestTokens.projectAPath)
        #expect(controllerB.rootDirectoryPath == TestTokens.projectBPath)
    }

    @Test("Реактивная смена рабочей директории synchronizeWorkingDirectory без лишних перезапусков (AC-4)")
    func synchronizesWorkingDirectoryAndIgnoresDuplicatePaths() {
        let pool = WorkspaceTerminalSessionPool(autoStartProcesses: false)
        let sessionA = UUID()

        let controllerA = pool.controller(for: sessionA, rootDirectoryPath: TestTokens.projectAPath)
        #expect(controllerA.rootDirectoryPath == TestTokens.projectAPath)
        #expect(controllerA.processRestartCount == TestTokens.initialRestartCount)

        pool.synchronizeWorkingDirectory(TestTokens.worktreeAPath, for: sessionA)
        #expect(controllerA.rootDirectoryPath == TestTokens.worktreeAPath)
        #expect(controllerA.processRestartCount == TestTokens.singleRestartCount)

        // Повторная синхронизация с тем же путём не должна увеличивать счётчик перезапусков
        pool.synchronizeWorkingDirectory(TestTokens.worktreeAPath, for: sessionA)
        #expect(controllerA.rootDirectoryPath == TestTokens.worktreeAPath)
        #expect(controllerA.processRestartCount == TestTokens.singleRestartCount)
    }

    @Test("Очистка сессии при удалении чата removeSession и полная очистка removeAllSessions (AC-4, AC-5)")
    func removesSessionAndPreventsRestartAfterIntentionalTermination() {
        let pool = WorkspaceTerminalSessionPool(autoStartProcesses: false)
        let sessionA = UUID()
        let sessionB = UUID()

        let controllerA = pool.controller(for: sessionA, rootDirectoryPath: TestTokens.projectAPath)
        _ = pool.controller(for: sessionB, rootDirectoryPath: TestTokens.projectBPath)

        pool.removeSession(for: sessionA)

        #expect(pool.existingController(for: sessionA) == nil)
        #expect(controllerA.isTerminatedIntentionally)
        #expect(pool.activeSessionIDs == [sessionB])

        // Вызов processTerminated после намеренного удаления не должен перезапускать шелл
        controllerA.processTerminated(source: controllerA.terminalView, exitCode: TestTokens.exitCodeZero)
        #expect(controllerA.processRestartCount == TestTokens.initialRestartCount)

        pool.removeAllSessions()
        #expect(pool.activeSessionIDs.isEmpty)
    }

    @Test("Динамическая синхронизация темы оформления WarmGraphiteTheme ↔ LightTheme (AC-6)")
    func appliesDynamicThemePaletteAndGenerates16ANSIColors() {
        let darkTheme = WarmGraphiteTheme()
        let lightTheme = LightTheme()

        let darkANSI = WorkspaceTerminalThemeAdapter.makeANSIColors(for: darkTheme)
        let lightANSI = WorkspaceTerminalThemeAdapter.makeANSIColors(for: lightTheme)

        #expect(darkANSI.count == TestTokens.expectedANSIColorsCount)
        #expect(lightANSI.count == TestTokens.expectedANSIColorsCount)

        let pool = WorkspaceTerminalSessionPool(autoStartProcesses: false)
        let sessionID = UUID()
        let controller = pool.controller(for: sessionID, rootDirectoryPath: TestTokens.projectAPath)

        pool.applyThemeToAll(darkTheme)
        let darkBackground = controller.terminalView.nativeBackgroundColor
        let darkForeground = controller.terminalView.nativeForegroundColor
        #expect(darkBackground != darkForeground)

        pool.applyThemeToAll(lightTheme)
        let lightBackground = controller.terminalView.nativeBackgroundColor
        let lightForeground = controller.terminalView.nativeForegroundColor
        #expect(lightBackground != lightForeground)
        #expect(darkBackground != lightBackground)
    }
}
