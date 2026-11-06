//
//  WorkspaceTerminalSessionPool.swift
//  MCP Coop: Agentic Factory
//  Features/WorkspaceTerminal/Controller
//  Пул in-memory сессий терминала по идентификатору чата (sessionID: UUID) с сохранением состояния и очисткой процессов (AC-4, AC-5, AC-6, AC-7 / SRP / SOLID)
//

import Foundation

/// Реестр активных PTY-сессий терминала (`WorkspaceTerminalSessionController`) в оперативной памяти процесса,
/// индексированный по идентификатору чата (`sessionID: UUID` — `AC-5`).
/// Обеспечивает общий экземпляр терминала для `[MA]` и `[SA-1..3]` внутри одного чата, сохранение буфера вывода
/// при переключении между чатами в сайдбаре и гарантированное завершение дочерних процессов при удалении чата.
@MainActor
public final class WorkspaceTerminalSessionPool {
    // MARK: - Публичные свойства и коллбэки (SDD Contract 3.3)

    /// Коллбэк, вызываемый при выполнении пользователем команды в любом терминале пула (`AC-7`).
    public var onTerminalCommandSubmitted: (() -> Void)?

    /// Множество идентификаторов чатов (`sessionID`), для которых в пуле созданы активные контроллеры терминала.
    public var activeSessionIDs: Set<UUID> {
        Set(controllersBySessionID.keys)
    }

    // MARK: - Приватное состояние

    private let autoStartProcesses: Bool
    private var controllersBySessionID: [UUID: WorkspaceTerminalSessionController] = [:]

    // MARK: - Инициализация

    public init(autoStartProcesses: Bool = !SandboxTokens.isRunningInUnitTestProcess) {
        self.autoStartProcesses = autoStartProcesses
    }

    // MARK: - Управление сессиями терминала по sessionID (AC-4, AC-5, AC-6)

    /// Возвращает существующий или создаёт новый `WorkspaceTerminalSessionController` для чата `sessionID`,
    /// автоматически синхронизируя `rootDirectoryPath` при повторном обращении (`AC-4`, `AC-5`).
    public func controller(
        for sessionID: UUID,
        rootDirectoryPath: String
    ) -> WorkspaceTerminalSessionController {
        if let existing = controllersBySessionID[sessionID] {
            existing.synchronizeWorkingDirectory(rootDirectoryPath)
            return existing
        }

        let created = WorkspaceTerminalSessionController(
            sessionID: sessionID,
            rootDirectoryPath: rootDirectoryPath,
            autoStartProcess: autoStartProcesses,
            onCommandSubmitted: { [weak self] in
                self?.onTerminalCommandSubmitted?()
            }
        )
        controllersBySessionID[sessionID] = created
        return created
    }

    /// Возвращает уже созданный контроллер терминала для `sessionID` без ленивой инициализации.
    public func existingController(for sessionID: UUID) -> WorkspaceTerminalSessionController? {
        controllersBySessionID[sessionID]
    }

    /// Обновляет рабочую директорию (`rootDirectoryPath`) в существующей сессии терминала для `sessionID` (`AC-4`).
    public func synchronizeWorkingDirectory(_ newPath: String, for sessionID: UUID) {
        controllersBySessionID[sessionID]?.synchronizeWorkingDirectory(newPath)
    }

    /// Применяет новую тему оформления ко всем живым экземплярам терминала в пуле (`AC-6`).
    public func applyThemeToAll(_ theme: any ThemePalette) {
        for controller in controllersBySessionID.values {
            controller.applyTheme(theme)
        }
    }

    /// Завершает PTY-процесс и удаляет контроллер терминала при удалении чата `sessionID` (`AC-5`).
    public func removeSession(for sessionID: UUID) {
        guard let removed = controllersBySessionID.removeValue(forKey: sessionID) else { return }
        removed.terminateSession()
    }

    /// Завершает все активные PTY-сессии и очищает пул.
    public func removeAllSessions() {
        let allControllers = Array(controllersBySessionID.values)
        controllersBySessionID.removeAll()
        for controller in allControllers {
            controller.terminateSession()
        }
    }
}
