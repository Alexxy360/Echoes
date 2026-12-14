import Testing

@testable import EchoesCloudKit

@MainActor private final class StartupWorkEvent {
    private var signaled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        guard !signaled else { return }
        signaled = true
        let pending = waiters
        waiters = []
        for waiter in pending { waiter.resume() }
    }

    func wait() async {
        if signaled { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

/// Deliberately ignores cancellation until released, like a native provider already awaiting I/O.
@MainActor private final class StartupWorkGate {
    let entered = StartupWorkEvent()
    let released = StartupWorkEvent()

    func hold() async {
        entered.signal()
        await released.wait()
    }
}

private enum StartupProviderFailure: Error { case unavailable }

@Test @MainActor func startupWorkReturnsResultAndClearsRunning() async throws {
    let work = GatewayStartupWork()
    #expect(!work.isRunning)
    let value = try await work.run {
        #expect(work.isRunning)
        return 42
    }
    #expect(value == 42 && !work.isRunning)
}

@Test @MainActor func startupReplacementWaitsForCanceledProviderToDrain() async throws {
    let work = GatewayStartupWork()
    let firstGate = StartupWorkGate()
    let secondGate = StartupWorkGate()
    let replacementRequested = StartupWorkEvent()
    var replacementStarted = false
    let first = Task {
        try await work.run {
            await firstGate.hold()
            return "old"
        }
    }
    await firstGate.entered.wait()
    let second = Task {
        try await work.run(isCurrent: {
            replacementRequested.signal()
            return true
        }) {
            replacementStarted = true
            #expect(!Task.isCancelled)
            await secondGate.hold()
            return "new"
        }
    }
    await replacementRequested.wait()
    #expect(work.isRunning && !replacementStarted)
    firstGate.released.signal()
    await secondGate.entered.wait()
    await #expect(throws: CancellationError.self) { try await first.value }
    #expect(work.isRunning)
    // An old caller's later cancellation cannot target the replacement task.
    first.cancel()
    secondGate.released.signal()
    #expect(try await second.value == "new")
    #expect(!work.isRunning)
}

@Test @MainActor func startupCanceledQueuedCallerDoesNotCancelItsSuccessor() async throws {
    let work = GatewayStartupWork()
    let firstGate = StartupWorkGate()
    let middleRequested = StartupWorkEvent()
    let lastRequested = StartupWorkEvent()
    let lastGate = StartupWorkGate()
    var middleStarted = false
    var lastStarted = false
    let first = Task {
        try await work.run { await firstGate.hold() }
    }
    await firstGate.entered.wait()
    let middle = Task {
        try await work.run(isCurrent: {
            middleRequested.signal()
            return true
        }) {
            middleStarted = true
        }
    }
    await middleRequested.wait()
    middle.cancel()
    let last = Task {
        try await work.run(isCurrent: {
            lastRequested.signal()
            return true
        }) {
            lastStarted = true
            #expect(!Task.isCancelled)
            await lastGate.hold()
            return 7
        }
    }
    await lastRequested.wait()
    #expect(work.isRunning && !middleStarted && !lastStarted)
    firstGate.released.signal()
    await lastGate.entered.wait()
    await #expect(throws: CancellationError.self) { try await first.value }
    await #expect(throws: CancellationError.self) { try await middle.value }
    #expect(work.isRunning && !middleStarted)
    lastGate.released.signal()
    #expect(try await last.value == 7)
    #expect(!work.isRunning)
}

@Test @MainActor func startupInvalidationRejectsLateSuccessWithoutReleasingSlotEarly() async throws {
    let work = GatewayStartupWork()
    let gate = StartupWorkGate()
    let attempt = Task {
        try await work.run {
            await gate.hold()
            return "late"
        }
    }
    await gate.entered.wait()
    work.invalidate()
    #expect(work.isRunning)
    gate.released.signal()
    await #expect(throws: CancellationError.self) { try await attempt.value }
    #expect(!work.isRunning)
}

@Test(arguments: [false, true]) @MainActor
func startupAuthorizationChangeRejectsLateProviderResult(providerFails: Bool) async throws {
    let work = GatewayStartupWork()
    let gate = StartupWorkGate()
    var authorized = true
    let attempt = Task {
        try await work.run(isCurrent: { authorized }) {
            await gate.hold()
            if providerFails { throw StartupProviderFailure.unavailable }
            return 5
        }
    }
    await gate.entered.wait()
    authorized = false
    gate.released.signal()
    await #expect(throws: CancellationError.self) { try await attempt.value }
    #expect(!work.isRunning)
}

@Test @MainActor func startupCallerCancellationWaitsForItsProviderToDrain() async throws {
    let work = GatewayStartupWork()
    let gate = StartupWorkGate()
    let attempt = Task {
        try await work.run {
            await gate.hold()
            return "canceled"
        }
    }
    await gate.entered.wait()
    attempt.cancel()
    #expect(work.isRunning)
    gate.released.signal()
    await #expect(throws: CancellationError.self) { try await attempt.value }
    #expect(!work.isRunning)
}

@Test @MainActor func startupCurrentProviderFailureRemainsVisible() async throws {
    let work = GatewayStartupWork()
    await #expect(throws: StartupProviderFailure.unavailable) {
        try await work.run { throw StartupProviderFailure.unavailable }
    }
    #expect(!work.isRunning)
}

@Test @MainActor func startupAlreadyCanceledCallerCannotReplaceCurrentWork() async throws {
    let work = GatewayStartupWork()
    let gate = StartupWorkGate()
    let releaseCanceledCaller = StartupWorkEvent()
    var canceledOperationStarted = false
    let active = Task {
        try await work.run {
            await gate.hold()
            return 3
        }
    }
    await gate.entered.wait()
    let canceled = Task {
        await releaseCanceledCaller.wait()
        return try await work.run {
            canceledOperationStarted = true
        }
    }
    canceled.cancel()
    releaseCanceledCaller.signal()
    await #expect(throws: CancellationError.self) { try await canceled.value }
    #expect(work.isRunning && !canceledOperationStarted)
    gate.released.signal()
    #expect(try await active.value == 3)
    #expect(!work.isRunning)
}
