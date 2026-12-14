import AuthenticationServices
import CloudKit
import Foundation
import Testing

@testable import EchoesCloudKit

private let warmNow = Date(timeIntervalSince1970: 1_800_000_000)
private let warmAccountID = "40000000-0000-4000-8000-000000000001"

@MainActor private final class WarmEvent {
    private(set) var signaled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func signal() {
        guard !signaled else { return }
        signaled = true
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume() }
    }
    func wait() async {
        if signaled { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}
@MainActor private final class WarmGate {
    let entered = WarmEvent()
    let released = WarmEvent()
    func hold() async { entered.signal(); await released.wait() }
}
private final class WarmStorage: GatewaySessionStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var value: Data?
    func read() throws -> Data? { lock.withLock { value } }
    func write(_ value: Data) throws { lock.withLock { self.value = value } }
}
private final class WarmClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value = warmNow
    func now() -> Date { lock.withLock { value } }
    func advance(_ seconds: TimeInterval) { lock.withLock { value += seconds } }
}
private actor WarmAPI: GatewayAuthenticationAPI {
    nonisolated let origin = "https://warm.example.invalid"
    let clock: WarmClock
    var logins = 0, statuses = 0, renewals = 0, logouts = 0
    var nextStatusGate: WarmGate?
    var nextRenewalGate: WarmGate?
    var statusAccountID = warmAccountID
    private var pairs: [String: GatewaySessionPair] = [:]
    init(clock: WarmClock) { self.clock = clock }
    func holdStatus(_ gate: WarmGate) { nextStatusGate = gate }
    func holdRenewal(_ gate: WarmGate) { nextRenewalGate = gate }
    func useOtherAccount() { statusAccountID = "40000000-0000-4000-8000-000000000002" }
    private func pair(_ suffix: String) throws -> GatewaySessionPair {
        let result = GatewaySessionPair(
            protocolVersion: 1, accountID: warmAccountID,
            sessionToken: try GatewaySecret("warm-access-" + suffix),
            expiresAt: Int(clock.now().timeIntervalSince1970) + 600,
            renewalToken: try GatewaySecret("warm-renewal-" + suffix),
            renewalExpiresAt: Int(warmNow.timeIntervalSince1970) + 3600)
        pairs[result.sessionToken.value] = result
        return result
    }
    func challenge(purpose: GatewayChallengePurpose) async throws -> GatewayChallenge {
        .init(protocolVersion: 1, challengeID: UUID().uuidString.lowercased(),
            nonce: try GatewaySecret(String(repeating: "a", count: 43)),
            expiresAt: Int(clock.now().timeIntervalSince1970) + 300)
    }
    func login(challengeID: String, identityToken: GatewaySecret, authorizationCode: GatewaySecret)
        async throws -> GatewaySessionPair
    {
        logins += 1
        return try pair("initial")
    }
    func renew(token: GatewaySecret) async throws -> GatewaySessionPair {
        renewals += 1
        let gate = nextRenewalGate
        nextRenewalGate = nil
        await gate?.hold()
        return try pair("renewed")
    }
    func session(token: GatewaySecret) async throws -> GatewaySessionStatus {
        statuses += 1
        let gate = nextStatusGate
        nextStatusGate = nil
        await gate?.hold()
        guard let pair = pairs[token.value] else { throw GatewayFailure.signInRequired }
        return .init(protocolVersion: 1, accountID: statusAccountID, expiresAt: pair.expiresAt)
    }
    func logout(token: GatewaySecret) async throws { logouts += 1 }
    func logoutAll(token: GatewaySecret) async throws { logouts += 1 }
    func resetSessions(challengeID: String, identityToken: GatewaySecret, expectedAccountID: String?) async throws {}
}
@MainActor private final class WarmCloud: CloudKitAccountSource {
    var status = CloudKitAccountAvailability.available
    var name = "warm-cloud-A"
    var nextAvailabilityGate: WarmGate?
    var nextAvailabilityFailure: CloudKitFailure?
    func availability() async throws -> CloudKitAccountAvailability {
        let gate = nextAvailabilityGate
        nextAvailabilityGate = nil
        let observed = status
        let failure = nextAvailabilityFailure
        nextAvailabilityFailure = nil
        await gate?.hold()
        if let failure { throw failure }
        return observed
    }
    func userRecordName() async throws -> String { name }
}
@MainActor private final class WarmApple: AppleGatewayIdentitySource {
    var state = AppleGatewayCredentialState.authorized
    var nextGate: WarmGate?
    func credentialState(userID: String) async throws -> AppleGatewayCredentialState {
        let gate = nextGate
        nextGate = nil
        await gate?.hold()
        return state
    }
}
@MainActor private final class WarmAuthorizer: AppleGatewayAuthorizer {
    var requests = 0
    func authorize(challenge: GatewayChallenge) async throws -> AppleGatewayProof {
        requests += 1
        return .init(appleUserID: "warm-apple-A", identityToken: try GatewaySecret("warm-identity"),
            authorizationCode: try GatewaySecret("warm-code"))
    }
    func cancel() {}
}
@MainActor private final class WarmPolicy {
    var invalidations = 0
    var keepBackgroundPresence = false
}
@MainActor private struct WarmFixture {
    let clock = WarmClock()
    let storage = WarmStorage()
    let cloud = WarmCloud()
    let apple = WarmApple()
    let authorizer = WarmAuthorizer()
    let center = NotificationCenter()
    let policy = WarmPolicy()
    let api: WarmAPI
    let host: GatewaySignInHost
    let configuration = try! CloudKitConfiguration(containerIdentifier: "iCloud.mpvEcho.Echo", environment: .development)
    init() {
        api = WarmAPI(clock: clock)
        let session = GatewaySessionController(api: api, storage: storage, now: { [clock] in clock.now() })
        host = GatewaySignInHost(api: api, session: session, cloudKitAccount: .init(source: cloud),
            apple: apple, authorizer: authorizer, isEnabled: { true }, now: { [clock] in clock.now() },
            notificationCenter: center, prepareForProtectedDataLoss: { [policy] in policy.keepBackgroundPresence },
            clearDomainState: { [policy] in policy.invalidations += 1 })
    }
    func signIn() async { await host.activate(); await host.signIn() }
}

