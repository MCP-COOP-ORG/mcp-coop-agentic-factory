// ABOUTME: FeatureTerminal/Pool/TerminalSessionPool.swift
// ROLE: Пул живых PTY-сессий SwiftTerm в памяти с привязкой к sessionID и синхронизацией темы.
// BOUNDARIES: Инкапсулирует internal import SwiftTerm и AppKit; не экспортирует типы SDK и NSView наружу FeatureTerminal.
// CONTEXT: Используется виджетами и панелью управления модуля FeatureTerminal при переключении вкладок и очистке пула.

package import Foundation
internal import AppKit
internal import SwiftTerm
import DesignSystem
import SwiftUI

private enum TerminalRuntimeTokens {
    static let envKeyShell = "SHELL"
    static let envKeyPath = "PATH"
    static let envKeyPreviews = "XCODE_RUNNING_FOR_PREVIEWS"
    static let envKeyXCTest = "XCTestConfigurationFilePath"
    static let previewFlagValue = "1"
    static let xctestBundleSuffix = ".xctest"
    static let fallbackShellPath = "/bin/zsh"
    static let loginShellArgument = "-l"
    static let terminalNameValue = "xterm-256color"
    static let defaultSafePath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    static let envSeparator: Character = "="
    static let singleQuote = "'"
    static let escapedSingleQuote = "'\\''"
    static let changeDirectoryPrefix = "cd '"
    static let changeDirectorySuffix = "' && clear\n"
    static let clearScreenCommand = "clear\n"
    static let fontSize: CGFloat = 12
    static let colorChannelScale: CGFloat = 65535.0
    static let minChannel: CGFloat = 0.0
    static let maxChannel: CGFloat = 1.0
    static let defaultMaxLiveSessions = 8
    static let maxConsecutiveQuickRestarts = 5
    static let quickExitThresholdSeconds: Int64 = 5
    static let restartBackoffBaseMilliseconds = 200
    static let restartBackoffMaxMilliseconds = 3200
    static let restartBackoffMaxShift = 4

    static var isNonInteractiveHostProcess: Bool {
        let env = ProcessInfo.processInfo.environment
        return env[envKeyPreviews] == previewFlagValue
            || env[envKeyXCTest] != nil
            || Bundle.allBundles.contains { $0.bundlePath.hasSuffix(xctestBundleSuffix) }
    }
}

@Observable
final class TerminalSessionController: NSObject, Identifiable, LocalProcessTerminalViewDelegate {
    let sessionID: UUID
    private(set) var workingDirectoryPath: String
    private(set) var isShellRunning: Bool = false
    private(set) var isTerminatedIntentionally: Bool = false
    var isFocused: Bool = false
    var onCommandSubmitted: (() -> Void)?

    let terminalView: LocalProcessTerminalView
    var id: UUID {
        sessionID
    }

    private let autoStartProcess: Bool
    private let restartBackoffBaseMilliseconds: Int
    private var lastStartInstant: ContinuousClock.Instant?
    private(set) var consecutiveQuickExitCount: Int = 0
    private(set) var isRestartSuppressed: Bool = false
    private var restartTask: Task<Void, Never>?

    init(
        sessionID: UUID,
        workingDirectoryPath: String,
        autoStartProcess: Bool,
        restartBackoffBaseMilliseconds: Int = TerminalRuntimeTokens.restartBackoffBaseMilliseconds,
        onCommandSubmitted: (() -> Void)? = nil
    ) {
        self.sessionID = sessionID
        self.workingDirectoryPath = Self.normalizedPath(workingDirectoryPath)
        self.autoStartProcess = autoStartProcess
        self.restartBackoffBaseMilliseconds = max(0, restartBackoffBaseMilliseconds)
        self.onCommandSubmitted = onCommandSubmitted
        self.terminalView = LocalProcessTerminalView(frame: .zero)
        super.init()
        terminalView.processDelegate = self
        if autoStartProcess {
            startShellIfNeeded()
        }
    }

