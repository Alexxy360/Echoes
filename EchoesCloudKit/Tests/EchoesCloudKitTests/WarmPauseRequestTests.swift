import CloudKit
import EchoesCore
import Foundation
import Testing

@testable import EchoesCloudKit

private let pauseDate = Date(timeIntervalSince1970: 1_800_000_000)
private let pauseOwner = "11111111-1111-4111-8111-111111111111"
private let pauseRequestID = "22222222-2222-4222-8222-222222222222"
private let pausePosition = Coordinate(latitude: 51.11, longitude: 17.03)

@MainActor private final class PauseJournalStorage: GatewayCommunityJournalStorage {
    var data: [String: Data] = [:]
    var writes = 0
    var isLocked = false
    func read(scope: GatewayCommunityScope) throws -> Data? {
        guard !isLocked else { throw GatewayCommunityFailure.storage }
        return data[scope.digest]
    }
    func write(_ value: Data, scope: GatewayCommunityScope) throws { writes += 1; data[scope.digest] = value }
    func remove(scope: GatewayCommunityScope) throws { data.removeValue(forKey: scope.digest) }
}

@MainActor private final class PauseAuthorization: GatewayCommunityAuthorizationSource {
    var communityAuthorization: GatewayCommunityAuthorization?
    var retainedAuthorization: GatewayCommunityAuthorization?
    var communityPresentationAuthorization: GatewayCommunityAuthorization? {
        communityAuthorization ?? retainedAuthorization
    }
    var holdToken = false
    var tokenWaiter: CheckedContinuation<Void, Never>?
    var rejections = 0
    init() throws {
        communityAuthorization = try .init(accountID: pauseOwner,
            binding: .init(appleUserID: "apple-A", cloudKitRecordName: "cloud-A"), revision: UUID())
    }
    func communityAccessToken(for expected: GatewayCommunityAuthorization) async throws -> GatewaySecret {
        guard expected == communityAuthorization else { throw GatewayFailure.superseded }
        if holdToken {
            holdToken = false
            await withCheckedContinuation { tokenWaiter = $0 }
        }
        return try GatewaySecret(pauseOwner + "." + String(repeating: "a", count: 43))
    }
    func rejectCommunityAccess(for expected: GatewayCommunityAuthorization) async {
        guard expected == communityAuthorization else { return }
        rejections += 1
        communityAuthorization = nil
    }
    func releaseToken() { tokenWaiter?.resume(); tokenWaiter = nil }
}

private actor PauseCommunityAPI: GatewayCommunityAPI {
    nonisolated let origin = "https://pause.example.invalid"
    private var operations: [GatewayCommunityOperation] = []
    private var holdNext = false
    private var nextFailure: GatewayFailure?
    private var waiter: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    func hold(failure: GatewayFailure? = nil) { holdNext = true; nextFailure = failure }
    func waitForHold() async {
        if waiter != nil { return }
        await withCheckedContinuation { observer = $0 }
    }
    func release() { waiter?.resume(); waiter = nil }
    func captured() -> [GatewayCommunityOperation] { operations }
    func perform(_ operation: GatewayCommunityOperation, token: GatewaySecret) async throws -> GatewayCommunityReply {
        operations.append(operation)
        let failure = nextFailure
        nextFailure = nil
        if holdNext {
            holdNext = false
            await withCheckedContinuation {
                waiter = $0
                observer?.resume()
                observer = nil
            }
        }
        if let failure { throw failure }
        switch operation {
        case .backgroundPresenceLease:
            return .init(serverTime: pauseDate, value: .backgroundPresenceLease(
                token: try GatewaySecret("scoped"), expiresAt: pauseDate.addingTimeInterval(3600)))
        case .nearby: return .init(serverTime: pauseDate, value: .nearby([]))
        case .send(let id, let name, let text, _):
            let time = pauseDate.timeIntervalSince1970 * 1000
            return .init(serverTime: pauseDate, value: .sent(.init(
                id: communityOwnedRecordName(accountID: pauseOwner, kind: "message", logicalID: id),
                text: text, senderName: name, senderID: pauseOwner, timestamp: time, expiresAt: time + 7_200_000)))
        default: throw GatewayCommunityFailure.unavailable
        }
    }

    func performBackgroundPresence(_ operation: GatewayCommunityOperation, token: GatewaySecret)
        async throws -> GatewayCommunityReply
    {
        guard token == (try GatewaySecret("scoped")) else { throw GatewayFailure.signInRequired }
        let generation: Int, visible: Bool
        switch operation {
        case .publish(_, _, _, _, _, _, let expected): generation = expected; visible = true
        case .stop(_, let previous): generation = previous + 1; visible = false
        default: throw GatewayCommunityFailure.invalidInput
        }
        operations.append(operation)
        return .init(serverTime: pauseDate, value: .publication(
            id: communityOwnedRecordName(accountID: pauseOwner, kind: "presence", logicalID: "singleton"),
            generation: generation, visible: visible))
    }
}

