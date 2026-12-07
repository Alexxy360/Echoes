import CryptoKit
import Foundation
import Testing

@testable import EchoesCloudKit

private let environmentOrigin = URL(string: "https://environment.example.invalid")!
private let environments: [CloudKitConfiguration.Environment] = [.development, .production]
private var applicationSettings: [String: Any] {
    [
        "enabled": true, "origin": environmentOrigin.absoluteString,
        "container": "iCloud.mpvEcho.Echo", "environment": "Production",
    ]
}

@Test func applicationDeploymentAcceptsOnlyExplicitBundledProduction() throws {
    let value = try GatewayApplicationConfiguration(
        infoDictionary: ["EchoesGatewayApplication": applicationSettings], bundleIdentifier: "mpvEcho.Echo")
    #expect(value.gateway.environment == .production)
    #expect(value.cloudKit.environment == .production)
    #expect(value.gateway.origin == environmentOrigin)
    #expect(value.gateway.accepts(value.cloudKit))
    #expect(try GatewayConfiguration(origin: environmentOrigin).environment == .development)
}

@Test func developmentApplicationRequiresExplicitMatchingEnvironmentAndRejectsTrialMixing() throws {
    var settings = applicationSettings
    settings["environment"] = "Development"
    let info: [String: Any] = ["EchoesGatewayApplication": settings]
    let value = try GatewayApplicationConfiguration(
        infoDictionary: info, bundleIdentifier: "mpvEcho.Echo", expectedEnvironment: .development)
    #expect(value.gateway.environment == .development)
    #expect(value.gateway.accepts(value.cloudKit))
    // The default release initializer still cannot select Development from its bundle.
    #expect(throws: GatewayFailure.configuration) {
        try GatewayApplicationConfiguration(infoDictionary: info, bundleIdentifier: "mpvEcho.Echo")
    }
    #expect(throws: GatewayFailure.configuration) {
        try GatewayApplicationConfiguration(
            infoDictionary: ["EchoesGatewayApplication": applicationSettings],
            bundleIdentifier: "mpvEcho.Echo", expectedEnvironment: .development)
    }
    let extras: [(String, Any)] = [
        ("EchoesGatewayDevelopment", ["enabled": true]),
        ("EchoesGatewayAuthenticationTrial", true),
        ("EchoesGatewayLifecycleTrial", true),
        ("EchoesGatewayDevelopmentTrial", true),
    ]
    for (key, extra) in extras {
        #expect(throws: GatewayFailure.configuration) {
            try GatewayApplicationConfiguration(
                infoDictionary: info.merging([key: extra]) { _, new in new },
                bundleIdentifier: "mpvEcho.Echo", expectedEnvironment: .development)
        }
    }
}

@Test func applicationDeploymentRejectsMissingForeignMalformedAndDevelopmentValues() {
    #expect(throws: GatewayFailure.configuration) {
        try GatewayApplicationConfiguration(infoDictionary: [:], bundleIdentifier: "mpvEcho.Echo")
    }
    for identifier: String? in [nil, "mpvEcho.Other"] {
        #expect(throws: GatewayFailure.configuration) {
            try GatewayApplicationConfiguration(
                infoDictionary: ["EchoesGatewayApplication": applicationSettings],
                bundleIdentifier: identifier)
        }
    }
    let changes: [(String, Any)] = [
        ("enabled", false), ("enabled", "true"), ("environment", "Development"),
        ("environment", "production"), ("container", "iCloud.other"),
        ("origin", "http://environment.example.invalid"),
        ("origin", "https://environment.example.invalid/credentials"),
        ("origin", "https://user:password@environment.example.invalid"),
        ("origin", "https://environment.example.invalid?redirect=other"),
        ("expiresAt", "2030-01-01T00:00:00Z"),
    ]
    for (key, value) in changes {
        var settings = applicationSettings
        settings[key] = value
        #expect(throws: GatewayFailure.configuration) {
            try GatewayApplicationConfiguration(
                infoDictionary: ["EchoesGatewayApplication": settings], bundleIdentifier: "mpvEcho.Echo")
        }
    }
    for key in applicationSettings.keys {
        var settings = applicationSettings
        settings.removeValue(forKey: key)
        #expect(throws: GatewayFailure.configuration) {
            try GatewayApplicationConfiguration(
                infoDictionary: ["EchoesGatewayApplication": settings], bundleIdentifier: "mpvEcho.Echo")
        }
    }
}

