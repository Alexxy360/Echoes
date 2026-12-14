import EchoesCore
import Foundation
import Testing

@testable import EchoesCloudKit

private let diagnosticDate = Date(timeIntervalSince1970: 1_794_603_600)
private let diagnosticRequestID = "22222222-2222-4222-8222-222222222222"
private let diagnosticToken = try! GatewaySecret(
    "11111111-1111-4111-8111-111111111111." + String(repeating: "a", count: 43))

private final class CommunityDiagnosticRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [GatewayCommunityHTTPDiagnostic] = []
    func record(_ event: GatewayCommunityHTTPDiagnostic) {
        lock.lock()
        defer { lock.unlock() }
        events.append(event)
    }
    func captured() -> [GatewayCommunityHTTPDiagnostic] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

private actor CommunityDiagnosticTransport: GatewayHTTPTransport {
    let response: GatewayHTTPResponse
    private var requestCount = 0
    init(_ response: GatewayHTTPResponse) { self.response = response }
    func send(_ request: URLRequest) async throws -> GatewayHTTPResponse {
        requestCount += 1
        return response
    }
    func count() -> Int { requestCount }
}

private func diagnosticBody(_ code: String, version: Int = 1) throws -> Data {
    try JSONSerialization.data(withJSONObject: [
        "protocolVersion": version, "error": code, "reason": "PRIVATE-RESPONSE-DETAIL",
    ])
}

private func diagnosticClient(
    _ response: GatewayHTTPResponse, recorder: CommunityDiagnosticRecorder
) throws -> (GatewayCommunityHTTPClient, CommunityDiagnosticTransport) {
    let transport = CommunityDiagnosticTransport(response)
    let client = GatewayCommunityHTTPClient(
        configuration: try GatewayConfiguration(origin: URL(string: "https://community.example.invalid")!),
        transport: transport, now: { diagnosticDate }, diagnostic: { recorder.record($0) })
    return (client, transport)
}

@Test func communityHTTPDiagnosticsPreserveClosedConflictCodesWithoutChangingFailuresOrRetrying()
    async throws
{
    for (code, expected) in [
        (GatewayCommunityHTTPDiagnostic.Code.communityStale, GatewayCommunityFailure.stale),
        (.publicConflict, .stale), (.publicPending, .stale), (.publicErased, .stale),
        (.publicRegistryUnverified, .unavailable), (.communityUnavailable, .unavailable),
    ] {
        let recorder = CommunityDiagnosticRecorder()
        let (client, transport) = try diagnosticClient(
            .init(status: 409, contentType: "application/json", body: diagnosticBody(code.rawValue)),
            recorder: recorder)
        await #expect(throws: expected) {
            try await client.perform(.stop(requestID: diagnosticRequestID, generation: 4), token: diagnosticToken)
        }
        #expect(recorder.captured() == [.init(operationPath: "/v1/community/stop", status: 409, code: code)])
        #expect(await transport.count() == 1)
    }
    let recorder = CommunityDiagnosticRecorder()
    let (client, transport) = try diagnosticClient(
        .init(status: 401, contentType: "application/json", body: diagnosticBody("INVALID_SESSION")),
        recorder: recorder)
    await #expect(throws: GatewayFailure.signInRequired) {
        try await client.perform(.configuration, token: diagnosticToken)
    }
    #expect(recorder.captured() == [.init(operationPath: "/v1/community/config", status: 401, code: .invalidSession)])
    #expect(await transport.count() == 1)
}

@Test func communityHTTPDiagnosticsCannotEmitUnknownCodeTextOrAssociatedRequestValues() async throws {
    let position = Coordinate(latitude: 51.1123456, longitude: 17.0345678)
    let messageID = "community-v1-message-" + String(repeating: "b", count: 64)
    let operations: [(GatewayCommunityOperation, String)] = [
        (.configuration, "config"), (.visibility, "visibility"), (.blocked, "blocked"), (.profile, "profile"),
        (.publish(requestID: diagnosticRequestID, name: "PRIVATE-NAME", coordinate: position,
            measuredAt: diagnosticDate, song: "PRIVATE-SONG", songID: "123", generation: 4), "publish"),
        (.stop(requestID: diagnosticRequestID, generation: 4), "stop"),
        (.nearby(coordinate: position), "nearby"),
        (.messages(coordinate: position, cursor: nil, knownIDs: [messageID]), "messages"),
        (.send(requestID: diagnosticRequestID, name: "PRIVATE-NAME", text: "PRIVATE-MESSAGE", coordinate: position), "send"),
        (.block(requestID: diagnosticRequestID, accountID: diagnosticRequestID, blocked: true, generation: 4), "block"),
        (.blockState(accountID: diagnosticRequestID), "block/state"),
        (.report(requestID: diagnosticRequestID, messageID: messageID, reason: "PRIVATE-REASON", coordinate: position), "report"),
        (.saveProfile(requestID: diagnosticRequestID, name: "PRIVATE-NAME", revision: "PRIVATE-REVISION"), "profile/save"),
    ]
    for (operation, action) in operations {
        for raw in ["COMMUNITY_STALE\nPRIVATE-ATTACKER-TEXT", "PRIVATE-UNKNOWN-CODE", "PUBLIC_CONFLICT "] {
            let recorder = CommunityDiagnosticRecorder()
            let (client, transport) = try diagnosticClient(
                .init(status: 503, contentType: "application/json", body: diagnosticBody(raw)), recorder: recorder)
            await #expect(throws: GatewayCommunityFailure.unavailable) {
                try await client.perform(operation, token: diagnosticToken)
            }
            let events = recorder.captured()
            #expect(events == [.init(operationPath: "/v1/community/" + action, status: 503, code: .unknown)])
            let rendered = String(reflecting: events)
            for privateValue in ["PRIVATE", diagnosticRequestID, diagnosticToken.value, messageID,
                "51.1123456", "17.0345678"] {
                #expect(!rendered.contains(privateValue))
            }
            #expect(await transport.count() == 1)
        }
    }
}

@Test func communityHTTPDiagnosticsRequireTheExistingValidatedFailureEnvelope() async throws {
    let responses: [GatewayHTTPResponse] = [
        .init(status: 409, contentType: "application/json", body: try diagnosticBody("COMMUNITY_STALE", version: 2)),
        .init(status: 409, contentType: "application/json", body: Data("{\"protocolVersion\":1,\"error\":42}".utf8)),
        .init(status: 302, contentType: "application/json", body: try diagnosticBody("COMMUNITY_STALE")),
        .init(status: 409, contentType: "text/html", body: Data("PRIVATE-HTML".utf8)),
        .init(status: 409, contentType: "application/json", body: Data(repeating: 32, count: 262_145)),
    ]
    for response in responses {
        let recorder = CommunityDiagnosticRecorder()
        let (client, transport) = try diagnosticClient(response, recorder: recorder)
        await #expect(throws: GatewayCommunityFailure.invalidResponse) {
            try await client.perform(.configuration, token: diagnosticToken)
        }
        #expect(recorder.captured().isEmpty)
        #expect(await transport.count() == 1)
    }
}
