import Foundation
import Testing

@testable import EchoesCloudKit

private let runtimeNow = Date(timeIntervalSince1970: 1_800_000_000)
private let runtimeOrigin = "https://runtime.example.invalid"

private func runtimeDevelopment() throws -> GatewayDevelopmentActivation {
    try .init(
        infoDictionary: [
            "EchoesGatewayDevelopment": [
                "enabled": true, "origin": runtimeOrigin, "container": "iCloud.mpvEcho.Echo",
                "expiresAt": ISO8601DateFormatter().string(from: runtimeNow.addingTimeInterval(3600)),
            ]
        ], bundleIdentifier: "mpvEcho.Echo", now: runtimeNow)
}
private func runtimeApplication(
    environment: CloudKitConfiguration.Environment = .production
) throws -> GatewayApplicationConfiguration {
    try .init(
        infoDictionary: [
            "EchoesGatewayApplication": [
                "enabled": true, "origin": runtimeOrigin, "container": "iCloud.mpvEcho.Echo",
                "environment": environment.rawValue,
            ]
        ], bundleIdentifier: "mpvEcho.Echo", expectedEnvironment: environment)
}
private enum RuntimeProbeError: Error, Equatable { case reached }
private final class RuntimeProbeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value = runtimeNow
    func now() -> Date { lock.withLock { value } }
    func expire() { lock.withLock { value = runtimeNow.addingTimeInterval(3600) } }
}
private actor RuntimeProbeAPI: GatewayAuthenticationAPI, GatewayAccountDeletionAPI, GatewayCommunityAPI {
    nonisolated let origin: String
    private(set) var calls: [String] = []
    private var beforeCommunityReturn: (@Sendable () -> Void)?
    init(origin: String = runtimeOrigin) { self.origin = origin }
    func finishCommunity(_ action: @escaping @Sendable () -> Void) { beforeCommunityReturn = action }
    func challenge(purpose: GatewayChallengePurpose) async throws -> GatewayChallenge {
        calls.append("challenge")
        throw RuntimeProbeError.reached
    }
    func login(challengeID: String, identityToken: GatewaySecret, authorizationCode: GatewaySecret)
        async throws -> GatewaySessionPair
    {
        calls.append("login")
        throw RuntimeProbeError.reached
    }
    func renew(token: GatewaySecret) async throws -> GatewaySessionPair {
        calls.append("renew")
        throw RuntimeProbeError.reached
    }
    func session(token: GatewaySecret) async throws -> GatewaySessionStatus {
        calls.append("session")
        throw RuntimeProbeError.reached
    }
    func logout(token: GatewaySecret) async throws {
        calls.append("logout")
        throw RuntimeProbeError.reached
    }
    func logoutAll(token: GatewaySecret) async throws {
        calls.append("logoutAll")
        throw RuntimeProbeError.reached
    }
    func resetSessions(challengeID: String, identityToken: GatewaySecret, expectedAccountID: String?)
        async throws
    {
        calls.append("reset")
        throw RuntimeProbeError.reached
    }
    func deletionChallenge(recovering: Bool) async throws -> GatewayChallenge {
        calls.append("deletionChallenge")
        throw RuntimeProbeError.reached
    }
    func requestDeletion(ticket: GatewayDeletionTicket, proof: GatewayDeletionProof?) async throws
        -> GatewayDeletionStatus
    {
        calls.append("requestDeletion")
        throw RuntimeProbeError.reached
    }
    func recoverDeletion(proof: GatewayDeletionProof) async throws -> GatewayRecoveredDeletion {
        calls.append("recoverDeletion")
        throw RuntimeProbeError.reached
    }
    func deletionStatus(ticket: GatewayDeletionTicket) async throws -> GatewayDeletionStatus {
        calls.append("deletionStatus")
        throw RuntimeProbeError.reached
    }
    func acknowledgePrivateCleanup(ticket: GatewayDeletionTicket) async throws -> GatewayDeletionStatus {
        calls.append("privateACK")
        throw RuntimeProbeError.reached
    }
    func perform(_ operation: GatewayCommunityOperation, token: GatewaySecret) async throws
        -> GatewayCommunityReply
    {
        calls.append("community")
        if let beforeCommunityReturn {
            beforeCommunityReturn()
            return .init(serverTime: runtimeNow, value: .configuration(supportURL: nil))
        }
        throw RuntimeProbeError.reached
    }
}

private func runtimeCalls(
    _ activation: GatewayRuntimeActivation, api: RuntimeProbeAPI, at date: Date
) throws -> [@Sendable () async throws -> Void] {
    let auth = try ActivatedGatewayAuthenticationAPI(api: api, activation: activation, now: { date })
    let deletion = try ActivatedGatewayAccountDeletionAPI(api: api, activation: activation, now: { date })
    let community = try ActivatedGatewayCommunityAPI(api: api, activation: activation, now: { date })
    let ticket = try GatewayDeletionTicket.create()
    let token = try GatewaySecret("synthetic-runtime-token")
    let proof = try GatewayDeletionProof(
        challengeID: ticket.deletionID, identityToken: token, expectedAccountID: nil)
    return [
        { _ = try await auth.challenge(purpose: .login) },
        {
            _ = try await auth.login(
                challengeID: proof.challengeID, identityToken: token, authorizationCode: token)
        },
        { _ = try await auth.renew(token: token) },
        { _ = try await auth.session(token: token) },
        { try await auth.logout(token: token) },
        { try await auth.logoutAll(token: token) },
        {
            try await auth.resetSessions(
                challengeID: proof.challengeID, identityToken: token, expectedAccountID: nil)
        },
        { _ = try await deletion.deletionChallenge(recovering: false) },
        { _ = try await deletion.requestDeletion(ticket: ticket, proof: proof) },
        { _ = try await deletion.recoverDeletion(proof: proof) },
        { _ = try await deletion.deletionStatus(ticket: ticket) },
        { _ = try await deletion.acknowledgePrivateCleanup(ticket: ticket) },
        { _ = try await community.perform(.configuration, token: token) },
    ]
}

