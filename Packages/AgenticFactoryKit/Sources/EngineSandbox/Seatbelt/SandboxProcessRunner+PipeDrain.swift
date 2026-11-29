// ABOUTME: EngineSandbox/Seatbelt/SandboxProcessRunner+PipeDrain.swift
// ROLE: Неблокирующее чтение stdout/stderr с защитой от EOF busy-spin и ограниченным дренированием хвостов вне Mutex.
// BOUNDARIES: Запрещено вызывать блокирующий readToEnd() под Mutex; все файловые дескрипторы закрываются явно.
// CONTEXT: Выделенное расширение SandboxProcessRunner в модуле EngineSandbox (Seatbelt).

import Darwin
import Domain
import Foundation

extension SandboxProcessRunner {
    // MARK: - Потоковые обработчики pipe без EOF busy-spin

    func installPipeHandlers(
        stdoutHandle: FileHandle,
        stderrHandle: FileHandle,
        maxOutputBytes: Int,
        state: CaptureStateBox
    ) {
        stdoutHandle.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            state.mutex.withLock { locked in
                Self.appendChunk(chunk, toStdout: true, maxOutputBytes: maxOutputBytes, state: &locked)
            }
        }
        stderrHandle.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            state.mutex.withLock { locked in
                Self.appendChunk(chunk, toStdout: false, maxOutputBytes: maxOutputBytes, state: &locked)
            }
        }
    }

    static func appendChunk(
        _ chunk: Data,
        toStdout: Bool,
        maxOutputBytes: Int,
        state: inout CaptureState
    ) {
        guard !state.isClosed, !chunk.isEmpty else { return }
        let remaining = max(0, maxOutputBytes - state.totalCapturedBytes)
        guard remaining > 0 else {
            state.wasOutputTruncated = true
            return
        }
        let slice = chunk.count > remaining ? chunk.prefix(remaining) : chunk[...]
        if chunk.count > remaining {
            state.wasOutputTruncated = true
        }
        if toStdout {
            state.stdout.append(contentsOf: slice)
        } else {
            state.stderr.append(contentsOf: slice)
        }
        state.totalCapturedBytes += slice.count
    }

    // MARK: - Ограниченный drain хвостов вне Mutex и явное закрытие FD

    static func completeProcessAfterExit(exitCode: Int32, context: ProcessLaunchContext) {
        context.stdoutHandle.readabilityHandler = nil
        context.stderrHandle.readabilityHandler = nil

        let didTimeout = context.state.mutex.withLock { $0.didTimeout }
        let outTail = drainTailSafely(
            from: context.stdoutHandle,
            maxBytes: context.maxOutputBytes,
            allowShortWait: !didTimeout
        )
        let errTail = drainTailSafely(
            from: context.stderrHandle,
            maxBytes: context.maxOutputBytes,
            allowShortWait: !didTimeout
        )

        let cont = context.state.mutex.withLock { locked -> CheckedContinuation<
            Result<Int32, SandboxExecutionError>,
            Never
        >? in
            if !locked.isClosed {
                if !outTail.isEmpty {
                    appendChunk(outTail, toStdout: true, maxOutputBytes: context.maxOutputBytes, state: &locked)
                }
                if !errTail.isEmpty {
                    appendChunk(errTail, toStdout: false, maxOutputBytes: context.maxOutputBytes, state: &locked)
                }
                locked.isClosed = true
            }
            defer { locked.continuation = nil }
            return locked.continuation
        }
        cont?.resume(returning: .success(exitCode))
    }

    static func handleProcessLaunchFailure(_ error: any Error, context: ProcessLaunchContext) {
        context.stdoutHandle.readabilityHandler = nil
        context.stderrHandle.readabilityHandler = nil
        try? context.stdoutHandle.close()
        try? context.stderrHandle.close()
        let cont = context.state.mutex.withLock { locked -> CheckedContinuation<
            Result<Int32, SandboxExecutionError>,
            Never
        >? in
            locked.isClosed = true
            locked.exitSource = nil
            defer { locked.continuation = nil }
            return locked.continuation
        }
        cont?.resume(returning: .failure(.processLaunchFailed(reason: error.localizedDescription)))
    }

    private static func drainTailSafely(
        from handle: FileHandle,
        maxBytes: Int,
        allowShortWait: Bool
    ) -> Data {
        defer { try? handle.close() }
        let fileDescriptor = handle.fileDescriptor
        guard fileDescriptor >= 0 else { return Data() }

        let flags = fcntl(fileDescriptor, F_GETFL)
        if flags >= 0 {
            _ = fcntl(fileDescriptor, F_SETFL, flags | O_NONBLOCK)
        }

        var collected = Data()
        var buffer = [UInt8](repeating: 0, count: SandboxTokens.pipeDrainChunkBytes)
        let byteCap = max(SandboxTokens.pipeDrainChunkBytes, maxBytes)

        while collected.count < byteCap {
            // Локальный буфер фиксированной длины передаётся синхронно в Darwin.read.
            let bytesRead = unsafe Darwin.read(fileDescriptor, &buffer, buffer.count)
            if bytesRead > 0 {
                collected.append(contentsOf: buffer[..<bytesRead])
                continue
            }
            if bytesRead == 0 {
                break
            }
            if errno == EINTR {
                continue
            }
            if errno == EAGAIN || errno == EWOULDBLOCK, allowShortWait {
                var descriptor = pollfd(fd: fileDescriptor, events: Int16(POLLIN), revents: 0)
                // Локальная структура pollfd передаётся синхронно в Darwin.poll с жёстким коротким таймаутом.
                let pollResult = unsafe Darwin.poll(&descriptor, 1, SandboxTokens.pipeDrainGraceMilliseconds)
                if pollResult > 0, (descriptor.revents & Int16(POLLIN)) != 0 {
                    continue
                }
            }
            break
        }
        return collected
    }
}