@MainActor private func pauseClient(
    source: PauseAuthorization, storage: PauseJournalStorage, api: PauseCommunityAPI
) throws -> GatewayCommunityClient {
    try .init(api: api, configuration: .init(origin: URL(string: api.origin)!),
        cloudKit: .init(containerIdentifier: "iCloud.mpvEcho.Echo", environment: .development),
        authorization: source, storage: storage, coordinate: { pausePosition }, now: { pauseDate })
}

@Test @MainActor func backgroundLeaseWorksWithLockedJournalAndFailsAfterAccountInvalidation() async throws {
    let source = try PauseAuthorization(), storage = PauseJournalStorage(), api = PauseCommunityAPI()
    let client = try pauseClient(source: source, storage: storage, api: api)
    _ = try await client.connect()
    let lease = try await client.prepareBackgroundPresence(generation: 5)
    let durableData = storage.data
    source.retainedAuthorization = source.communityAuthorization
    source.communityAuthorization = nil
    client.pauseRequests()
    storage.isLocked = true
    let fix = LocationFix(coordinate: pausePosition, accuracy: 10, measuredAt: pauseDate)
    try await client.publishInBackground(
        lease: lease, requestID: pauseRequestID, name: "Maja", fix: fix, song: "Utwór", songID: "123")
    try await client.stopInBackground(lease: lease, requestID: UUID().uuidString.lowercased())
    #expect(storage.data == durableData)
    await #expect(throws: GatewayCommunityFailure.superseded) {
        try await client.nearby(coordinate: pausePosition)
    }
    source.retainedAuthorization = nil
    await #expect(throws: GatewayFailure.superseded) {
        try await client.publishInBackground(
            lease: lease, requestID: pauseRequestID, name: "Maja", fix: fix, song: "Utwór", songID: "123")
    }
    #expect(await api.captured().count == 3)
}

@Test @MainActor func warmPauseRejectsTheOldTokenBeforeDispatchWithoutOpeningAnotherJournalLease() async throws {
    let source = try PauseAuthorization(), storage = PauseJournalStorage(), api = PauseCommunityAPI()
    let client = try pauseClient(source: source, storage: storage, api: api)
    _ = try await client.connect()
    let journal = storage.data, writes = storage.writes
    let authorization = source.communityAuthorization
    source.holdToken = true
    let old = Task { try await client.nearby(coordinate: pausePosition) }
    while source.tokenWaiter == nil { await Task.yield() }
    client.pauseRequests()
    source.communityAuthorization = nil
    source.communityAuthorization = authorization
    source.releaseToken()
    await #expect(throws: GatewayCommunityFailure.superseded) { try await old.value }
    #expect(await api.captured().isEmpty)
    #expect(storage.data == journal && storage.writes == writes)
    _ = try await client.nearby(coordinate: pausePosition)
    #expect(await api.captured().count == 1)
}

@Test @MainActor func warmPausePreservesPendingSendIdentityAndRejectsAnOldSuccessfulReply() async throws {
    let source = try PauseAuthorization(), storage = PauseJournalStorage(), api = PauseCommunityAPI()
    let client = try pauseClient(source: source, storage: storage, api: api)
    _ = try await client.connect()
    await api.hold()
    let old = Task {
        try await client.send(text: "Hej", name: "Maja", coordinate: pausePosition, requestID: pauseRequestID)
    }
    await api.waitForHold()
    let savedPending = try client.pendingMessage()
    let pending = try #require(savedPending), journal = storage.data, writes = storage.writes
    client.pauseRequests()
    #expect(try client.pendingMessage() == pending)
    #expect(storage.data == journal && storage.writes == writes)
    // The old busy slot cannot prevent an explicit retry of the same durable operation.
    _ = try await client.send(text: pending.text, name: pending.name, coordinate: pending.coordinate, requestID: pending.requestID)
    #expect(try client.pendingMessage() == nil)
    await api.release()
    await #expect(throws: GatewayCommunityFailure.superseded) { try await old.value }
    let sends = await api.captured()
    #expect(sends.count == 2 && sends[0] == sends[1])
    #expect(try client.pendingMessage() == nil)
}

