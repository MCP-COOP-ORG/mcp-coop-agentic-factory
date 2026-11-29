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

    init(
        sessionID: UUID,
        workingDirectoryPath: String,
        autoStartProcess: Bool,
        onCommandSubmitted: (() -> Void)? = nil
    ) {
        self.sessionID = sessionID
        self.workingDirectoryPath = Self.normalizedPath(workingDirectoryPath)
        self.autoStartProcess = autoStartProcess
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
        if isShellRunning {
            terminalView.process?.terminate()
            isShellRunning = false
        }
        startShellIfNeeded()
    }

    func terminateProcess() {
        isTerminatedIntentionally = true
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
        isShellRunning = false
        guard !isTerminatedIntentionally, autoStartProcess else { return }
        startShellIfNeeded()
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
    @ObservationIgnored private var controllersBySessionID: [UUID: TerminalSessionController] = [:]

    init(autoStartProcesses: Bool = !TerminalRuntimeTokens.isNonInteractiveHostProcess) {
        self.autoStartProcesses = autoStartProcesses
    }

    /// Закрывает PTY-процесс и удаляет контроллер терминала для удалённой или закрытой сессии.
    package func evictSession(_ sessionID: UUID) {
        activeSessionIDs.remove(sessionID)
        if let controller = controllersBySessionID.removeValue(forKey: sessionID) {
            controller.terminateProcess()
        }
    }

    /// Завершает PTY-процессы всех активных терминальных сессий и полностью очищает пул.
    package func evictAll() {
        for controller in controllersBySessionID.values {
            controller.terminateProcess()
        }
        controllersBySessionID.removeAll()
        activeSessionIDs.removeAll()
    }

    func existingController(for sessionID: UUID) -> TerminalSessionController? {
        controllersBySessionID[sessionID]
    }

    func controller(for sessionID: UUID, workingDirectoryPath: String) -> TerminalSessionController {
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
        return created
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
    }

    override func layout() {
        super.layout()
        if let hostedTerminalView, hostedTerminalView.frame != bounds {
            hostedTerminalView.frame = bounds
        }
    }
}
