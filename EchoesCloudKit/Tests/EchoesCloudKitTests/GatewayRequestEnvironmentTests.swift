import Foundation
import Testing

@testable import EchoesCloudKit

private enum DeploymentTransportProbe: Error { case reached }
/// Capture actual public client requests before response processing. No native credentials or network.
private actor DeploymentRecordingTransport: GatewayHTTPTransport, GatewayAvatarTransport,
    GatewayAvatarMutationTransport, GatewayAvatarOwnerPreviewTransport, GatewayAvatarReviewTransport,
    GatewayReportReviewTransport, GatewayAvatarReportTransport, GatewayAvatarReportReviewTransport
{
    private(set) var requests: [URLRequest] = []
    let reply: GatewayHTTPResponse?
    init(reply: GatewayHTTPResponse? = nil) { self.reply = reply }
    private func record<T>(_ request: URLRequest) throws -> T {
        requests.append(request)
        throw DeploymentTransportProbe.reached
    }
    func send(_ request: URLRequest) async throws -> GatewayHTTPResponse {
        if let reply {
            requests.append(request)
            return reply
        }
        return try record(request)
    }
    func send(_ request: URLRequest, query: GatewayAvatarQuery) async throws -> GatewayAvatarHTTPResponse {
        return try record(request)
    }
    func send(_ request: URLRequest, isUpload: Bool) async throws -> GatewayAvatarHTTPResponse {
        return try record(request)
    }
    func send(_ request: URLRequest, query: GatewayAvatarOwnerPreviewQuery) async throws
        -> GatewayAvatarHTTPResponse
    {
        return try record(request)
    }
    func send(_ request: URLRequest, operation: GatewayAvatarReviewOperation) async throws
        -> GatewayAvatarHTTPResponse
    {
        return try record(request)
    }
    func send(_ request: URLRequest, operation: GatewayReportReviewOperation) async throws
        -> GatewayReportReviewHTTPResponse
    {
        return try record(request)
    }
    func send(_ request: URLRequest, operation: GatewayAvatarReportOperation) async throws
        -> GatewayAvatarReportHTTPResponse
    {
        return try record(request)
    }
    func send(_ request: URLRequest, operation: GatewayAvatarReportReviewOperation) async throws
        -> GatewayAvatarReportReviewHTTPResponse
    {
        return try record(request)
    }
}

@Test func everyNativeHTTPClientBindsEachRequestToItsConfiguredCloudKitEnvironment() async throws {
    let id = "89000000-0000-4000-8000-000000000001"
    let version = "89000000-0000-4000-8000-000000000002"
    let token = try GatewaySecret(id + "." + String(repeating: "A", count: 43))
    let ticket = try GatewayDeletionTicket(deletionID: id, statusToken: token)
    let query = try GatewayAvatarQuery(reference: .init(ownerID: id, versionID: version), variant: .thumbnail)
    let selection = try GatewayAvatarPublishIntent(
        requestID: id, versionID: version, generation: 1, reviewRevision: id)
    let preview = try GatewayAvatarOwnerPreviewQuery(ownerID: id, selection: selection)
    let report = try GatewayAvatarReportIdentity(accountID: id, requestID: id)
    for environment in [CloudKitConfiguration.Environment.development, .production] {
        let configuration = try GatewayConfiguration(
            origin: URL(string: "https://wire.example.invalid")!, environment: environment)
        let transport = DeploymentRecordingTransport()
        let auth = GatewayHTTPClient(configuration: configuration, transport: transport)
        _ = try? await auth.challenge(purpose: .login)
        _ = try? await auth.deletionStatus(ticket: ticket)
        _ = try? await GatewayCommunityHTTPClient(configuration: configuration, transport: transport).perform(
            .configuration, token: token)
        _ = try? await GatewayAvatarHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).read(query, token: token)
        _ = try? await GatewayAvatarMutationHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).perform(.status, token: token)
        _ = try? await GatewayAvatarOwnerPreviewHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).preview(preview, token: token)
        _ = try? await GatewayAvatarReviewHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).queue(token: token)
        _ = try? await GatewayReportReviewHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).queue(after: nil, token: token)
        _ = try? await GatewayAvatarReportHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).recover(report, token: token)
        _ = try? await GatewayAvatarReportReviewHTTPClient(
            configuration: configuration, transport: transport, isEnabled: { true }
        ).queue(after: nil, token: token)
        let requests = await transport.requests
        #expect(requests.count == 10)
        #expect(Set(requests.compactMap { $0.url?.path }).count == 10)
        for request in requests {
            #expect(
                request.value(forHTTPHeaderField: "X-Echoes-Environment") == environment.rawValue.lowercased()
            )
            #expect(request.httpMethod == "POST")
            #expect(request.url?.host == "wire.example.invalid")
            #expect(request.url?.query == nil)
            #expect(request.value(forHTTPHeaderField: "X-Echoes-Container") == nil)
        }
    }
}
@Test func environmentMismatchIsAnExplicitConfigurationErrorBeforeAppleLogin() async throws {
    let transport = DeploymentRecordingTransport(
        reply: .init(
            status: 409, contentType: "application/json",
            body: Data(#"{"protocolVersion":1,"error":"ENVIRONMENT_MISMATCH"}"#.utf8)))
    let client = try GatewayHTTPClient(
        configuration: GatewayConfiguration(origin: URL(string: "https://wire.example.invalid")!),
        transport: transport)
    await #expect(throws: GatewayFailure.server(.environmentMismatch, status: 409, retryAfterSeconds: nil)) {
        try await client.challenge(purpose: .login)
    }
    #expect(await transport.requests.count == 1)
}