@Test(arguments: [false, true])
@MainActor func restoredSessionsCheckAppleAndICloudConcurrentlyBeforeGatewayAccess(_ warm: Bool) async throws {
    let f = WarmFixture()
    await f.signIn()
    let previousStatusCalls = await f.api.statuses
    if warm {
        #expect(f.host.pauseCommunityAccess())
    } else {
        f.host.suspend()
    }

    let cloudGate = WarmGate()
    let appleGate = WarmGate()
    f.cloud.nextAvailabilityGate = cloudGate
    f.apple.nextGate = appleGate
    let opening = Task { await f.host.activate() }
    await cloudGate.entered.wait()
    let deadline = ContinuousClock.now.advanced(by: .seconds(2))
    while !appleGate.entered.signaled, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(appleGate.entered.signaled)
    #expect(f.host.communityAuthorization == nil)
    #expect(await f.api.statuses == previousStatusCalls)

    cloudGate.released.signal()
    appleGate.released.signal()
    await opening.value
    #expect(f.host.communityAuthorization != nil)
    #expect(await f.api.statuses == previousStatusCalls + 1)
    f.host.stop()
}

@Test @MainActor func warmPauseRetainsOnlyPresentationScopeAndBlocksEveryAccessBoundary() async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    let scope = try #require(f.host.privateDataScope(configuration: f.configuration))
    let invalidations = f.policy.invalidations
    #expect(f.host.pauseCommunityAccess())
    #expect(f.host.phase == .ready && f.host.isCommunityAccessPaused)
    #expect(f.host.authenticatedIdentity == nil && f.host.communityAuthorization == nil)
    #expect(f.host.privateDataScope(configuration: f.configuration) == nil)
    #expect(f.host.communityPresentationAuthorization == grant)
    #expect(f.host.retainedPrivateDataScope(configuration: f.configuration) == scope)
    #expect(f.policy.invalidations == invalidations)
    await #expect(throws: GatewayFailure.signInRequired) { try await f.host.accessToken() }
    await #expect(throws: GatewayFailure.superseded) { try await f.host.communityAccessToken(for: grant) }
    await #expect(throws: GatewayFailure.superseded) { try await f.host.authorizePrivateWrite(scope) }
    #expect(f.host.communityPresentationAuthorization == grant)
    f.host.stop()
}

@Test @MainActor func protectedDataLossRetainsOnlyAnExplicitlyPreparedPublicationSession() async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    let scope = try #require(f.host.privateDataScope(configuration: f.configuration))
    f.policy.keepBackgroundPresence = true
    #expect(f.host.pauseCommunityAccess())
    f.host.protectedDataWillBecomeUnavailable()
    #expect(f.host.communityPresentationAuthorization == grant)
    #expect(f.host.communityAuthorization == nil)
    await #expect(throws: GatewayFailure.signInRequired) { try await f.host.accessToken() }
    await #expect(throws: GatewayFailure.superseded) { try await f.host.authorizePrivateWrite(scope) }
    f.center.post(name: .CKAccountChanged, object: nil)
    #expect(f.host.communityPresentationAuthorization == nil)
}

