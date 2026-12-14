import Foundation
import Observation

/// Serializes startup attempts, including providers that return only after cancellation.
/// The owner must invalidate when its presentation or authorization lifetime ends.
@MainActor @Observable public final class GatewayStartupWork {
    private struct Request {
        let id: UUID
        let cancel: @Sendable () -> Void
        let drained: Task<Void, Never>
    }

    public private(set) var isRunning = false
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var request: Request?

    public init() {}

    /// Revokes delivery immediately, but retains the slot until the provider returns.
    public func invalidate() {
        generation = UUID()
        request?.cancel()
    }

    /// Replaces earlier work after it drains. Superseded, invalidated, or canceled callers
    /// receive CancellationError. Mutations inside operation still need their own scope guards.
    public func run<Value: Sendable>(
        isCurrent: @escaping @MainActor () -> Bool = { true },
        operation: @escaping @MainActor () async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        guard isCurrent() else { throw CancellationError() }
        try Task.checkCancellation()

        let previous = request
        previous?.cancel()
        let id = UUID()
        generation = id
        isRunning = true

        let task = Task<Value, any Error> { @MainActor [weak self] in
            await previous?.drained.value
            guard let self else { throw CancellationError() }
            try self.check(id, isCurrent: isCurrent)
            let value = try await operation()
            try self.check(id, isCurrent: isCurrent)
            return value
        }
        let drained = Task { _ = await task.result }
        request = Request(id: id, cancel: { task.cancel() }, drained: drained)
        defer {
            if request?.id == id {
                request = nil
                isRunning = false
            }
        }

        do {
            let value = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                // Capture this task, never the owner's potentially newer request.
                task.cancel()
            }
            try check(id, isCurrent: isCurrent)
            return value
        } catch {
            // A late provider error must not escape a revoked authorization lifetime either.
            try check(id, isCurrent: isCurrent)
            throw error
        }
    }

    private func check(_ id: UUID, isCurrent: @MainActor () -> Bool) throws {
        try Task.checkCancellation()
        guard generation == id, isCurrent(), generation == id else { throw CancellationError() }
        try Task.checkCancellation()
    }
}
