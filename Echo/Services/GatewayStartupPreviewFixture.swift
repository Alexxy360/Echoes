#if DEBUG
    import AuthenticationServices
    import CloudKit
    import CryptoKit
    import EchoesCloudKit
    import EchoesCore
    import Foundation
    import MapKit
    import Observation
    import SwiftUI

    private struct GatewayStartupCameraObservationKey: EnvironmentKey {
        nonisolated static let defaultValue: (@MainActor (MKCoordinateRegion) -> Void)? = nil
    }
    extension EnvironmentValues {
        var gatewayStartupCameraObservation: (@MainActor (MKCoordinateRegion) -> Void)? {
            get { self[GatewayStartupCameraObservationKey.self] }
            set { self[GatewayStartupCameraObservationKey.self] = newValue }
        }
    }

    /// Diagnostic controls surround the actual account root without changing its layout or flow.
    struct GatewayStartupPreviewView: View {
        @State private var fixture: GatewayStartupPreviewFixture?
        init(mode: String) {
            // Mount the actual root on the first render; the fixture has no asynchronous UI entry.
            _fixture = State(initialValue: try? GatewayStartupPreviewFixture(mode: mode))
        }
        var body: some View {
            Group {
                if let fixture {
                    GatewayAccountRootView(makeRuntime: { try await fixture.makeRuntime() })
                        .environment(\.gatewayStartupCameraObservation, { region in
                            fixture.stats.cameraRegion = region
                        })
                        .overlay(alignment: .topTrailing) {
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(fixture.gates.stage.rawValue)
                                    .accessibilityIdentifier("startup.preview.stage")
                                Text(fixture.gates.events.joined(separator: ","))
                                    .accessibilityIdentifier("startup.preview.events")
                                Text(fixture.gates.lifecycle.joined(separator: ",") + ":" + fixture.authenticationPhase)
                                    .accessibilityIdentifier("startup.preview.lifecycle")
                                Text("Odczyty widoczności: \(fixture.stats.visibilityReads)")
                                    .accessibilityIdentifier("startup.preview.visibilityReads")
                                Text("Próby ukrycia: \(fixture.stats.stops.count)")
                                    .accessibilityIdentifier("startup.preview.stopCount")
                                Text(fixture.stats.stopRetryUsedFreshIdentity ? "Nowa próba ukrycia" : "Pierwsza próba ukrycia")
                                    .accessibilityIdentifier("startup.preview.stopIdentity")
                                Text("Walidacje").accessibilityLabel(fixture.resumeGate.summary)
                                    .accessibilityIdentifier("startup.preview.resume.state")
                                Text("Prezentacja").accessibilityLabel(fixture.presentationID)
                                    .accessibilityIdentifier("startup.preview.presentation")
                                Text("Dostęp").accessibilityLabel(fixture.pauseState)
                                    .accessibilityIdentifier("startup.preview.paused")
                                Text("Praca startowa").accessibilityLabel(fixture.coldCallSummary)
                                    .accessibilityIdentifier("startup.preview.coldCalls")
                                Text("Źródła tożsamości").accessibilityLabel(fixture.stats.sourceCallSummary)
                                    .accessibilityIdentifier("startup.preview.sourceCalls")
                                Text("Żądania okolicy").accessibilityLabel(String(fixture.stats.communityRequests))
                                    .accessibilityIdentifier("startup.preview.communityCalls")
                                Text("Szkic").accessibilityLabel(fixture.retainedDraft)
                                    .accessibilityIdentifier("startup.preview.draft")
                                Text("Kamera mapy").accessibilityLabel(fixture.stats.cameraSummary)
                                    .accessibilityIdentifier("startup.preview.camera")
                                Text("Publikacje").accessibilityLabel(String(fixture.stats.publishCount))
                                    .accessibilityIdentifier("startup.preview.publishCount")
                            }
                            .font(.caption2).padding(6).background(.ultraThinMaterial)
                            .padding(.top, 4).padding(.trailing, 4)
                            .allowsHitTesting(false)
                        }
                        .overlay(alignment: .topLeading) {
                            HStack(spacing: 8) {
                                Button("Dalej") { fixture.gates.advance() }
                                    .accessibilityIdentifier("startup.preview.advance")
                                Menu("Test powrotu") {
                                    Button("Wstrzymaj kolejną walidację") { fixture.resumeGate.arm() }
                                        .accessibilityIdentifier("startup.preview.resume.arm")
                                    Button("Zwolnij najstarszą walidację") { fixture.resumeGate.releaseOldest() }
                                        .accessibilityIdentifier("startup.preview.resume.release")
                                    Button("Unieważnij poświadczenie testowe") { fixture.revokeIdentity() }
                                        .accessibilityIdentifier("startup.preview.identity.revoke")
                                    Button("Zmień cicho tożsamość iCloud") { fixture.changeCloudIdentity() }
                                        .accessibilityIdentifier("startup.preview.identity.changeCloud")
                                }.accessibilityIdentifier("startup.preview.resume.actions")
                            }
                            .font(.caption2).buttonStyle(.bordered).controlSize(.mini)
                            .padding(.top, 4).padding(.leading, 10)
                        }
                } else {
                    ContentUnavailableView("Podgląd niedostępny", systemImage: "exclamationmark.triangle")
                }
            }
        }
    }

    @MainActor @Observable final class GatewayStartupGates {
        enum Stage: String, CaseIterable {
            case creating, authentication, bootstrapUpload, bootstrapPhoto, profile, connection, released
        }
        private(set) var stage: Stage = .creating
        private(set) var events: [String] = []
        private(set) var lifecycle: [String] = []
        private(set) var calls: [Stage: Int] = [:]
        func note(_ checkpoint: String) {
            lifecycle.append(checkpoint)
            FileHandle.standardOutput.write(Data("ECHOES_STARTUP_FIXTURE checkpoint=\(checkpoint)\n".utf8))
        }
        private var released: Set<Stage> = []
        private var waiters: [Stage: [CheckedContinuation<Void, Never>]] = [:]
        func wait(_ value: Stage) async {
            calls[value, default: 0] += 1
            if !events.contains(value.rawValue) { events.append(value.rawValue) }
            guard !released.contains(value) else { return }
            stage = value
            // Deliberately retain late callbacks after cancellation, exercising lifetime guards.
            await withCheckedContinuation { waiters[value, default: []].append($0) }
        }
        func advance() {
            let current = stage
            released.insert(current)
            stage = .released
            let pending = waiters.removeValue(forKey: current) ?? []
            pending.forEach { $0.resume() }
        }
    }

    /// One numbered native callback per armed resume. Cancellation leaves its response held.
    @MainActor @Observable final class GatewayStartupResumeGate {
        private struct Held {
            let id: Int
            let continuation: CheckedContinuation<Void, Never>
        }
        private var armed = 0
        private var held: [Held] = []
        private(set) var entered = 0
        private(set) var released = 0
        var summary: String {
            "armed=\(armed);entered=\(entered);pending=\(held.map { String($0.id) }.joined(separator: ","));released=\(released)"
        }
        func arm() { armed += 1 }
        func waitIfArmed() async {
            guard armed > 0 else { return }
            armed -= 1
            entered += 1
            let id = entered
            await withCheckedContinuation { held.append(Held(id: id, continuation: $0)) }
        }
        func releaseOldest() {
            guard !held.isEmpty else { return }
            let value = held.removeFirst()
            released += 1
            value.continuation.resume()
        }
    }

    @MainActor @Observable final class GatewayStartupStats {
        struct Stop { let id: String; let generation: Int }
        var visibilityReads = 0
        var cloudAvailabilityReads = 0
        var cloudIdentityReads = 0
        var appleReads = 0
        var gatewayStatusReads = 0
        var profileReads = 0
        var configurationReads = 0
        var blockedReads = 0
        var communityRequests = 0
        var publishCount = 0
        var cameraRegion: MKCoordinateRegion?
        var sourceCallSummary: String {
            "availability=\(cloudAvailabilityReads);identity=\(cloudIdentityReads);apple=\(appleReads);status=\(gatewayStatusReads)"
        }
        var cameraSummary: String {
            guard let region = cameraRegion else { return "unavailable" }
            return String(format: "%.6f,%.6f,%.6f,%.6f", region.center.latitude,
                          region.center.longitude, region.span.latitudeDelta, region.span.longitudeDelta)
        }
        var stops: [Stop] = []
        var stopRetryUsedFreshIdentity: Bool {
            guard stops.count >= 2 else { return false }
            return stops[0].id != stops[1].id && stops[1].generation > stops[0].generation
        }
    }

    @MainActor final class GatewayStartupPreviewFixture {
        static let accountID = "71000000-0000-4000-8000-000000000001"
        static let origin = "https://startup-preview.example.invalid"
        static let appleID = "synthetic-startup-apple"
        static let cloudID = "synthetic-startup-cloud"
        let gates = GatewayStartupGates()
        let stats = GatewayStartupStats()
        let resumeGate = GatewayStartupResumeGate()
        private let center = NotificationCenter()
        private let cloud: StartupCloud
        private let apple: StartupApple
        private let mode: String
        private let activation: GatewayRuntimeActivation
        private let api: StartupAccountAPI
        private let profile: StartupProfileDatabase
        private let onboarding: GatewayOnboardingStore
        private let storage = StartupMemoryStorage()
        private let root: URL
        private var runtime: GatewayApplicationRuntime?
        private var bootstrapFails: Bool
        var authenticationPhase: String {
            runtime.map { String(describing: $0.authentication.phase) } ?? "noRuntime"
        }
        var presentationID: String {
            // The runtime's handoff ID may outlive invalidation; ownership lives in the host.
            guard let runtime, let presentation = runtime.community.presentation,
                runtime.community.isCurrent(presentation.id)
            else { return "none" }
            return presentation.id.uuidString
        }
        var pauseState: String { runtime?.authentication.isCommunityAccessPaused == true ? "paused" : "active" }
        var retainedDraft: String {
            let value = runtime?.communityServices?.session.draft ?? ""
            return value.isEmpty ? "<empty>" : value
        }
        var coldCallSummary: String {
            "upload=\(gates.calls[.bootstrapUpload, default: 0]);photo=\(gates.calls[.bootstrapPhoto, default: 0]);profile=\(stats.profileReads);visibility=\(stats.visibilityReads);stop=\(stats.stops.count);config=\(stats.configurationReads);blocked=\(stats.blockedReads)"
        }
        func revokeIdentity() {
            apple.state = .revoked
            center.post(name: ASAuthorizationAppleIDProvider.credentialRevokedNotification, object: nil)
        }
        func changeCloudIdentity() { cloud.name = "synthetic-startup-changed-cloud" }

        init(mode: String) throws {
            guard ["held", "fresh", "stale-stop", "profile-failure", "bootstrap-failure"].contains(mode) else {
                throw GatewayFailure.configuration
            }
            self.mode = mode
            cloud = StartupCloud(gates: gates, resumeGate: resumeGate, stats: stats)
            apple = StartupApple(stats: stats)
            let application = try GatewayApplicationConfiguration(
                infoDictionary: ["EchoesGatewayApplication": [
                    "enabled": true, "origin": Self.origin, "container": "iCloud.mpvEcho.Echo",
                    "environment": "Development",
                ]], bundleIdentifier: "mpvEcho.Echo", expectedEnvironment: .development)
            activation = .application(application)
            bootstrapFails = mode == "bootstrap-failure"
            api = try StartupAccountAPI(gates: gates, stats: stats, staleStop: mode == "stale-stop")
            profile = StartupProfileDatabase(
                gates: gates, stats: stats, name: mode == "fresh" ? nil : "Zapisany profil",
                failRead: mode == "profile-failure")
            guard let preferences = UserDefaults(suiteName: "EchoesStartupPreview-" + UUID().uuidString) else {
                throw GatewayFailure.configuration
            }
            onboarding = GatewayOnboardingStore(preferences: preferences)
            if mode != "fresh" {
                onboarding.acceptRules(for: try PrivateAccountScope(
                    configuration: application.cloudKit, accountID: Self.accountID, cloudKitRecordName: Self.cloudID))
            }
            root = FileManager.default.temporaryDirectory.appendingPathComponent(
                "Echoes-startup-preview-" + UUID().uuidString, isDirectory: true)
            gates.note("fixtureCreated")
        }

        func makeRuntime() async throws -> GatewayApplicationRuntime {
            if let runtime { return runtime }
            gates.note("factoryStarted")
            // Seed through the actual controller contract; no private stored-session JSON is forged.
            let seed = GatewaySessionController(api: api, storage: storage)
            let challenge = try await api.challenge(purpose: .login)
            try await seed.signIn(
                challenge: challenge, identityToken: GatewaySecret("synthetic-startup-identity"),
                authorizationCode: GatewaySecret("synthetic-startup-code"),
                verifiedBinding: GatewayIdentityBinding(appleUserID: Self.appleID, cloudKitRecordName: Self.cloudID))
            await seed.suspendAccess()
            gates.note("sessionSeeded")
            let unavailable = StartupUnavailableAPI()
            let bootstrap = GatewayCommunityBootstrap(
                upload: { [gates] _ in
                    await gates.wait(.bootstrapUpload)
                    return nil
                },
                reportedPhoto: { [weak self, gates] _ in
                    await gates.wait(.bootstrapPhoto)
                    if self?.bootstrapFails == true {
                        self?.bootstrapFails = false
                        throw GatewayCommunityFailure.storage
                    }
                    return nil
                })
            let providers = GatewayRuntimeProviders(
                authenticationAPI: api, deletionAPI: unavailable, communityAPI: api,
                musicCharts: MusicChartsClient(origin: activation.configuration.origin, transport: StartupMusicCharts()),
                avatarMutationAPI: unavailable, avatarPreviewAPI: unavailable, avatarReadAPI: unavailable,
                avatarReviewAPI: unavailable, reportReviewAPI: unavailable,
                avatarReportReviewAPI: unavailable, avatarReportAPI: unavailable,
                sessionStorage: storage, deletionStorage: StartupMemoryStorage(),
                communityStorage: StartupCommunityStorage(), avatarReviewStorage: StartupMemoryStorage(),
                reportReviewStorage: StartupMemoryStorage(), avatarReportReviewStorage: StartupMemoryStorage(),
                avatarReportStorage: StartupMemoryStorage(),
                cloudKit: cloud, deletionCloudKit: StartupCloud(gates: nil, resumeGate: nil, stats: nil),
                apple: apple, authorizer: StartupAuthorizer(), deletionAuthorizer: StartupAuthorizer(),
                bootstrap: bootstrap, onboarding: onboarding, notificationCenter: center,
                now: { Date() }, cachesRoot: root.appendingPathComponent("Caches"),
                supportRoot: root.appendingPathComponent("Support"),
                simulatedCoordinate: PreviewCommunityClient.center,
                makeProfileDatabase: { [profile] _, _, _ in profile },
                makePrivateCleanup: { _, _ in StartupUnavailableCleanup() })
            let current = try GatewayApplicationRuntime(activation: activation, providers: providers)
            runtime = current
            gates.note("runtimeCreated")
            return current
        }
    }

    private struct StartupMusicCharts: GatewayHTTPTransport {
        nonisolated func send(_ request: URLRequest) async throws -> GatewayHTTPResponse {
            guard request.url?.path == "/v1/music-charts" else { throw URLError(.badURL) }
            let body = Data("""
                {"countryCode":"PL","today":{"source":"Źródło testowe","url":"https://example.invalid",
                "songs":[{"id":"test-1","title":"Utwór testowy","artist":"Wykonawca testowy","url":"https://example.invalid/test-1"}]},
                "thisMonth":null,"world":null}
                """.utf8)
            return .init(status: 200, contentType: "application/json", retryAfter: nil, body: body)
        }
    }

    @MainActor private final class StartupCloud: CloudKitAccountSource {
        let gates: GatewayStartupGates?
        let resumeGate: GatewayStartupResumeGate?
        let stats: GatewayStartupStats?
        var name = GatewayStartupPreviewFixture.cloudID
        init(gates: GatewayStartupGates?, resumeGate: GatewayStartupResumeGate?, stats: GatewayStartupStats?) {
            self.gates = gates
            self.resumeGate = resumeGate
            self.stats = stats
        }
        func availability() async throws -> CloudKitAccountAvailability {
            stats?.cloudAvailabilityReads += 1
            await gates?.wait(.authentication)
            await resumeGate?.waitIfArmed()
            return .available
        }
        func userRecordName() async throws -> String {
            stats?.cloudIdentityReads += 1
            return name
        }
    }
    @MainActor private final class StartupApple: AppleGatewayIdentitySource {
        let stats: GatewayStartupStats
        var state = AppleGatewayCredentialState.authorized
        init(stats: GatewayStartupStats) { self.stats = stats }
        func credentialState(userID: String) async throws -> AppleGatewayCredentialState {
            stats.appleReads += 1
            return state
        }
    }
    @MainActor private final class StartupAuthorizer: AppleGatewayAuthorizer {
        func authorize(challenge: GatewayChallenge) async throws -> AppleGatewayProof {
            // This restored-session fixture never opens an interactive sheet.
            throw GatewayFailure.configuration
        }
        func cancel() {}
    }
    @MainActor private final class StartupProfileDatabase: PrivateProfileDatabase {
        let gates: GatewayStartupGates
        let stats: GatewayStartupStats
        private var name: String?
        private var failRead: Bool
        init(gates: GatewayStartupGates, stats: GatewayStartupStats, name: String?, failRead: Bool) {
            self.gates = gates
            self.stats = stats
            self.name = name
            self.failRead = failRead
        }
        func fetchProfile(scope: PrivateAccountScope) async throws -> CKRecord? {
            stats.profileReads += 1
            let snapshot = try name.map {
                try PrivateProfileRecordCodec.encode(.init(displayName: $0), updating: nil, scope: scope)
            }
            await gates.wait(.profile)
            if failRead {
                failRead = false
                throw CKError(.networkUnavailable)
            }
            return snapshot
        }
        func saveProfile(_ record: CKRecord, scope: PrivateAccountScope) async throws -> CKRecord {
            name = try PrivateProfileRecordCodec.decode(record, scope: scope).displayName
            return record
        }
        func deleteProfile(scope: PrivateAccountScope) async throws { name = nil }
    }
    @MainActor private final class StartupUnavailableCleanup: GatewayPrivateAccountCleanup {
        func step(
            scope: PrivateAccountScope, deletionID: String, cursor: PrivateCleanupCursor?,
            authorizeDeletion: @escaping @MainActor (PrivateAccountScope) async throws -> Void
        ) async throws -> PrivateCleanupStep { throw GatewayFailure.configuration }
    }

    /// Separate instances isolate credentials and each journal. All storage remains process-local.
    private final class StartupMemoryStorage: GatewaySessionStorage, GatewayDeletionStorage,
        GatewayAvatarReviewJournalStorage, GatewayReportReviewJournalStorage,
        GatewayAvatarReportReviewJournalStorage, GatewayAvatarReportJournalStorage, @unchecked Sendable
    {
        private let lock = NSLock()
        private var credential: Data?
        private var rows: [String: Data] = [:]
        func read() throws -> Data? { lock.withLock { credential } }
        func write(_ value: Data) throws { lock.withLock { credential = value } }
        private func read(_ key: String) -> Data? { lock.withLock { rows[key] } }
        private func write(_ data: Data, key: String) { lock.withLock { rows[key] = data } }
        func read(scope: GatewayAvatarReviewScope) throws -> Data? { read(scope.storageIdentifier) }
        func write(_ data: Data, scope: GatewayAvatarReviewScope) throws { write(data, key: scope.storageIdentifier) }
        func read(scope: GatewayReportReviewScope) throws -> Data? { read(scope.storageIdentifier) }
        func write(_ data: Data, scope: GatewayReportReviewScope) throws { write(data, key: scope.storageIdentifier) }
        func read(scope: GatewayAvatarReportReviewScope) throws -> Data? { read(scope.storageIdentifier) }
        func write(_ data: Data, scope: GatewayAvatarReportReviewScope) throws { write(data, key: scope.storageIdentifier) }
        func read(scope: GatewayAvatarReportScope) throws -> Data? { read(scope.storageIdentifier) }
        func write(_ data: Data, scope: GatewayAvatarReportScope) throws { write(data, key: scope.storageIdentifier) }
        func erase(owner: PrivateAccountScope) throws { lock.withLock { rows.removeAll() } }
    }

    @MainActor private final class StartupCommunityStorage: GatewayCommunityJournalStorage {
        private var rows: [String: Data] = [:]
        func read(scope: GatewayCommunityScope) throws -> Data? { rows[scope.digest] }
        func write(_ data: Data, scope: GatewayCommunityScope) throws { rows[scope.digest] = data }
        func remove(scope: GatewayCommunityScope) throws { rows[scope.digest] = nil }
    }

    nonisolated private func startupDecode<Value: Decodable>(_ fields: [String: Any]) throws -> Value {
        try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: fields))
    }

    private actor StartupAccountAPI: GatewayAuthenticationAPI, GatewayCommunityAPI {
        nonisolated let origin = "https://startup-preview.example.invalid"
        let gates: GatewayStartupGates
        let stats: GatewayStartupStats
        let pair: GatewaySessionPair
        var generation = 0
        var staleStop: Bool
        init(gates: GatewayStartupGates, stats: GatewayStartupStats, staleStop: Bool) throws {
            self.gates = gates
            self.stats = stats
            self.staleStop = staleStop
            let now = Int(Date().timeIntervalSince1970)
            pair = try startupDecode([
                "protocolVersion": 1, "accountID": "71000000-0000-4000-8000-000000000001",
                "sessionToken": "synthetic-startup-access", "expiresAt": now + 600,
                "renewalToken": "synthetic-startup-renewal", "renewalExpiresAt": now + 7200,
            ])
        }
        func challenge(purpose: GatewayChallengePurpose) async throws -> GatewayChallenge {
            try startupDecode([
                "protocolVersion": 1, "challengeID": UUID().uuidString.lowercased(),
                "nonce": String(repeating: "a", count: 43),
                "expiresAt": Int(Date().timeIntervalSince1970) + 300,
            ])
        }
        func login(challengeID: String, identityToken: GatewaySecret, authorizationCode: GatewaySecret)
            async throws -> GatewaySessionPair { pair }
        func renew(token: GatewaySecret) async throws -> GatewaySessionPair { pair }
        func session(token: GatewaySecret) async throws -> GatewaySessionStatus {
            await MainActor.run { stats.gatewayStatusReads += 1 }
            return try startupDecode([
                "protocolVersion": 1, "accountID": pair.accountID, "expiresAt": pair.expiresAt,
            ])
        }
        func logout(token: GatewaySecret) async throws {}
        func logoutAll(token: GatewaySecret) async throws {}
        func resetSessions(challengeID: String, identityToken: GatewaySecret, expectedAccountID: String?) async throws {}
        private func presenceID() -> String {
            func digest(_ value: String) -> String {
                SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
            }
            let owner = digest("echoes/public-owner/v1\0" + pair.accountID)
            let logical = digest("echoes/public-logical/v1\0singleton")
            return "community-v1-presence-" + digest("echoes/public-record/v1\0" + owner + "\0presence\0" + logical)
        }
        func perform(_ operation: GatewayCommunityOperation, token: GatewaySecret) async throws -> GatewayCommunityReply {
            await MainActor.run { stats.communityRequests += 1 }
            let value: GatewayCommunityValue
            switch operation {
            case .visibility:
                await MainActor.run { stats.visibilityReads += 1 }
                value = .generation(generation)
            case .stop(let id, let previous):
                await MainActor.run { stats.stops.append(.init(id: id, generation: previous)) }
                await gates.wait(.connection)
                if staleStop {
                    staleStop = false
                    generation = previous + 1
                    throw GatewayCommunityFailure.stale
                }
                guard previous == generation else { throw GatewayCommunityFailure.stale }
                generation += 1
                value = .publication(id: presenceID(), generation: generation, visible: false)
            case .publish(_, _, _, _, _, _, let expected):
                guard expected == generation else { throw GatewayCommunityFailure.stale }
                await MainActor.run { stats.publishCount += 1 }
                value = .publication(id: presenceID(), generation: generation, visible: true)
            case .configuration:
                await MainActor.run { stats.configurationReads += 1 }
                value = .configuration(supportURL: nil)
            case .blocked:
                await MainActor.run { stats.blockedReads += 1 }
                value = .blocked([])
            case .nearby:
                value = .nearby([
                    .init(
                        id: "71000000-0000-4000-8000-000000000002", name: "Maja",
                        coordinate: .init(latitude: 51.112, longitude: 17.034),
                        lastSong: "Echoes", appleMusicID: "",
                        expiresAt: Date().addingTimeInterval(600).timeIntervalSince1970 * 1000)
                ])
            case .messages: value = .messages(.init(messages: [], nextCursor: nil))
            case .profile: value = .profile(nil)
            default: throw GatewayFailure.configuration
            }
            return .init(serverTime: Date(), value: value)
        }
    }

    /// Unrelated panels remain closed without constructing any live HTTP transport.
    private struct StartupUnavailableAPI: GatewayAccountDeletionAPI, GatewayAvatarMutationAPI,
        GatewayAvatarOwnerPreviewAPI, GatewayAvatarReadAPI, GatewayAvatarReviewAPI,
        GatewayReportReviewAPI, GatewayAvatarReportReviewAPI, GatewayAvatarReportAPI
    {
        let origin = "https://startup-preview.example.invalid"
        func deletionChallenge(recovering: Bool) async throws -> GatewayChallenge { throw GatewayFailure.configuration }
        func requestDeletion(ticket: GatewayDeletionTicket, proof: GatewayDeletionProof?) async throws -> GatewayDeletionStatus { throw GatewayFailure.configuration }
        func recoverDeletion(proof: GatewayDeletionProof) async throws -> GatewayRecoveredDeletion { throw GatewayFailure.configuration }
        func deletionStatus(ticket: GatewayDeletionTicket) async throws -> GatewayDeletionStatus { throw GatewayFailure.configuration }
        func acknowledgePrivateCleanup(ticket: GatewayDeletionTicket) async throws -> GatewayDeletionStatus { throw GatewayFailure.configuration }
        func perform(_ operation: GatewayAvatarMutation, token: GatewaySecret) async throws -> GatewayAvatarOwnerSnapshot { throw GatewayFailure.configuration }
        func preview(_ query: GatewayAvatarOwnerPreviewQuery, token: GatewaySecret) async throws -> GatewayAvatarOwnerPreview { throw GatewayFailure.configuration }
        func read(_ query: GatewayAvatarQuery, token: GatewaySecret) async throws -> GatewayAvatarReply { throw GatewayFailure.configuration }
        func queue(token: GatewaySecret) async throws -> [GatewayAvatarReviewItem] { throw GatewayFailure.configuration }
        func inspect(_ item: GatewayAvatarReviewItem, token: GatewaySecret) async throws -> GatewayAvatarReviewInspection { throw GatewayFailure.configuration }
        func decide(_ intent: GatewayAvatarReviewDecisionIntent, token: GatewaySecret) async throws -> GatewayAvatarReviewDecisionResult { throw GatewayFailure.configuration }
        func recover(_ intent: GatewayAvatarReviewRecoveryIntent, token: GatewaySecret) async throws -> GatewayAvatarReviewRecoveryResult { throw GatewayFailure.configuration }
        func queue(after: GatewayReportReviewCursor?, token: GatewaySecret) async throws -> GatewayReportReviewPage { throw GatewayFailure.configuration }
        func inspect(_ item: GatewayReportReviewItem, token: GatewaySecret) async throws -> GatewayReportReviewInspection { throw GatewayFailure.configuration }
        func decide(_ intent: GatewayReportReviewDecisionIntent, token: GatewaySecret) async throws -> GatewayReportReviewDecisionResult { throw GatewayFailure.configuration }
        func recover(_ intent: GatewayReportReviewRecoveryIntent, token: GatewaySecret) async throws -> GatewayReportReviewRecoveryResult { throw GatewayFailure.configuration }
        func queue(after: GatewayAvatarReportReviewCursor?, token: GatewaySecret) async throws -> GatewayAvatarReportReviewPage { throw GatewayFailure.configuration }
        func inspect(_ item: GatewayAvatarReportReviewItem, token: GatewaySecret) async throws -> GatewayAvatarReportReviewInspection { throw GatewayFailure.configuration }
        func decide(_ intent: GatewayAvatarReportReviewDecisionIntent, token: GatewaySecret) async throws -> GatewayAvatarReportReviewDecisionResult { throw GatewayFailure.configuration }
        func recover(_ intent: GatewayAvatarReportReviewRecoveryIntent, token: GatewaySecret) async throws -> GatewayAvatarReportReviewRecoveryResult { throw GatewayFailure.configuration }
        func submit(_ submission: GatewayAvatarReportSubmission, token: GatewaySecret) async throws -> GatewayAvatarReportResult { throw GatewayFailure.configuration }
        func recover(_ identity: GatewayAvatarReportIdentity, token: GatewaySecret) async throws -> GatewayAvatarReportResult { throw GatewayFailure.configuration }
        func cancel(_ identity: GatewayAvatarReportIdentity, token: GatewaySecret) async throws -> GatewayAvatarReportResult { throw GatewayFailure.configuration }
    }
#endif