@Test func applicationDeploymentRejectsTrialFlagsAndDevelopmentDictionary() {
    for key in [
        "EchoesGatewayAuthenticationTrial", "EchoesGatewayLifecycleTrial", "EchoesGatewayDevelopmentTrial",
    ] {
        for flag: Any in [true, "false"] {
            #expect(throws: GatewayFailure.configuration) {
                try GatewayApplicationConfiguration(
                    infoDictionary: ["EchoesGatewayApplication": applicationSettings, key: flag],
                    bundleIdentifier: "mpvEcho.Echo")
            }
        }
    }
    #expect(throws: GatewayFailure.configuration) {
        try GatewayApplicationConfiguration(
            infoDictionary: [
                "EchoesGatewayApplication": applicationSettings,
                "EchoesGatewayDevelopment": ["enabled": false],
            ],
            bundleIdentifier: "mpvEcho.Echo")
    }
}

@Test func sessionStorageKeepsLegacyDevelopmentAddressAndSeparatesProduction() throws {
    let development = try GatewayConfiguration(origin: environmentOrigin)
    let production = try GatewayConfiguration(origin: environmentOrigin, environment: .production)
    let d = GatewaySessionStorageScope(configuration: development)
    let p = GatewaySessionStorageScope(configuration: production)
    let legacyHash = SHA256.hash(data: Data(environmentOrigin.absoluteString.utf8))
        .map { String(format: "%02x", $0) }.joined()
    #expect(d.service == "mpvEcho.Echo.gateway.development.v1" && d.account == legacyHash)
    #expect(p.service == "mpvEcho.Echo.gateway.production.v1" && p.account == legacyHash)
    #expect(d != p)
    #expect(d == GatewaySessionStorageScope(configuration: development))
    let other = try GatewayConfiguration(origin: URL(string: "https://other.example.invalid")!)
    #expect(d != GatewaySessionStorageScope(configuration: other))
}

@Test func communityScopesRejectMixedEnvironmentsAndSeparateSameOwner() throws {
    let binding = try GatewayIdentityBinding(
        appleUserID: "synthetic-environment-apple", cloudKitRecordName: "synthetic-environment-cloud")
    var scopes: [GatewayCommunityScope] = []
    for environment in environments {
        let configuration = try GatewayConfiguration(origin: environmentOrigin, environment: environment)
        for cloudEnvironment in environments {
            let cloud = try CloudKitConfiguration(
                containerIdentifier: "iCloud.mpvEcho.Echo", environment: cloudEnvironment)
            if environment == cloudEnvironment {
                scopes.append(
                    try GatewayCommunityScope(
                        configuration: configuration, cloudKit: cloud,
                        accountID: "11111111-1111-4111-8111-111111111111", binding: binding))
            } else {
                #expect(throws: GatewayFailure.invalidInput) {
                    try GatewayCommunityScope(
                        configuration: configuration, cloudKit: cloud,
                        accountID: "11111111-1111-4111-8111-111111111111", binding: binding)
                }
            }
        }
        #expect(
            !configuration.accepts(
                try CloudKitConfiguration(containerIdentifier: "iCloud.other", environment: environment)))
    }
    #expect(scopes.count == 2 && scopes[0].digest != scopes[1].digest)
}

@MainActor private func environmentClientBuilders(
    _ configuration: GatewayConfiguration, _ cloud: CloudKitConfiguration, root: URL
) throws -> [@MainActor () throws -> Void] {
    let source = try PhotoAuthorization()
    let journal = try GatewayAvatarUploadJournal(root: root)
    let cache = try GatewayAvatarCache(root: root)
    return [
        {
            _ = try GatewayCommunityClient(
                api: GatewayCommunityHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source,
                storage: KeychainGatewayCommunityJournalStorage(), coordinate: { nil })
        },
        {
            _ = try GatewayAvatarClient(
                api: GatewayAvatarHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source, cache: cache,
                isEnabled: { false }, isVisible: { _ in false })
        },
        {
            _ = try GatewayAvatarOwnerController(
                api: GatewayAvatarMutationHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source, journal: journal)
        },
        {
            _ = try GatewayAvatarOwnerPreviewHost(
                api: GatewayAvatarOwnerPreviewHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source)
        },
        {
            _ = try GatewayAvatarReviewHost(
                api: GatewayAvatarReviewHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source,
                journal: GatewayAvatarReviewJournal(storage: KeychainGatewayAvatarReviewJournalStorage()))
        },
        {
            _ = try GatewayReportReviewHost(
                api: GatewayReportReviewHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source,
                journal: GatewayReportReviewJournal(storage: KeychainGatewayReportReviewJournalStorage()))
        },
        {
            _ = try GatewayAvatarReportHost(
                api: GatewayAvatarReportHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source,
                journal: GatewayAvatarReportJournal(storage: KeychainGatewayAvatarReportJournalStorage()))
        },
        {
            _ = try GatewayAvatarReportReviewHost(
                api: GatewayAvatarReportReviewHTTPClient(configuration: configuration),
                configuration: configuration, cloudKit: cloud, authorization: source,
                journal: GatewayAvatarReportReviewJournal(
                    storage: KeychainGatewayAvatarReportReviewJournalStorage()))
        },
    ]
}