    func startShellIfNeeded() {
        guard autoStartProcess, !isTerminatedIntentionally, !isShellRunning else { return }
        restartTask?.cancel()
        restartTask = nil
        isRestartSuppressed = false
        lastStartInstant = ContinuousClock.now
        isShellRunning = true
        terminalView.startProcess(
            executable: Self.resolvedShellPath(),
            args: [TerminalRuntimeTokens.loginShellArgument],
            environment: Self.resolvedEnvironment(),
            execName: nil,
            currentDirectory: Self.resolvedWorkingDirectory(for: workingDirectoryPath)
        )
    }

    func synchronizeWorkingDirectory(_ newPath: String) {
        let normalized = Self.normalizedPath(newPath)
        guard !normalized.isEmpty, normalized != workingDirectoryPath else { return }
        workingDirectoryPath = normalized
        if isShellRunning {
            let escaped = normalized.replacingOccurrences(
                of: TerminalRuntimeTokens.singleQuote,
                with: TerminalRuntimeTokens.escapedSingleQuote
            )
            terminalView.send(
                txt: "\(TerminalRuntimeTokens.changeDirectoryPrefix)\(escaped)\(TerminalRuntimeTokens.changeDirectorySuffix)"
            )
        } else if autoStartProcess, !isTerminatedIntentionally {
            startShellIfNeeded()
        }
    }

    func clearBuffer() {
        guard isShellRunning else { return }
        terminalView.send(txt: TerminalRuntimeTokens.clearScreenCommand)
    }

    func restartShell() {
        isTerminatedIntentionally = false
        consecutiveQuickExitCount = 0
        isRestartSuppressed = false
        restartTask?.cancel()
        restartTask = nil
        if isShellRunning {
            terminalView.process?.terminate()
            isShellRunning = false
        }
        startShellIfNeeded()
    }

    func terminateProcess() {
        isTerminatedIntentionally = true
        restartTask?.cancel()
        restartTask = nil
        if isShellRunning {
            terminalView.process?.terminate()
            isShellRunning = false
        }
    }

    func focus() {
        isFocused = true
        if let window = unsafe terminalView.window, window.firstResponder !== terminalView {
            // Безопасно: terminalView — живой NSView, привязанный к окну.
            window.makeFirstResponder(terminalView)
        }
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        let elapsedSeconds = lastStartInstant.map { (ContinuousClock.now - $0).components.seconds } ?? 0
        handleProcessExit(elapsedSeconds: elapsedSeconds)
    }

    func handleProcessExit(elapsedSeconds: Int64) {
        isShellRunning = false
        guard !isTerminatedIntentionally, autoStartProcess,
              let delayMs = recordExitAndComputeBackoffDelayMilliseconds(elapsedSeconds: elapsedSeconds) else {
            return
        }
        restartTask?.cancel()
        restartTask = Task { @MainActor [weak self] in
            if delayMs > 0 {
                try? await Task.sleep(for: .milliseconds(delayMs))
            }
            guard !Task.isCancelled, let self, !self.isTerminatedIntentionally else { return }
            self.startShellIfNeeded()
        }
    }

    func recordExitAndComputeBackoffDelayMilliseconds(elapsedSeconds: Int64) -> Int? {
        if elapsedSeconds >= TerminalRuntimeTokens.quickExitThresholdSeconds {
            consecutiveQuickExitCount = 0
        } else {
            consecutiveQuickExitCount += 1
        }
        guard consecutiveQuickExitCount <= TerminalRuntimeTokens.maxConsecutiveQuickRestarts else {
            isRestartSuppressed = true
            return nil
        }
        return Self.restartBackoffMilliseconds(
            forAttempt: consecutiveQuickExitCount,
            baseMilliseconds: restartBackoffBaseMilliseconds
        )
    }