@Test func sharedRuntimeUsesDistinctTrustedDevelopmentAndApplicationPolicies() throws {
    let development = GatewayRuntimeActivation.development(try runtimeDevelopment())
    let application = GatewayRuntimeActivation.application(try runtimeApplication())
    #expect(development.cloudKit.environment == .development)
    #expect(application.cloudKit.environment == .production)
    #expect(development.configuration.environment == development.cloudKit.environment)
    #expect(application.configuration.environment == application.cloudKit.environment)
    #expect(development.isActive(at: runtimeNow))
    #expect(!development.isActive(at: runtimeNow.addingTimeInterval(-31)))
    #expect(!development.isActive(at: runtimeNow.addingTimeInterval(3600)))
    #expect(application.isActive(at: runtimeNow.addingTimeInterval(60 * 86400)))
}

@Test func sharedRuntimeDevelopmentExpiryRejectsAllProviderMethodsBeforeDispatch() async throws {
    let activation = GatewayRuntimeActivation.development(try runtimeDevelopment())
    let api = RuntimeProbeAPI()
    for call in try runtimeCalls(activation, api: api, at: runtimeNow.addingTimeInterval(3600)) {
        await #expect(throws: GatewayFailure.configuration) { try await call() }
    }
    #expect(await api.calls.isEmpty)
}

@Test func sharedRuntimeRejectsMixedBuildModesBeforeNativeComposition() throws {
    let development = GatewayRuntimeActivation.development(try runtimeDevelopment())
    let application = GatewayRuntimeActivation.application(try runtimeApplication())
    try development.validateBuildConfiguration(isDebug: true)
    try application.validateBuildConfiguration(isDebug: false)
    #expect(throws: GatewayFailure.configuration) {
        try development.validateBuildConfiguration(isDebug: false)
    }
    #expect(throws: GatewayFailure.configuration) {
        try application.validateBuildConfiguration(isDebug: true)
    }
}

@Test func developmentApplicationStaysActiveBeyondTrialLifetimeButCannotRunAsRelease() async throws {
    let activation = GatewayRuntimeActivation.application(
        try runtimeApplication(environment: .development))
    try activation.validateBuildConfiguration(isDebug: true)
    #expect(throws: GatewayFailure.configuration) {
        try activation.validateBuildConfiguration(isDebug: false)
    }
    let date = runtimeNow.addingTimeInterval(60 * 86400)
    #expect(activation.isActive(at: date))
    let api = RuntimeProbeAPI()
    for call in try runtimeCalls(activation, api: api, at: date) {
        await #expect(throws: RuntimeProbeError.reached) { try await call() }
    }
    #expect(await api.calls.count == 13)
}

@Test func sharedRuntimeBothTrustedPoliciesForwardAllProviderMethodsWithoutChangingErrors() async throws {
    for activation in [
        GatewayRuntimeActivation.development(try runtimeDevelopment()),
        .application(try runtimeApplication()),
    ] {
        let api = RuntimeProbeAPI()
        let date =
            activation.cloudKit.environment == .production
            ? runtimeNow.addingTimeInterval(60 * 86400) : runtimeNow
        for call in try runtimeCalls(activation, api: api, at: date) {
            await #expect(throws: RuntimeProbeError.reached) { try await call() }
        }
        #expect(await api.calls.count == 13)
        #expect(await Set(api.calls).count == 13)
    }
}

@Test func sharedRuntimePinsOriginForAuthenticationDeletionAndCommunity() throws {
    let api = RuntimeProbeAPI(origin: "https://foreign.example.invalid")
    for activation in [
        GatewayRuntimeActivation.development(try runtimeDevelopment()),
        .application(try runtimeApplication()),
    ] {
        #expect(throws: GatewayFailure.configuration) {
            try ActivatedGatewayAuthenticationAPI(api: api, activation: activation)
        }
        #expect(throws: GatewayFailure.configuration) {
            try ActivatedGatewayAccountDeletionAPI(api: api, activation: activation)
        }
        #expect(throws: GatewayFailure.configuration) {
            try ActivatedGatewayCommunityAPI(api: api, activation: activation)
        }
    }
}

@Test func sharedRuntimeDevelopmentStillDiscardsCommunityResponseAfterWindowCloses() async throws {
    let clock = RuntimeProbeClock()
    let api = RuntimeProbeAPI()
    await api.finishCommunity { clock.expire() }
    let client = try ActivatedGatewayCommunityAPI(
        api: api, activation: GatewayRuntimeActivation.development(runtimeDevelopment()), now: { clock.now() }
    )
    await #expect(throws: GatewayFailure.configuration) {
        try await client.perform(.configuration, token: GatewaySecret("synthetic-runtime-token"))
    }
    #expect(await api.calls == ["community"])
}
