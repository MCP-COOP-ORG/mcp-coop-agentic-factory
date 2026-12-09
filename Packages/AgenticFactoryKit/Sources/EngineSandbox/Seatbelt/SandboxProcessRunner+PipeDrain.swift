// ABOUTME: EngineSandbox/Seatbelt/SandboxProcessRunner+PipeDrain.swift
// ROLE: Неблокирующее чтение stdout/stderr через serial DispatchSourceRead с детерминированным дренированием хвостов вне Mutex.
// BOUNDARIES: Запрещено вызывать блокирующий readToEnd() под Mutex; закрытие FD выполняется строго после отмены DispatchSourceRead.
// CONTEXT: Выделенное расширение SandboxProcessRunner в модуле EngineSandbox (Seatbelt).

import Darwin
import Domain
import Foundation

extension SandboxProcessRunner {
    // MARK: - Потоковые DispatchSourceRead без гонки с завершением процесса

    func installPipeHandlers(
        stdoutHandle: FileHandle,
        stderrHandle: FileHandle,
        pipeQueue: DispatchQueue,
        maxOutputBytes: Int,
        state: CaptureStateBox
    ) {
        let outSource = makeReadSource(
            for: stdoutHandle,
            toStdout: true,
            queue: pipeQueue,
            maxOutputBytes: maxOutputBytes,
            state: state
        )
        let errSource = makeReadSource(
            for: stderrHandle,
            toStdout: false,
            queue: pipeQueue,
            maxOutputBytes: maxOutputBytes,
            state: state
        )
        state.mutex.withLock { locked in
            locked.stdoutReadSource = outSource
            locked.stderrReadSource = errSource
        }
        outSource?.resume()
        errSource?.resume()
    }

    private func makeReadSource(
        for handle: FileHandle,
        toStdout: Bool,
        queue: DispatchQueue,
        maxOutputBytes: Int,
        state: CaptureStateBox
    ) -> (any DispatchSourceRead)? {
        let fileDescriptor = handle.fileDescriptor
        guard fileDescriptor >= 0 else { return nil }
        Self.setNonBlocking(fileDescriptor)
        let source = DispatchSource.makeReadSource(fileDescriptor: fileDescriptor, queue: queue)
        source.setEventHandler {
            let (chunk, reachedEOF) = Self.readNonBlocking(
                fileDescriptor: fileDescriptor,
                maxBytes: maxOutputBytes,
                allowShortWait: false
            )
            state.mutex.withLock { locked in
                if !chunk.isEmpty {
                    Self.appendChunk(chunk, toStdout: toStdout, maxOutputBytes: maxOutputBytes, state: &locked)
                }
                if reachedEOF {
                    if toStdout {
                        locked.stdoutReachedEOF = true
                    } else {
                        locked.stderrReachedEOF = true
                    }
                }
            }
            if reachedEOF {
                source.cancel()
            }
        }
        source.setCancelHandler {
            try? handle.close()
        }
        return source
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

    // MARK: - Синхронизированный drain хвостов вне Mutex и безопасное закрытие FD

    static func completeProcessAfterExit(exitCode: Int32, context: ProcessLaunchContext) {
        let (outTail, errTail) = context.pipeQueue.sync { () -> (Data, Data) in
            let (didTimeout, outEOF, errEOF) = context.state.mutex.withLock {
                ($0.didTimeout, $0.stdoutReachedEOF, $0.stderrReachedEOF)
            }
            let stdoutTail = outEOF
                ? Data()
                : readNonBlocking(
                    fileDescriptor: context.stdoutHandle.fileDescriptor,
                    maxBytes: context.maxOutputBytes,
                    allowShortWait: !didTimeout
                ).data
            let stderrTail = errEOF
                ? Data()
                : readNonBlocking(
                    fileDescriptor: context.stderrHandle.fileDescriptor,
                    maxBytes: context.maxOutputBytes,
                    allowShortWait: !didTimeout
                ).data
            cancelPipeReadSources(state: context.state)
            return (stdoutTail, stderrTail)
        }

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
        context.pipeQueue.sync {
            cancelPipeReadSources(state: context.state)
        }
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

    private static func cancelPipeReadSources(state: CaptureStateBox) {
        let (outSource, errSource) = state.mutex.withLock { locked -> (
            any DispatchSourceRead?,
            any DispatchSourceRead?
        ) in
            let sources = (locked.stdoutReadSource, locked.stderrReadSource)
            locked.stdoutReadSource = nil
            locked.stderrReadSource = nil
            return sources
        }
        outSource?.cancel()
        errSource?.cancel()
    }

    private static func setNonBlocking(_ fileDescriptor: Int32) {
        let flags = fcntl(fileDescriptor, F_GETFL)
        if flags >= 0 {
            _ = fcntl(fileDescriptor, F_SETFL, flags | O_NONBLOCK)
        }
    }

    private static func readNonBlocking(
        fileDescriptor: Int32,
        maxBytes: Int,
        allowShortWait: Bool
    ) -> (data: Data, reachedEOF: Bool) {
        guard fileDescriptor >= 0 else { return (Data(), true) }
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
                return (collected, true)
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
        return (collected, false)
    }
}