    static func restartBackoffMilliseconds(
        forAttempt attempt: Int,
        baseMilliseconds: Int = TerminalRuntimeTokens.restartBackoffBaseMilliseconds
    ) -> Int {
        guard attempt > 0, baseMilliseconds > 0 else { return 0 }
        let shift = min(attempt - 1, TerminalRuntimeTokens.restartBackoffMaxShift)
        return min(TerminalRuntimeTokens.restartBackoffMaxMilliseconds, baseMilliseconds * (1 << shift))
    }

    private static func normalizedPath(_ rawPath: String) -> String {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "" : URL(fileURLWithPath: trimmed).standardizedFileURL.path
    }

    private static func resolvedShellPath() -> String {
        if let shell = ProcessInfo.processInfo.environment[TerminalRuntimeTokens.envKeyShell],
           !shell.isEmpty,
           FileManager.default.isExecutableFile(atPath: shell) {
            return shell
        }
        return TerminalRuntimeTokens.fallbackShellPath
    }

    private static func resolvedWorkingDirectory(for candidatePath: String) -> String {
        var isDirectory: ObjCBool = false
        // Безопасно: передаём стек-локальный ObjCBool для проверки существования директории.
        let exists = unsafe FileManager.default.fileExists(atPath: candidatePath, isDirectory: &isDirectory)
        if !candidatePath.isEmpty,
           exists,
           isDirectory.boolValue {
            return candidatePath
        }
        return FileManager.default.homeDirectoryForCurrentUser.path
    }

    private static func resolvedEnvironment() -> [String] {
        var env = ProcessInfo.processInfo.environment
        for entry in Terminal.getEnvironmentVariables(
            termName: TerminalRuntimeTokens.terminalNameValue,
            trueColor: true
        ) {
            let parts = entry.split(
                separator: TerminalRuntimeTokens.envSeparator,
                maxSplits: 1,
                omittingEmptySubsequences: false
            )
            if parts.count == 2 {
                env[String(parts[0])] = String(parts[1])
            }
        }
        if env[TerminalRuntimeTokens.envKeyPath]?.isEmpty ?? true {
            env[TerminalRuntimeTokens.envKeyPath] = TerminalRuntimeTokens.defaultSafePath
        }
        return env.map { "\($0.key)=\($0.value)" }
    }
}