@Test func productionPhotoCacheCannotReadSameAccountsDevelopmentEntry() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let wire = try AvatarWireFixture()
    let manifest = try AvatarManifest(
        data: Data(#require(wire.downloaded.headers["x-echoes-avatar-manifest"]).utf8),
        expected: wire.query.reference, variant: wire.query.variant)
    let binding = try GatewayIdentityBinding(
        appleUserID: "synthetic-environment-apple", cloudKitRecordName: "synthetic-environment-cloud")
    let scopes = try environments.map { environment in
        try GatewayAvatarCacheScope(
            configuration: GatewayConfiguration(origin: environmentOrigin, environment: environment),
            privateScope: PrivateAccountScope(
                configuration: CloudKitConfiguration(
                    containerIdentifier: "iCloud.mpvEcho.Echo", environment: environment),
                accountID: wire.query.reference.ownerID, cloudKitRecordName: "synthetic-environment-cloud"),
            binding: binding)
    }
    let cache = try GatewayAvatarCache(root: root)
    let development = await cache.activate(scope: scopes[0])
    try await cache.store(wire.downloaded.body, manifest: manifest, lease: development)
    #expect(
        try await cache.read(
            reference: wire.query.reference, variant: wire.query.variant, lease: development)?.bytes
            == wire.downloaded.body)
    let production = await cache.activate(scope: scopes[1])
    #expect(
        try await cache.read(reference: wire.query.reference, variant: wire.query.variant, lease: production)
            == nil)
    await #expect(throws: GatewayAvatarCacheFailure.inactive) {
        try await cache.read(reference: wire.query.reference, variant: wire.query.variant, lease: development)
    }
    let restored = await cache.activate(scope: scopes[0])
    #expect(
        try await cache.read(reference: wire.query.reference, variant: wire.query.variant, lease: restored)?
            .bytes == wire.downloaded.body)
}

@Test @MainActor func allCommunityClientsAcceptMatchedAndRejectMixedEnvironmentBeforeOpening() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: root) }
    for environment in environments {
        let configuration = try GatewayConfiguration(origin: environmentOrigin, environment: environment)
        for cloudEnvironment in environments {
            let cloud = try CloudKitConfiguration(
                containerIdentifier: "iCloud.mpvEcho.Echo", environment: cloudEnvironment)
            for build in try environmentClientBuilders(configuration, cloud, root: root) {
                if environment == cloudEnvironment {
                    try build()
                } else {
                    #expect(throws: GatewayFailure.configuration) { try build() }
                }
            }
        }
    }
}

@Test @MainActor func editorRejectsControllerPreviewEnvironmentAndOriginMixing() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = try PhotoAuthorization()
    for environment in environments {
        let configuration = try GatewayConfiguration(origin: environmentOrigin, environment: environment)
        let cloud = try CloudKitConfiguration(
            containerIdentifier: "iCloud.mpvEcho.Echo", environment: environment)
        let controller = try GatewayAvatarOwnerController(
            api: GatewayAvatarMutationHTTPClient(configuration: configuration), configuration: configuration,
            cloudKit: cloud, authorization: source, journal: GatewayAvatarUploadJournal(root: root))
        _ = try GatewayAvatarEditorHost(controller: controller, cloudKit: cloud, authorization: source)
        let otherEnvironment: CloudKitConfiguration.Environment =
            environment == .development ? .production : .development
        let otherCloud = try CloudKitConfiguration(
            containerIdentifier: "iCloud.mpvEcho.Echo", environment: otherEnvironment)
        #expect(throws: GatewayFailure.configuration) {
            try GatewayAvatarEditorHost(controller: controller, cloudKit: otherCloud, authorization: source)
        }
        for origin in [environmentOrigin, URL(string: "https://other.example.invalid")!] {
            for previewEnvironment in environments {
                let previewConfiguration = try GatewayConfiguration(
                    origin: origin, environment: previewEnvironment)
                let previewCloud = try CloudKitConfiguration(
                    containerIdentifier: "iCloud.mpvEcho.Echo", environment: previewEnvironment)
                let preview = try GatewayAvatarOwnerPreviewHost(
                    api: GatewayAvatarOwnerPreviewHTTPClient(configuration: previewConfiguration),
                    configuration: previewConfiguration, cloudKit: previewCloud, authorization: source)
                if origin == environmentOrigin && previewEnvironment == environment {
                    _ = try GatewayAvatarEditorHost(
                        controller: controller, cloudKit: cloud,
                        authorization: source, ownerPreview: preview)
                } else {
                    #expect(throws: GatewayFailure.configuration) {
                        try GatewayAvatarEditorHost(
                            controller: controller, cloudKit: cloud,
                            authorization: source, ownerPreview: preview)
                    }
                }
            }
        }
    }
}
