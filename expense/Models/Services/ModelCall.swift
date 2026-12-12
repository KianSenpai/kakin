//  ModelCall.swift
//  expense

import Foundation

/// Runs a model request with a hard time limit.
nonisolated enum ModelCall {
    /// Returns nil on timeout or cancellation without waiting for `operation`.
    /// A late request is left to finish rather than cancelled mid-flight.
    static func run<T: Sendable>(
        timeout: Duration,
        operation: @escaping @Sendable () async -> T?
    ) async -> T? {
        let gate = Gate<T>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
                gate.install(continuation)
                let timer = Task {
                    try? await Task.sleep(for: timeout)
                    gate.finish(nil)
                }
                Task {
                    gate.finish(await operation())
                    timer.cancel()
                }
            }
        } onCancel: {
            gate.finish(nil)
        }
    }

    private final class Gate<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Never>?
        private var finished = false
        private var value: T?

        func install(_ continuation: CheckedContinuation<T?, Never>) {
            lock.lock()
            if finished {
                let result = value
                lock.unlock()
                continuation.resume(returning: result)
            } else {
                self.continuation = continuation
                lock.unlock()
            }
        }

        func finish(_ result: T?) {
            lock.lock()
            guard !finished else { lock.unlock(); return }
            finished = true
            value = result
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(returning: result)
        }
    }
}