@Test @MainActor func warmPauseRejectsAnOldUnauthorizedReplyWithoutRevokingTheResumedGrant() async throws {
    let source = try PauseAuthorization(), storage = PauseJournalStorage(), api = PauseCommunityAPI()
    let client = try pauseClient(source: source, storage: storage, api: api)
    _ = try await client.connect()
    let authorization = source.communityAuthorization
    await api.hold(failure: .signInRequired)
    let old = Task { try await client.nearby(coordinate: pausePosition) }
    await api.waitForHold()
    client.pauseRequests()
    await api.release()
    await #expect(throws: GatewayCommunityFailure.superseded) { try await old.value }
    #expect(source.rejections == 0 && source.communityAuthorization == authorization)
    _ = try await client.nearby(coordinate: pausePosition)
}

@MainActor private final class PauseProfileAccount: CloudKitAccountSource {
    func availability() async throws -> CloudKitAccountAvailability { .available }
    func userRecordName() async throws -> String { "cloud-A" }
}

@MainActor private final class PauseProfileDatabase: PrivateProfileDatabase {
    var stored: CKRecord?
    var holdFetch = false, holdSave = false
    var fetchWaiter: CheckedContinuation<CKRecord?, Never>?
    var saveWaiter: CheckedContinuation<CKRecord, Never>?
    var heldSave: CKRecord?
    var fetches = 0
    var lastSaved: CKRecord?
    func fetchProfile(scope: PrivateAccountScope) async throws -> CKRecord? {
        fetches += 1
        if holdFetch { holdFetch = false; return await withCheckedContinuation { fetchWaiter = $0 } }
        return stored
    }
    func saveProfile(_ record: CKRecord, scope: PrivateAccountScope) async throws -> CKRecord {
        lastSaved = record
        if holdSave {
            holdSave = false
            heldSave = record
            return await withCheckedContinuation { saveWaiter = $0 }
        }
        stored = record
        return record
    }
    func deleteProfile(scope: PrivateAccountScope) async throws { stored = nil }
}

@MainActor private func pauseProfileScope() throws -> PrivateAccountScope {
    try .init(configuration: .init(containerIdentifier: "iCloud.example.test", environment: .development),
        accountID: pauseOwner, cloudKitRecordName: "cloud-A")
}
@MainActor private func pauseProfileRecord(_ name: String) throws -> CKRecord {
    let record = try PrivateProfileRecordCodec.encode(.init(displayName: name), updating: nil, scope: pauseProfileScope())
    record["futureField"] = "keep" as NSString
    return record
}
@MainActor private func pauseProfileStore(account: CloudKitAccountSession, database: PauseProfileDatabase) throws -> PrivateProfileStore {
    let scope = try pauseProfileScope()
    return .init(account: account, scope: { scope }, database: database, authorizeRead: { _ in })
}

@Test @MainActor func warmProfilePauseRestoresItsLoadedSnapshotAndRejectsALateRefresh() async throws {
    let account = CloudKitAccountSession(source: PauseProfileAccount()), database = PauseProfileDatabase()
    await account.refresh()
    database.stored = try pauseProfileRecord("Przed")
    let store = try pauseProfileStore(account: account, database: database)
    await store.load()
    database.holdFetch = true
    let old = Task { await store.load() }
    while database.fetchWaiter == nil { await Task.yield() }
    store.pauseRequestsKeepingCache()
    #expect(store.profile?.displayName == "Przed" && store.didLoad && !store.isBusy)
    #expect(await store.save(displayName: "Po"))
    #expect(database.lastSaved?["futureField"] as? String == "keep")
    database.fetchWaiter?.resume(returning: try pauseProfileRecord("Spóźniony"))
    database.fetchWaiter = nil
    await old.value
    #expect(store.profile?.displayName == "Po" && store.didLoad && !store.isBusy)
    #expect(database.fetches == 2)
}

@Test @MainActor func warmProfilePauseRejectsAnOldSaveAfterANewerSameScopeSave() async throws {
    let account = CloudKitAccountSession(source: PauseProfileAccount()), database = PauseProfileDatabase()
    await account.refresh()
    database.stored = try pauseProfileRecord("Przed")
    let store = try pauseProfileStore(account: account, database: database)
    await store.load()
    database.holdSave = true
    let old = Task { await store.save(displayName: "Spóźniony") }
    while database.saveWaiter == nil { await Task.yield() }
    store.pauseRequestsKeepingCache()
    #expect(store.profile?.displayName == "Przed" && store.didLoad && !store.isBusy)
    #expect(await store.save(displayName: "Nowy"))
    database.saveWaiter?.resume(returning: try #require(database.heldSave))
    database.saveWaiter = nil
    #expect(await old.value == false)
    #expect(store.profile?.displayName == "Nowy" && store.didLoad && !store.isBusy)
    account.invalidate()
    #expect(store.profile == nil && !store.didLoad)
}
