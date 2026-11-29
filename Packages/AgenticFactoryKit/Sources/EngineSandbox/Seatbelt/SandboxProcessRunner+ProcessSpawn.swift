// ABOUTME: EngineSandbox/Seatbelt/SandboxProcessRunner+ProcessSpawn.swift
// ROLE: Запуск дочерних процессов через posix_spawn с POSIX_SPAWN_SETPGROUP, мониторинг выхода и teardown групп процессов.
// BOUNDARIES: Локализованный unsafe строго для C-вызовов posix_spawn/waitpid/kill; запрещён блокирующий I/O под Mutex.
// CONTEXT: Выделенное расширение SandboxProcessRunner в модуле EngineSandbox (Seatbelt).

import Darwin
import Domain
import Foundation

extension SandboxProcessRunner {
    // MARK: - Таймаут и принудительное завершение процесс-группы

    func scheduleTimeoutTask(
        timeoutDuration: Duration,
        state: CaptureStateBox
    ) -> Task<Void, Never> {
        Task.detached {
            try? await Task.sleep(for: timeoutDuration)
            guard !Task.isCancelled else { return }
            let isAlreadyClosed = state.mutex.withLock { locked -> Bool in
                if locked.isClosed {
                    return true
                }
                locked.didTimeout = true
                return false
            }
            guard !isAlreadyClosed else { return }
            await Self.terminateProcessGroup(state: state)
        }
    }

    static func terminateProcessGroup(state: CaptureStateBox) async {
        let (pid, pgid, isClosed) = state.mutex.withLock {
            ($0.processID, $0.processGroupID, $0.isClosed)
        }
        guard pid > 0, !isClosed else { return }

        if pgid > 0 {
            _ = Darwin.kill(-pgid, SIGTERM)
        } else {
            _ = Darwin.kill(pid, SIGTERM)
        }

        if #available(macOS 27.0, *) {
            await withTaskCancellationShield {
                try? await Task.sleep(for: .milliseconds(SandboxTokens.processTerminationGraceMilliseconds))
            }
        } else {
            await Task.detached {
                try? await Task.sleep(for: .milliseconds(SandboxTokens.processTerminationGraceMilliseconds))
            }.value
        }