@Observable
package final class TerminalSessionPool {
    package static let shared = TerminalSessionPool()

    private(set) var activeSessionIDs: Set<UUID> = []
    private let autoStartProcesses: Bool
    private let maxLiveSessions: Int
    @ObservationIgnored private var controllersBySessionID: [UUID: TerminalSessionController] = [:]
    @ObservationIgnored private var accessSequenceBySessionID: [UUID: UInt64] = [:]
    @ObservationIgnored private var nextAccessSequence: UInt64 = 0
    @ObservationIgnored private var pendingFocusSessionID: UUID?

    init(
        autoStartProcesses: Bool = !TerminalRuntimeTokens.isNonInteractiveHostProcess,
        maxLiveSessions: Int = TerminalRuntimeTokens.defaultMaxLiveSessions
    ) {
        self.autoStartProcesses = autoStartProcesses
        self.maxLiveSessions = max(1, maxLiveSessions)
    }

    /// Закрывает PTY-процесс и удаляет контроллер терминала для удалённой или закрытой сессии.
    package func evictSession(_ sessionID: UUID) {
        activeSessionIDs.remove(sessionID)
        accessSequenceBySessionID.removeValue(forKey: sessionID)
        if pendingFocusSessionID == sessionID {
            pendingFocusSessionID = nil
        }
        if let controller = controllersBySessionID.removeValue(forKey: sessionID) {
            controller.terminateProcess()
        }
    }

    /// Очищает экранный буфер терминала активной сессии, если контроллер уже создан.
    package func clearBuffer(for sessionID: UUID) {
        controllersBySessionID[sessionID]?.clearBuffer()
    }

    /// Переводит фокус клавиатуры на активный терминал или откладывает запрос до монтирования в окно.
    package func focusTerminal(for sessionID: UUID) {
        // Безопасно: NSView.window помечено unowned(unsafe) в AppKit SDK (SE-0458).
        if let controller = controllersBySessionID[sessionID], unsafe controller.terminalView.window != nil {
            pendingFocusSessionID = nil
            controller.focus()
        } else {
            pendingFocusSessionID = sessionID
        }
    }

    func consumePendingFocus(for sessionID: UUID) -> Bool {
        guard pendingFocusSessionID == sessionID else { return false }
        pendingFocusSessionID = nil
        return true
    }

    /// Завершает PTY-процессы всех активных терминальных сессий и полностью очищает пул.
    package func evictAll() {
        pendingFocusSessionID = nil
        for controller in controllersBySessionID.values {
            controller.terminateProcess()
        }
        controllersBySessionID.removeAll()
        accessSequenceBySessionID.removeAll()
        activeSessionIDs.removeAll()
    }

    func existingController(for sessionID: UUID) -> TerminalSessionController? {
        controllersBySessionID[sessionID]
    }

    func controller(for sessionID: UUID, workingDirectoryPath: String) -> TerminalSessionController {
        nextAccessSequence &+= 1
        accessSequenceBySessionID[sessionID] = nextAccessSequence
        if let existing = controllersBySessionID[sessionID] {
            existing.synchronizeWorkingDirectory(workingDirectoryPath)
            return existing
        }
        let created = TerminalSessionController(
            sessionID: sessionID,
            workingDirectoryPath: workingDirectoryPath,
            autoStartProcess: autoStartProcesses
        )
        controllersBySessionID[sessionID] = created
        activeSessionIDs.insert(sessionID)
        evictLRUIfNeeded(preserving: sessionID)
        return created
    }

    private func evictLRUIfNeeded(preserving pinnedSessionID: UUID) {
        while controllersBySessionID.count > maxLiveSessions {
            let candidates = controllersBySessionID.keys.filter { $0 != pinnedSessionID }
            guard let victimID = candidates.min(by: { lhs, rhs in
                let lhsFocused = controllersBySessionID[lhs]?.isFocused ?? false
                let rhsFocused = controllersBySessionID[rhs]?.isFocused ?? false
                if lhsFocused != rhsFocused {
                    return !lhsFocused
                }
                return (accessSequenceBySessionID[lhs] ?? 0) < (accessSequenceBySessionID[rhs] ?? 0)
            }) else {
                break
            }
            evictSession(victimID)
        }
    }
}

enum TerminalThemeAdapter {
    static func apply(theme: ThemePalette, to terminalView: LocalProcessTerminalView) {
        terminalView.font = NSFont.monospacedSystemFont(ofSize: TerminalRuntimeTokens.fontSize, weight: .regular)
        let background = resolvedSRGBColor(theme.surfaceContent)
        let foreground = resolvedSRGBColor(theme.textPrimary)
        terminalView.nativeBackgroundColor = background
        terminalView.nativeForegroundColor = foreground
        terminalView.caretColor = foreground
        terminalView.installColors(makeANSIColors(for: theme))
        terminalView.needsDisplay = true
    }

    private static func makeANSIColors(for theme: ThemePalette) -> [SwiftTerm.Color] {
        let chromatic: [SwiftTerm.Color] = [
            makeSwiftTermColor(from: theme.statusError),
            makeSwiftTermColor(from: theme.statusSuccess),
            makeSwiftTermColor(from: theme.statusWarning),
            makeSwiftTermColor(from: theme.statusInfo),
            makeSwiftTermColor(from: theme.accentViolet),
            makeSwiftTermColor(from: theme.accentTeal)
        ]
        let normal = [makeSwiftTermColor(from: theme.surfaceWindow)]
            + chromatic
            + [makeSwiftTermColor(from: theme.textSecondary)]
        let bright = [makeSwiftTermColor(from: theme.textMuted)]
            + chromatic
            + [makeSwiftTermColor(from: theme.textPrimary)]
        return normal + bright
    }