@Test @MainActor func protectedDataLossStillInvalidatesInteractiveAndUnarmedSessions() async throws {
    for optedIn in [false, true] {
        let f = WarmFixture()
        await f.signIn()
        #expect(f.host.communityAuthorization != nil)
        f.policy.keepBackgroundPresence = optedIn
        if !optedIn { #expect(f.host.pauseCommunityAccess()) }
        f.host.protectedDataWillBecomeUnavailable()
        #expect(f.host.phase == .suspended && f.host.communityPresentationAuthorization == nil)
    }
}

@Test @MainActor func warmResumeKeepsGrantAndNativeRevisionUntilSameAccountIsFullyValidated() async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    let revision = f.host.cloudKitAccount.identityRevision
    let invalidations = f.policy.invalidations
    #expect(f.host.pauseCommunityAccess())
    let gate = WarmGate()
    await f.api.holdStatus(gate)
    let resume = Task { await f.host.resumeCommunityAccess() }
    await gate.entered.wait()
    #expect(f.host.phase == .ready && f.host.isCommunityAccessPaused)
    #expect(f.host.communityAuthorization == nil && f.host.communityPresentationAuthorization == grant)
    #expect(f.host.cloudKitAccount.identityRevision == revision)
    await f.host.resumeCommunityAccess() // Coalesces without a second restore/status call.
    #expect(await f.api.statuses == 1)
    gate.released.signal()
    await resume.value
    #expect(!f.host.isCommunityAccessPaused && f.host.communityAuthorization == grant)
    #expect(f.host.cloudKitAccount.identityRevision == revision && f.policy.invalidations == invalidations)
    #expect(f.authorizer.requests == 1)
    #expect(await f.api.logins == 1)
    f.host.stop()
}

@Test @MainActor func warmResumeRejectsPrePauseAccessCompletionEvenAfterTheSameGrantReturns() async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    let gate = WarmGate()
    f.apple.nextGate = gate
    let oldAccess = Task { try await f.host.communityAccessToken(for: grant) }
    await gate.entered.wait()
    let invalidations = f.policy.invalidations
    #expect(f.host.pauseCommunityAccess())
    await f.host.resumeCommunityAccess()
    #expect(f.host.communityAuthorization == grant)
    gate.released.signal()
    await #expect(throws: GatewayFailure.superseded) { try await oldAccess.value }
    #expect(f.host.communityAuthorization == grant && f.policy.invalidations == invalidations)
    f.host.stop()
}

@Test @MainActor func warmPauseDuringResumeCannotLetTheOldRestoreClearTheNewGrant() async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    #expect(f.host.pauseCommunityAccess())
    let gate = WarmGate()
    await f.api.holdStatus(gate)
    let oldResume = Task { await f.host.resumeCommunityAccess() }
    await gate.entered.wait()
    #expect(f.host.pauseCommunityAccess())
    await f.host.resumeCommunityAccess()
    #expect(f.host.communityAuthorization == grant)
    gate.released.signal()
    await oldResume.value
    #expect(f.host.communityAuthorization == grant && !f.host.isCommunityAccessPaused)
    f.host.stop()
}

private enum WarmMismatch: CaseIterable, Sendable { case cloudUser, noCloudAccount, appleRevoked, serverAccount }
@Test(arguments: WarmMismatch.allCases) @MainActor
private func warmResumeMismatchHardInvalidatesRetainedPresentation(_ mismatch: WarmMismatch) async throws {
    let f = WarmFixture()
    await f.signIn()
    #expect(f.host.pauseCommunityAccess())
    let invalidations = f.policy.invalidations
    switch mismatch {
    case .cloudUser: f.cloud.name = "warm-cloud-B"
    case .noCloudAccount: f.cloud.status = .noAccount
    case .appleRevoked: f.apple.state = .revoked
    case .serverAccount: await f.api.useOtherAccount()
    }
    await f.host.resumeCommunityAccess()
    #expect(f.host.communityPresentationAuthorization == nil)
    #expect(f.host.retainedPrivateDataScope(configuration: f.configuration) == nil)
    #expect(!f.host.isCommunityAccessPaused && f.policy.invalidations > invalidations)
    f.host.stop()
}

@Test(arguments: [Notification.Name.CKAccountChanged, ASAuthorizationAppleIDProvider.credentialRevokedNotification])
@MainActor func warmPausedIdentityNotificationImmediatelyErasesPresentation(_ notification: Notification.Name) async throws {
    let f = WarmFixture()
    await f.signIn()
    #expect(f.host.pauseCommunityAccess())
    f.center.post(name: notification, object: nil)
    #expect(f.host.communityPresentationAuthorization == nil && f.host.accountID == nil)
    #expect(f.host.retainedPrivateDataScope(configuration: f.configuration) == nil)
    f.host.stop()
}