        let stillOpen = state.mutex.withLock { !$0.isClosed }
        guard stillOpen else { return }
        if pgid > 0 {
            _ = Darwin.kill(-pgid, SIGKILL)
        }
        _ = Darwin.kill(pid, SIGKILL)
    }

    // MARK: - Запуск через posix_spawn с атомарным POSIX_SPAWN_SETPGROUP

    func launchAndAwaitProcess(
        spec: SpawnSpecification,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        context: ProcessLaunchContext
    ) async -> Result<Int32, SandboxExecutionError> {
        await withCheckedContinuation { continuation in
            let cancelledBeforeSpawn = context.state.mutex.withLock { state -> Bool in
                state.continuation = continuation
                return state.isCancelled || Task.isCancelled
            }
            if cancelledBeforeSpawn {
                Self.cleanupPipesAfterSpawnFailure(
                    stdoutPipe: stdoutPipe,
                    stderrPipe: stderrPipe,
                    stdinPipe: context.stdinPipe
                )
                Self.handleProcessLaunchFailure(CancellationError(), context: context)
                return
            }
            do {
                let pid = try Self.spawnPosixProcess(
                    spec: spec,
                    stdoutPipe: stdoutPipe,
                    stderrPipe: stderrPipe,
                    stdinPipe: context.stdinPipe
                )
                let cancelledDuringSpawn = context.state.mutex.withLock { state -> Bool in
                    state.processID = pid
                    state.processGroupID = pid
                    return state.isCancelled || Task.isCancelled
                }
                Self.closeChildPipeEndsInParent(
                    stdoutPipe: stdoutPipe,
                    stderrPipe: stderrPipe,
                    stdinPipe: context.stdinPipe
                )
                Self.writeStdinPayloadIfPresent(context.stdinPayload, stdinPipe: context.stdinPipe)
                Self.installExitMonitor(pid: pid, context: context)
                if cancelledDuringSpawn {
                    Task.detached {
                        await Self.terminateProcessGroup(state: context.state)
                    }
                }
            } catch {
                Self.cleanupPipesAfterSpawnFailure(
                    stdoutPipe: stdoutPipe,
                    stderrPipe: stderrPipe,
                    stdinPipe: context.stdinPipe
                )
                Self.handleProcessLaunchFailure(error, context: context)
            }
        }
    }

    private static func spawnPosixProcess(
        spec: SpawnSpecification,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        stdinPipe: Pipe?
    ) throws -> pid_t {
        var fileActions: posix_spawn_file_actions_t?
        // Инициализация, настройка и уничтожение posix_spawn_file_actions_t выполняются синхронно в рамках этого
        // вызова.
        let initActionsStatus = unsafe posix_spawn_file_actions_init(&fileActions)
        guard initActionsStatus == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: initActionsStatus) ?? .ENOMEM)
        }
        defer { _ = unsafe posix_spawn_file_actions_destroy(&fileActions) }

        try unsafe configureFileActions(
            &fileActions,
            workingDirectoryPath: spec.workingDirectoryPath,
            stdoutPipe: stdoutPipe,
            stderrPipe: stderrPipe,
            stdinPipe: stdinPipe
        )

        var attributes: posix_spawnattr_t?
        // Инициализация, установка флага POSIX_SPAWN_SETPGROUP и очистка posix_spawnattr_t строго локализованы.
        let initAttrStatus = unsafe posix_spawnattr_init(&attributes)
        guard initAttrStatus == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: initAttrStatus) ?? .ENOMEM)
        }
        defer { _ = unsafe posix_spawnattr_destroy(&attributes) }

        _ = unsafe posix_spawnattr_setflags(
            &attributes,
            Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)
        )
        _ = unsafe posix_spawnattr_setpgroup(&attributes, 0)

        return try unsafe spawnWithDuplicatedCStrings(
            executablePath: spec.executablePath,
            arguments: spec.arguments,
            environment: spec.environment,
            fileActions: &fileActions,
            attributes: &attributes
        )
    }

    private static func spawnWithDuplicatedCStrings(
        executablePath: String,
        arguments: [String],
        environment: [String: String],
        fileActions: inout posix_spawn_file_actions_t?,
        attributes: inout posix_spawnattr_t?
    ) throws -> pid_t {
        let envStrings = environment.map { "\($0.key)=\($0.value)" }
        let argvBuffer = unsafe allocateNullTerminatedCStrings(arguments)
        let envpBuffer = unsafe allocateNullTerminatedCStrings(envStrings)
        defer {
            unsafe freeNullTerminatedCStrings(argvBuffer, count: arguments.count)
            unsafe freeNullTerminatedCStrings(envpBuffer, count: envStrings.count)
        }

        var pid: pid_t = 0
        // Буферы argvBuffer, envpBuffer, fileActions и attributes живут на всём протяжении синхронного вызова
        // posix_spawn.
        let spawnStatus = unsafe posix_spawn(
            &pid,
            executablePath,
            &fileActions,
            &attributes,
            argvBuffer.baseAddress,
            envpBuffer.baseAddress
        )
        guard spawnStatus == 0, pid > 0 else {
            throw NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(spawnStatus),
                userInfo: [NSLocalizedDescriptionKey: unsafe String(cString: strerror(spawnStatus))]
            )
        }
        return pid
    }

    private static func allocateNullTerminatedCStrings(
        _ strings: [String]
    ) -> UnsafeMutableBufferPointer<UnsafeMutablePointer<CChar>?> {
        let buffer = UnsafeMutableBufferPointer<UnsafeMutablePointer<CChar>?>.allocate(
            capacity: strings.count + 1
        )
        for (index, value) in strings.enumerated() {
            unsafe buffer[index] = unsafe strdup(value)
        }
        unsafe buffer[strings.count] = nil
        return unsafe buffer
    }

    private static func freeNullTerminatedCStrings(
        _ buffer: UnsafeMutableBufferPointer<UnsafeMutablePointer<CChar>?>,
        count: Int
    ) {
        for index in 0 ..< count {
            unsafe free(buffer[index])
        }
        unsafe buffer.deallocate()
    }

    private static func configureFileActions(
        _ fileActions: inout posix_spawn_file_actions_t?,
        workingDirectoryPath: String,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        stdinPipe: Pipe?
    ) throws {
        // Все FD и C-строки копируются внутри kernel-структуры posix_spawn_file_actions_t до возврата.
        let chdirStatus = unsafe posix_spawn_file_actions_addchdir(&fileActions, workingDirectoryPath)
        guard chdirStatus == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: chdirStatus) ?? .ENOENT)
        }

        if let stdinPipe {
            let inReadFD = stdinPipe.fileHandleForReading.fileDescriptor
            let inWriteFD = stdinPipe.fileHandleForWriting.fileDescriptor
            _ = unsafe posix_spawn_file_actions_adddup2(&fileActions, inReadFD, STDIN_FILENO)
            _ = unsafe posix_spawn_file_actions_addclose(&fileActions, inReadFD)
            _ = unsafe posix_spawn_file_actions_addclose(&fileActions, inWriteFD)
        } else {
            _ = unsafe posix_spawn_file_actions_addopen(
                &fileActions,
                STDIN_FILENO,
                SandboxTokens.devNullPath,
                O_RDONLY,
                0
            )
        }

        let outReadFD = stdoutPipe.fileHandleForReading.fileDescriptor
        let outWriteFD = stdoutPipe.fileHandleForWriting.fileDescriptor
        _ = unsafe posix_spawn_file_actions_adddup2(&fileActions, outWriteFD, STDOUT_FILENO)
        _ = unsafe posix_spawn_file_actions_addclose(&fileActions, outReadFD)
        _ = unsafe posix_spawn_file_actions_addclose(&fileActions, outWriteFD)

        let errReadFD = stderrPipe.fileHandleForReading.fileDescriptor
        let errWriteFD = stderrPipe.fileHandleForWriting.fileDescriptor
        _ = unsafe posix_spawn_file_actions_adddup2(&fileActions, errWriteFD, STDERR_FILENO)
        _ = unsafe posix_spawn_file_actions_addclose(&fileActions, errReadFD)
        _ = unsafe posix_spawn_file_actions_addclose(&fileActions, errWriteFD)
    }

    private static func installExitMonitor(pid: pid_t, context: ProcessLaunchContext) {
        let source = DispatchSource.makeProcessSource(
            identifier: pid,
            eventMask: .exit,
            queue: processMonitorQueue
        )
        context.state.mutex.withLock { $0.exitSource = source }
        source.setEventHandler {
            reapAndCompleteIfNeeded(pid: pid, waitFlags: 0, context: context)
        }
        source.resume()
        reapAndCompleteIfNeeded(pid: pid, waitFlags: WNOHANG, context: context)
    }

    private static func reapAndCompleteIfNeeded(pid: pid_t, waitFlags: Int32, context: ProcessLaunchContext) {
        let alreadyReaped = context.state.mutex.withLock { $0.didReap }
        guard !alreadyReaped else { return }

        var rawStatus: Int32 = 0
        var waitedPID: pid_t = 0
        repeat {
            // Указатель на локальный Int32 передаётся синхронно на время вызова waitpid; повторяем при EINTR.
            waitedPID = unsafe Darwin.waitpid(pid, &rawStatus, waitFlags)
        } while waitedPID == -1 && errno == EINTR
        guard waitedPID == pid else {
            return
        }

        let exitSourceToCancel: any DispatchSourceProcess? = context.state.mutex.withLock { locked in
            guard !locked.didReap else { return nil }
            locked.didReap = true
            let source = locked.exitSource
            locked.exitSource = nil
            return source
        }
        exitSourceToCancel?.cancel()

        let exitCode = decodeExitStatus(rawStatus)
        completeProcessAfterExit(exitCode: exitCode, context: context)
    }

    private static func decodeExitStatus(_ rawStatus: Int32) -> Int32 {
        let signalBits = rawStatus & SandboxTokens.posixWaitStatusMask
        if signalBits == 0 {
            return (rawStatus >> SandboxTokens.posixWaitExitShiftBits) & SandboxTokens.posixWaitExitByteMask
        }
        return SandboxTokens.posixWaitSignalExitBase + signalBits
    }

    private static func closeChildPipeEndsInParent(stdoutPipe: Pipe, stderrPipe: Pipe, stdinPipe: Pipe?) {
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()
        if let stdinPipe {
            try? stdinPipe.fileHandleForReading.close()
        }
    }

    private static func cleanupPipesAfterSpawnFailure(stdoutPipe: Pipe, stderrPipe: Pipe, stdinPipe: Pipe?) {
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()
        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()
        if let stdinPipe {
            try? stdinPipe.fileHandleForReading.close()
            try? stdinPipe.fileHandleForWriting.close()
        }
    }

    private static func writeStdinPayloadIfPresent(_ payload: Data?, stdinPipe: Pipe?) {
        guard let writeHandle = stdinPipe?.fileHandleForWriting else { return }
        guard let payload, !payload.isEmpty else {
            try? writeHandle.close()
            return
        }
        pipeDrainQueue.async {
            try? writeHandle.write(contentsOf: payload)
            try? writeHandle.close()
        }
    }
}