    private static func makeSwiftTermColor(from color: SwiftUI.Color) -> SwiftTerm.Color {
        let srgb = resolvedSRGBColor(color)
        var red: CGFloat = TerminalRuntimeTokens.minChannel
        var green: CGFloat = TerminalRuntimeTokens.minChannel
        var blue: CGFloat = TerminalRuntimeTokens.minChannel
        var alpha: CGFloat = TerminalRuntimeTokens.maxChannel
        // Безопасно: передаём адреса локальных CGFloat-переменных для извлечения RGBA-компонент.
        unsafe srgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return SwiftTerm.Color(
            red: scaledChannel(red),
            green: scaledChannel(green),
            blue: scaledChannel(blue)
        )
    }

    private static func resolvedSRGBColor(_ color: SwiftUI.Color) -> NSColor {
        let nsColor = NSColor(color)
        return nsColor.usingColorSpace(.sRGB) ?? nsColor
    }

    private static func scaledChannel(_ component: CGFloat) -> UInt16 {
        let clamped = min(TerminalRuntimeTokens.maxChannel, max(TerminalRuntimeTokens.minChannel, component))
        return UInt16((clamped * TerminalRuntimeTokens.colorChannelScale).rounded())
    }
}

struct TerminalSurfaceRepresentable: NSViewRepresentable {
    let controller: TerminalSessionController
    let theme: ThemePalette

    func makeNSView(context: Context) -> TerminalHostNSView {
        let hostView = TerminalHostNSView()
        hostView.attachIfNeeded(controller: controller, theme: theme)
        return hostView
    }

    func updateNSView(_ nsView: TerminalHostNSView, context: Context) {
        nsView.attachIfNeeded(controller: controller, theme: theme)
    }
}

final class TerminalHostNSView: NSView {
    private weak var hostedTerminalView: LocalProcessTerminalView?
    private weak var hostedController: TerminalSessionController?
    private var lastAppliedThemeID: String?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        nil
    }

    func attachIfNeeded(controller: TerminalSessionController, theme: ThemePalette) {
        hostedController = controller
        let terminalView = controller.terminalView
        if terminalView.accessibilityIdentifier() != AppAccessibilityIDs.Terminal.surface {
            terminalView.setAccessibilityIdentifier(AppAccessibilityIDs.Terminal.surface)
        }

        if hostedTerminalView !== terminalView || lastAppliedThemeID != theme.id {
            lastAppliedThemeID = theme.id
            TerminalThemeAdapter.apply(theme: theme, to: terminalView)
        }

        // Безопасно: проверяем текущего родителя NSView без удержания слабой/небезопасной ссылки.
        let currentSuperview = unsafe terminalView.superview
        if hostedTerminalView !== terminalView || currentSuperview !== self {
            subviews.forEach { $0.removeFromSuperview() }
            terminalView.removeFromSuperview()
            terminalView.frame = bounds
            terminalView.autoresizingMask = [.width, .height]
            addSubview(terminalView)
            hostedTerminalView = terminalView
        }
        applyPendingFocusIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyPendingFocusIfNeeded()
    }

    override func layout() {
        super.layout()
        if let hostedTerminalView, hostedTerminalView.frame != bounds {
            hostedTerminalView.frame = bounds
        }
    }

    private func applyPendingFocusIfNeeded() {
        // Безопасно: NSView.window помечено unowned(unsafe) в AppKit SDK (SE-0458).
        guard unsafe window != nil,
              let controller = hostedController,
              TerminalSessionPool.shared.consumePendingFocus(for: controller.sessionID) else {
            return
        }
        controller.focus()
    }
}
