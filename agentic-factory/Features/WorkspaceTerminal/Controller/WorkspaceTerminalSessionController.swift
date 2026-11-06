//
//  WorkspaceTerminalSessionController.swift
//  MCP Coop: Agentic Factory
//  Features/WorkspaceTerminal/Controller
//  Контроллер жизненного цикла PTY-сессии терминала на базе SwiftTerm.LocalProcessTerminalView (AC-1, AC-4, AC-6, AC-7 / SRP / Zero Magic Strings)
//

import AppKit
import Observation
import SwiftTerm
import SwiftUI

/// Контроллер интерактивной PTY-сессии терминала, привязанной к `sessionID` чата (`AC-1`, `AC-4`, `AC-5`).
@Observable
@MainActor
public final class WorkspaceTerminalSessionController: NSObject, Identifiable, LocalProcessTerminalViewDelegate {
    private static let envKeyShell = "SHELL"
    private static let fallbackShellPath = "/bin/zsh"
    private static let loginShellArgument = "-l"
    private static let terminalNameValue = "xterm-256color"
    private static let envKeyValueSeparator: Character = "="
    private static let singleQuoteLiteral = "'"
    private static let escapedSingleQuoteSequence = "'\\''"
    private static let changeDirectoryCommandPrefix = "cd '"
    private static let changeDirectoryCommandSuffix = "' && clear\n"
    private static let returnKeyCode: UInt16 = 36
    private static let keypadEnterKeyCode: UInt16 = 76

    public let sessionID: UUID
    public private(set) var rootDirectoryPath: String
    public var isFocused: Bool = false
    public private(set) var processRestartCount: Int = 0
    public private(set) var isTerminatedIntentionally: Bool = false
    public private(set) var isShellRunning: Bool = false
    public var onCommandSubmitted: (() -> Void)?
    public let terminalView: LocalProcessTerminalView
    public var id: UUID { sessionID }

    private let autoStartProcess: Bool
    private var commandDebounceTask: Task<Void, Never>?
    private var keyDownMonitor: Any?

    public init(
        sessionID: UUID,
        rootDirectoryPath: String,
        autoStartProcess: Bool = !SandboxTokens.isRunningInUnitTestProcess,
        onCommandSubmitted: (() -> Void)? = nil
    ) {
        self.sessionID = sessionID
        self.rootDirectoryPath = Self.normalizedPath(rootDirectoryPath)
        self.autoStartProcess = autoStartProcess
        self.onCommandSubmitted = onCommandSubmitted
        self.terminalView = LocalProcessTerminalView(frame: .zero)
        super.init()
        terminalView.processDelegate = self
        installReturnKeyMonitorIfNeeded()
        if autoStartProcess { startShellIfNeeded() }
    }

    public func startShellIfNeeded() {
        guard !isTerminatedIntentionally, !isShellRunning else { return }
        isShellRunning = true
        terminalView.startProcess(
            executable: Self.resolvedShellExecutablePath(),
            args: [Self.loginShellArgument],
            environment: Self.resolvedTerminalEnvironment(),
            execName: nil,
            currentDirectory: Self.resolvedWorkingDirectoryPath(for: rootDirectoryPath)
        )
    }

    public func synchronizeWorkingDirectory(_ newPath: String) {
        let normalizedNewPath = Self.normalizedPath(newPath)
        guard !normalizedNewPath.isEmpty, normalizedNewPath != rootDirectoryPath else { return }
        rootDirectoryPath = normalizedNewPath
        processRestartCount += 1

        if isShellRunning {
            let escaped = normalizedNewPath.replacingOccurrences(of: Self.singleQuoteLiteral, with: Self.escapedSingleQuoteSequence)
            terminalView.send(txt: "\(Self.changeDirectoryCommandPrefix)\(escaped)\(Self.changeDirectoryCommandSuffix)")
        } else if autoStartProcess && !isTerminatedIntentionally {
            startShellIfNeeded()
        }
        scheduleCommandSubmittedNotification()
    }

    public func applyTheme(_ theme: any ThemePalette) {
        WorkspaceTerminalThemeAdapter.apply(theme: theme, to: terminalView)
    }

    public func focus() {
        isFocused = true
        if let window = terminalView.window, window.firstResponder !== terminalView {
            window.makeFirstResponder(terminalView)
        }
    }

    public func unfocus() {
        isFocused = false
        if let window = terminalView.window, window.firstResponder === terminalView {
            window.makeFirstResponder(nil)
        }
    }

    public func terminateSession() {
        isTerminatedIntentionally = true
        isShellRunning = false
        commandDebounceTask?.cancel()
        commandDebounceTask = nil
        if let keyDownMonitor {
            NSEvent.removeMonitor(keyDownMonitor)
            self.keyDownMonitor = nil
        }
        terminalView.process?.terminate()
    }

    public func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    public func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    public func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    public func processTerminated(source: TerminalView, exitCode: Int32?) {
        isShellRunning = false
        guard !isTerminatedIntentionally, autoStartProcess else { return }
        processRestartCount += 1
        startShellIfNeeded()
        scheduleCommandSubmittedNotification()
    }

    private func installReturnKeyMonitorIfNeeded() {
        guard keyDownMonitor == nil else { return }
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, let window = self.terminalView.window, window.firstResponder === self.terminalView else { return event }
            if !self.isFocused { self.isFocused = true }
            if event.keyCode == Self.returnKeyCode || event.keyCode == Self.keypadEnterKeyCode {
                self.scheduleCommandSubmittedNotification()
            }
            return event
        }
    }

    private func scheduleCommandSubmittedNotification() {
        commandDebounceTask?.cancel()
        let debounceMs = ThemeDimensions.Prompt.standard.terminalCommandRefreshDebounceMilliseconds
        commandDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(debounceMs))
            if !Task.isCancelled { self?.onCommandSubmitted?() }
        }
    }

    private static func normalizedPath(_ rawPath: String) -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "" : URL(fileURLWithPath: trimmed).standardizedFileURL.path
    }

    private static func resolvedShellExecutablePath() -> String {
        if let envShell = ProcessInfo.processInfo.environment[envKeyShell], !envShell.isEmpty,
           FileManager.default.isExecutableFile(atPath: envShell) { return envShell }
        return fallbackShellPath
    }

    private static func resolvedWorkingDirectoryPath(for candidatePath: String) -> String {
        var isDirectory: ObjCBool = false
        if !candidatePath.isEmpty, FileManager.default.fileExists(atPath: candidatePath, isDirectory: &isDirectory), isDirectory.boolValue {
            return candidatePath
        }
        return FileManager.default.homeDirectoryForCurrentUser.path
    }

    private static func resolvedTerminalEnvironment() -> [String] {
        var mergedEnv = ProcessInfo.processInfo.environment
        for entry in Terminal.getEnvironmentVariables(termName: terminalNameValue, trueColor: true) {
            let parts = entry.split(separator: envKeyValueSeparator, maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 { mergedEnv[String(parts[0])] = String(parts[1]) }
        }
        if mergedEnv[SandboxTokens.envKeyPath]?.isEmpty ?? true {
            mergedEnv[SandboxTokens.envKeyPath] = SandboxTokens.defaultSafePathValue
        }
        return mergedEnv.map { "\($0.key)=\($0.value)" }
    }
}