@Test @MainActor func warmPausedAccountDeletionFencesTheRetainedIdentity() async throws {
    let f = WarmFixture()
    await f.signIn()
    let identity = try #require(f.host.authenticatedIdentity)
    #expect(f.host.pauseCommunityAccess())
    try await f.host.prepareForAccountDeletion(binding: identity.binding, accountID: identity.accountID)
    #expect(f.host.communityPresentationAuthorization == nil && f.host.accountID == nil)
    f.host.stop()
}

@Test @MainActor func warmPauseDuringRenewalNeverReplaysTheUncertainProof() async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    f.clock.advance(571)
    let gate = WarmGate()
    await f.api.holdRenewal(gate)
    let renewal = Task { try await f.host.communityAccessToken(for: grant) }
    await gate.entered.wait()
    #expect(f.host.pauseCommunityAccess())
    await f.host.resumeCommunityAccess()
    #expect(f.host.communityPresentationAuthorization == nil)
    #expect(await f.api.renewals == 1)
    gate.released.signal()
    await #expect(throws: GatewayFailure.superseded) { try await renewal.value }
    #expect(await f.api.renewals == 1)
    f.host.stop()
}

@Test @MainActor func warmCloudValidationPreservesOnlyTheSameNativeUserRevision() async {
    let source = WarmCloud()
    let account = CloudKitAccountSession(source: source)
    await account.refresh()
    let revision = account.identityRevision
    #expect(await account.revalidateSameUser(expectedRecordName: source.name))
    #expect(account.identityRevision == revision && account.state == .ready)
    source.name = "warm-cloud-B"
    #expect(!(await account.revalidateSameUser(expectedRecordName: "warm-cloud-A")))
    #expect(account.identityRevision != revision && account.userRecordName == nil)
}

@Test @MainActor func warmCloudLateValidationCannotRestoreAnInvalidatedIdentity() async {
    let source = WarmCloud()
    let account = CloudKitAccountSession(source: source)
    await account.refresh()
    let gate = WarmGate()
    source.nextAvailabilityGate = gate
    let validation = Task { await account.revalidateSameUser(expectedRecordName: source.name) }
    await gate.entered.wait()
    account.invalidate()
    let revision = account.identityRevision
    gate.released.signal()
    #expect(!(await validation.value))
    #expect(account.identityRevision == revision && account.userRecordName == nil && account.state == .idle)
}

@Test(arguments: [false, true]) @MainActor
func warmCloudOldFailureCannotInvalidateANewerSameUserValidation(throwsError: Bool) async {
    let source = WarmCloud()
    let account = CloudKitAccountSession(source: source)
    await account.refresh()
    let revision = account.identityRevision
    let gate = WarmGate()
    source.status = .noAccount
    source.nextAvailabilityFailure = throwsError ? .unavailable : nil
    source.nextAvailabilityGate = gate
    let oldValidation = Task { await account.revalidateSameUser(expectedRecordName: "warm-cloud-A") }
    await gate.entered.wait()
    source.status = .available
    #expect(await account.revalidateSameUser(expectedRecordName: "warm-cloud-A"))
    gate.released.signal()
    #expect(!(await oldValidation.value))
    #expect(account.identityRevision == revision && account.state == .ready)
    #expect(account.userRecordName == "warm-cloud-A" && account.failure == nil)
}

@Test(arguments: [false, true]) @MainActor
func warmOldNativeFailureCannotInvalidateANewerResumedGrant(throwsError: Bool) async throws {
    let f = WarmFixture()
    await f.signIn()
    let grant = try #require(f.host.communityAuthorization)
    let revision = f.host.cloudKitAccount.identityRevision
    let invalidations = f.policy.invalidations
    #expect(f.host.pauseCommunityAccess())
    let gate = WarmGate()
    f.cloud.status = .noAccount
    f.cloud.nextAvailabilityFailure = throwsError ? .unavailable : nil
    f.cloud.nextAvailabilityGate = gate
    let oldResume = Task { await f.host.resumeCommunityAccess() }
    await gate.entered.wait()
    #expect(f.host.pauseCommunityAccess())
    f.cloud.status = .available
    await f.host.resumeCommunityAccess()
    #expect(f.host.communityAuthorization == grant)
    gate.released.signal()
    await oldResume.value
    #expect(f.host.communityAuthorization == grant && !f.host.isCommunityAccessPaused)
    #expect(f.host.cloudKitAccount.identityRevision == revision && f.policy.invalidations == invalidations)
    f.host.stop()
}
