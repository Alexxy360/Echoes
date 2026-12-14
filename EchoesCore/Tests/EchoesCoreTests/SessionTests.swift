import Foundation
import Testing

@testable import EchoesCore

@MainActor @Test func sessionRefreshPreservesThenReplacesAndClearsAvatarVersions() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    session.isChatOpen = true
    for version in ["68000000-0000-4000-8000-000000000001", "68000000-0000-4000-8000-000000000002", nil] {
        let timestamp = clock.date.timeIntervalSince1970 * 1000
        client.profiles = [
            .init(
                id: "peer", name: "Maja", coordinate: clock.fix.coordinate,
                lastSong: "", appleMusicID: "", expiresAt: timestamp + 600000, avatarVersionID: version)
        ]
        client.page = .init(
            messages: [
                .init(
                    id: "message", text: "Hej", senderName: "Maja", senderID: "peer",
                    timestamp: timestamp, expiresAt: timestamp + 7_200_000, avatarVersionID: version)
            ], nextCursor: nil)
        await session.refreshUsers()
        await session.refreshMessages()
        #expect(session.users.count == 1 && session.users[0].avatarVersionID == version)
        #expect(session.messages.count == 1 && session.messages[0].avatarVersionID == version)
    }
    session.invalidateForAccountChange()
    #expect(session.users.isEmpty && session.messages.isEmpty)
}

@MainActor
private final class MockClient: CommunityClient {
    var serverTimeOffset: TimeInterval = 0
    var sendFails = false
    var sendIDs: [String] = []
    var publishCount = 0
    var publishedCoordinate: Coordinate?
    var publishedTrack = ""
    var nearbyCoordinate: Coordinate?
    var stopCount = 0
    var messageReads = 0
    var onPublish: (() async -> Void)?
    var onNearby: (() async -> Void)?
    var onConfiguration: (() async -> Void)?
    var onSend: (() async -> Void)?
    var onStop: (() async -> Void)?
    var onBlock: (() async throws -> Void)?
    var uid = "viewer"
    var blockReads = 0
    var deleteCalls = 0
    var pending: PendingCommunityMessage?
    var page = MessagePage(messages: [], nextCursor: nil)
    var pageExpired = false
    var profiles: [NearbyProfile] = []
    func connect() async throws -> String { uid }
    func configuration() async throws -> URL? {
        await onConfiguration?()
        return nil
    }
    func visibilityGeneration() async throws -> Int { stopCount }
    func publish(
        name: String, coordinate: Coordinate, measuredAt: Date, song: String, songID: String,
        generation: Int
    ) async throws {
        publishCount += 1
        publishedCoordinate = coordinate
        publishedTrack = song
        await onPublish?()
    }
    func stopSharing() async throws -> Int {
        stopCount += 1
        let result = stopCount
        await onStop?()
        return result
    }
    func nearby(coordinate: Coordinate) async throws -> [NearbyProfile] {
        nearbyCoordinate = coordinate
        await onNearby?()
        return profiles
    }
    func messages(coordinate: Coordinate, cursor: String?, knownIDs: [String]) async throws
        -> MessagePage
    {
        messageReads += 1
        if pageExpired { throw CommunityPageFailure.cursorExpired }
        return page
    }
    func send(text: String, name: String, coordinate: Coordinate, requestID: String) async throws
        -> ChatMessage
    {
        sendIDs.append(requestID)
        await onSend?()
        if sendFails { throw ValidationError.message }
        return .init(
            id: requestID, text: text, senderName: name, senderID: "viewer",
            timestamp: Date().timeIntervalSince1970 * 1000,
            expiresAt: Date().addingTimeInterval(7200).timeIntervalSince1970 * 1000)
    }
    func block(userID: String, blocked: Bool) async throws { try await onBlock?() }
    func blockedUsers() async throws -> [String] {
        blockReads += 1
        return []
    }
    func report(messageID: String, reason: String) async throws {}
    func deleteOwnData() async throws { deleteCalls += 1 }
    func pendingMessage() throws -> PendingCommunityMessage? { pending }
    func outgoingMessageID(requestID: String) throws -> String? { requestID }
    func forgetPendingMessage(_ expected: PendingCommunityMessage) throws {
        guard pending == expected else { throw PendingMessageFailure.changed }
        pending = nil
    }
}

@MainActor
private final class Clock {
    var date = Date()
    var fix: LocationFix {
        .init(coordinate: .init(latitude: 51.11, longitude: 17.03), accuracy: 10, measuredAt: date)
    }
}

@MainActor @Test func rapidVisibilityRestartWaitsWithoutDelayingPrivacyStopOrPublishingAutomatically() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.setSharing(true)
    #expect(session.isSharing && client.publishCount == 1)

    let stopsBefore = client.stopCount
    await session.setSharing(false)
    #expect(!session.isSharing && client.stopCount == stopsBefore + 1)
    await session.setSharing(true)
    #expect(!session.isSharing && client.publishCount == 1)
    #expect(session.errorMessage == nil)
    #expect(session.sharingCooldownSeconds == 5)

    clock.date += 4.1
    #expect(session.sharingCooldownSeconds == 1)
    await session.setSharing(true)
    #expect(client.publishCount == 1)
    clock.date += 0.9
    await session.tick()
    #expect(session.sharingCooldownSeconds == 0)
    #expect(!session.isSharing && client.publishCount == 1)
    await session.setSharing(true)
    #expect(session.isSharing && client.publishCount == 2)
}

@MainActor @Test func visibilityCooldownDoesNotCarryThePreviousAccountsPublicationIntoANewSession() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Pierwszy")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.setSharing(true)
    #expect(session.sharingCooldownSeconds == 5)
    session.invalidateForAccountChange()
    #expect(session.sharingCooldownSeconds == 0)
    client.uid = "another-account"
    await session.connect(name: "Drugi")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.setSharing(true)
    #expect(session.userID == "another-account" && session.isSharing && client.publishCount == 2)
}

@MainActor @Test func failedSendPreservesDraftAndRetryReusesIdempotencyKey() async {
    let client = MockClient()
    let tested = CommunitySession(client: client)
    await tested.connect(name: "Gość")
    await tested.setForeground(true)
    tested.updateLocation(Clock().fix)
    tested.draft = "Ważna wiadomość"
    client.sendFails = true
    #expect(await tested.sendDraft() == false)
    #expect(tested.draft == "Ważna wiadomość")
    client.sendFails = false
    #expect(await tested.sendDraft())
    #expect(tested.draft.isEmpty)
    #expect(client.sendIDs.count == 2 && client.sendIDs[0] == client.sendIDs[1])
}

@MainActor @Test func noLocationDoesNotDropTextOrInvokeSend() async {
    let client = MockClient()
    let tested = CommunitySession(client: client)
    await tested.connect(name: "Gość")
    await tested.setForeground(true)
    tested.draft = "Zachowaj mnie"
    #expect(await tested.sendDraft() == false)
    #expect(tested.draft == "Zachowaj mnie")
    #expect(client.sendIDs.isEmpty)
}

@MainActor @Test func enteringAndReadingNeverPublishesWithoutOptIn() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.tick()
    #expect(!session.isSharing)
    #expect(client.publishCount == 0)
    await session.setSharing(true)
    #expect(session.isSharing && client.publishCount == 1)
    await session.setForeground(false)
    #expect(!session.isSharing)
    await session.setForeground(true)
    await session.tick()
    #expect(client.publishCount == 1)
}

@MainActor @Test func musicUpdatesWithoutChangingLocation() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.setSharing(true)
    clock.date.addTimeInterval(6)
    session.updateTrack(title: "Inny utwór", id: "123")
    await session.tick()
    #expect(client.publishCount == 2)
}

@MainActor @Test(arguments: PresenceRefreshInterval.allCases)
func presenceSettingsSchedulePublicationsAndKeepExactCoordinatesForNearbyReads(
    _ interval: PresenceRefreshInterval
) async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    session.configurePresence(refreshInterval: interval, locationPrecision: .tenKilometers)
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    session.updateTrack(title: "Pierwszy", id: "123")
    await session.setSharing(true)
    #expect(client.publishedCoordinate == PresenceLocationPrecision.tenKilometers.approximate(clock.fix.coordinate))
    #expect(client.publishedCoordinate != clock.fix.coordinate)
    #expect(client.publishedTrack == "Pierwszy")

    session.updateTrack(title: "Drugi", id: "234")
    clock.date.addTimeInterval(TimeInterval(interval.rawValue - 1))
    session.updateLocation(clock.fix)
    await session.tick()
    #expect(client.publishCount == 1)
    #expect(client.nearbyCoordinate == clock.fix.coordinate)
    #expect(session.secondsUntilPresencePublication == 1)

    clock.date.addTimeInterval(1)
    await session.tick()
    #expect(client.publishCount == 2)
    #expect(client.publishedTrack == "Drugi")

    session.pauseForBackground(keepingPresence: true)
    clock.date.addTimeInterval(TimeInterval(interval.rawValue))
    session.confirmBackgroundPresencePublication(title: "Trzeci", songID: "345", at: clock.date)
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    session.updateTrack(title: "Trzeci", id: "345")
    await session.tick()
    #expect(client.publishCount == 2)

    // The preference takes effect promptly, as does clearing a track.
    clock.date.addTimeInterval(5)
    session.configurePresence(refreshInterval: interval, locationPrecision: .twoKilometers)
    session.updateTrack(title: "", id: "")
    await session.tick()
    #expect(client.publishCount == 3)
    #expect(client.publishedTrack == "")
    #expect(client.publishedCoordinate == PresenceLocationPrecision.twoKilometers.approximate(clock.fix.coordinate))
}

@Test(arguments: PresenceLocationPrecision.allCases)
func presenceApproximationProducesValidStablePointsIncludingAtDateline(_ precision: PresenceLocationPrecision) {
    for point in [
        Coordinate(latitude: 51.11, longitude: 17.03), Coordinate(latitude: -89.999, longitude: 179.999),
        Coordinate(latitude: 0.001, longitude: -179.999),
    ] {
        let rounded = precision.approximate(point)
        #expect(rounded.isValid)
        #expect(point.distance(to: rounded) <= Double(precision.rawValue) * 1_000)
        #expect(precision.approximate(rounded).distance(to: rounded) < 0.1)
    }
}

@MainActor @Test func sharedTrackExpiresFromCacheAndLateResponsesBeforeProfileExpires() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    let start = clock.date
    let profile = NearbyProfile(
        id: "peer", name: "Maja", coordinate: clock.fix.coordinate, lastSong: "Utwór",
        appleMusicID: "123", expiresAt: start.addingTimeInterval(600).timeIntervalSince1970 * 1000)
    client.profiles = [profile]
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.refreshUsers()
    #expect(session.users == [profile])

    clock.date = start.addingTimeInterval(300)
    session.expireCached()
    #expect(session.users.first?.lastSong == "Utwór")

    clock.date = start.addingTimeInterval(360)
    session.expireCached()
    #expect(session.users.count == 1)
    #expect(session.users.first?.lastSong == "")
    #expect(session.users.first?.appleMusicID == "")

    session.updateLocation(clock.fix)
    await session.refreshUsers()
    #expect(session.users.first?.lastSong == "")
    #expect(session.users.first?.appleMusicID == "")
}

@MainActor @Test func lateLocationStartsChatAndOldAreaResponsesAreDiscarded() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.isChatOpen = true
    await session.refreshMessages()
    #expect(client.messageReads == 0)
    session.updateLocation(clock.fix)
    await session.tick()
    #expect(client.messageReads == 1)
    client.profiles = [
        .init(
            id: "other", name: "Maja", coordinate: clock.fix.coordinate,
            lastSong: "", appleMusicID: "",
            expiresAt: clock.date.addingTimeInterval(600).timeIntervalSince1970 * 1000)
    ]
    client.onNearby = {
        session.updateLocation(
            .init(
                coordinate: .init(latitude: 52.23, longitude: 21.01), accuracy: 10, measuredAt: clock.date))
    }
    await session.refreshUsers()
    #expect(session.users.isEmpty)
}

@MainActor @Test func expiredProfilesDisappearWithoutSnapshotOrNetwork() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    client.profiles = [
        .init(
            id: "other", name: "Maja", coordinate: clock.fix.coordinate,
            lastSong: "", appleMusicID: "",
            expiresAt: clock.date.addingTimeInterval(1).timeIntervalSince1970 * 1000)
    ]
    await session.refreshUsers()
    #expect(session.users.count == 1)
    clock.date.addTimeInterval(2)
    session.expireCached()
}

@MainActor @Test func backgroundDuringVisibilityRequestCannotTurnSharingBackOn() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    client.onPublish = { await session.setForeground(false) }
    await session.setSharing(true)
    #expect(!session.isSharing && !session.isForeground)
    #expect(client.stopCount >= 2)
}

@MainActor @Test func serverClockOffsetKeepsExpiryCorrectWhenDeviceClockIsWrong() async {
    let client = MockClient()
    let clock = Clock()
    let actualNow = clock.date
    clock.date.addTimeInterval(3600)
    client.serverTimeOffset = -3600
    let session = CommunitySession(client: client, now: { clock.date })
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    client.profiles = [
        .init(
            id: "other", name: "Maja", coordinate: clock.fix.coordinate,
            lastSong: "", appleMusicID: "",
            expiresAt: actualNow.addingTimeInterval(10).timeIntervalSince1970 * 1000)
    ]
    await session.refreshUsers()
    #expect(session.users.count == 1)
    clock.date.addTimeInterval(11)
    session.expireCached()
}

@MainActor @Test func oldConnectCannotRunMoreRequestsOrReplaceANewlyConnectedAccount() async {
    let client = MockClient()
    let tested = CommunitySession(client: client)
    var blockReadsBeforeSwitch = 0
    client.onConfiguration = {
        client.onConfiguration = nil
        blockReadsBeforeSwitch = client.blockReads
        tested.invalidateForAccountChange()
        client.uid = "new-viewer"
        await tested.connect(name: "Nowy")
    }
    await tested.connect(name: "Poprzedni")
    #expect(tested.userID == "new-viewer" && tested.name == "Nowy" && tested.phase == .ready)
    #expect(client.blockReads == blockReadsBeforeSwitch + 1 && client.stopCount == 2)
}

@MainActor @Test func oldSendCannotClearTheDraftOrPopulateTheTimelineAfterSameAccountReconnection() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client)
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    session.draft = "Stara treść"
    client.onSend = {
        client.onSend = nil
        session.invalidateForAccountChange()
        await session.connect(name: "Gość")
        await session.setForeground(true)
        session.updateLocation(clock.fix)
        session.draft = "Nowy szkic"
    }
    #expect(await session.sendDraft() == false)
    #expect(session.draft == "Nowy szkic" && session.messages.isEmpty && !session.isSending)
}

@MainActor @Test func oldNearbyResponseCannotSurviveBackgroundForegroundABA() async {
    let client = MockClient()
    let clock = Clock()
    let tested = CommunitySession(client: client)
    await tested.connect(name: "Gość")
    await tested.setForeground(true)
    tested.updateLocation(clock.fix)
    client.profiles = [
        .init(
            id: "near", name: "Maja", coordinate: clock.fix.coordinate, lastSong: "", appleMusicID: "",
            expiresAt: clock.date.addingTimeInterval(600).timeIntervalSince1970 * 1000)
    ]
    client.onNearby = {
        await tested.setForeground(false)
        await tested.setForeground(true)
    }
    await tested.refreshUsers()
    #expect(tested.users.isEmpty && !tested.didLoadUsers)
}

@MainActor @Test func movementWhileSendingDoesNotInsertTheOldAreasAcknowledgementInTheNewTimeline() async {
    let client = MockClient()
    let clock = Clock()
    let tested = CommunitySession(client: client)
    await tested.connect(name: "Gość")
    await tested.setForeground(true)
    tested.updateLocation(clock.fix)
    tested.draft = "Treść"
    client.onSend = {
        tested.updateLocation(
            .init(coordinate: .init(latitude: 52, longitude: 21), accuracy: 10, measuredAt: clock.date))
    }
    #expect(await tested.sendDraft())
    #expect(tested.draft.isEmpty && tested.messages.isEmpty)
}

@MainActor @Test func deletionDoesNotDispatchAgainstAnAccountConnectedWhilePrivacyCleanupWasAwaited() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client)
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    await session.setSharing(true)
    client.onStop = {
        client.onStop = nil
        session.invalidateForAccountChange()
        client.uid = "new-viewer"
        await session.connect(name: "Nowy")
    }
    #expect(await session.deleteOwnData() == false)
    #expect(client.deleteCalls == 0 && session.userID == "new-viewer" && session.name == "Nowy")
}

@MainActor @Test func pendingMessageRecoveryUsesItsOriginalFieldsAndPreservesAnEditedNewDraft() async {
    let client = MockClient()
    let clock = Clock()
    client.pending = .init(
        requestID: "old-request", name: "Poprzednia nazwa", text: "Poprzednia treść",
        coordinate: clock.fix.coordinate, recoveryID: "snapshot")
    let session = CommunitySession(client: client)
    await session.connect(name: "Nowa nazwa")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    #expect(session.draft == "Poprzednia treść" && session.pendingMessage == client.pending)
    session.draft = "Nowy szkic"
    #expect(await session.sendDraft() == false)
    #expect(client.sendIDs.isEmpty)
    client.onSend = { client.pending = nil }
    #expect(await session.retryPendingMessage())
    #expect(client.sendIDs == ["old-request"])
    #expect(session.draft == "Nowy szkic" && session.pendingMessage == nil)
}

@MainActor @Test func forgettingAPendingMessageRequiresTheDisplayedSnapshotAndPreservesDraftAndServer()
    async throws
{
    let client = MockClient()
    let clock = Clock()
    let pending = PendingCommunityMessage(
        requestID: "id", name: "Maja", text: "Treść", coordinate: clock.fix.coordinate, recoveryID: "snapshot"
    )
    client.pending = pending
    let session = CommunitySession(client: client)
    await session.connect(name: "Maja")
    session.draft = "Nowy szkic"
    let old = PendingCommunityMessage(
        requestID: "id", name: "Maja", text: "Treść", coordinate: clock.fix.coordinate, recoveryID: "old")
    #expect(throws: PendingMessageFailure.changed) { try session.forgetPendingMessage(old) }
    try session.forgetPendingMessage(pending)
    #expect(
        session.draft == "Nowy szkic" && session.pendingMessage == nil && client.pending == nil
            && client.sendIDs.isEmpty && client.deleteCalls == 0)
}

@MainActor @Test func anExpiredPageCursorCanBeReplacedByTheNextFreshRead() async {
    let client = MockClient()
    let clock = Clock()
    let tested = CommunitySession(client: client)
    await tested.connect(name: "Maja")
    await tested.setForeground(true)
    tested.updateLocation(clock.fix)
    tested.isChatOpen = true
    client.page = .init(messages: [], nextCursor: "old")
    await tested.refreshMessages()
    #expect(tested.nextCursor == "old")
    client.pageExpired = true
    await tested.refreshMessages(older: true)
    #expect(tested.nextCursor == nil && !tested.didLoadMessages)
    client.pageExpired = false
    client.page = .init(messages: [], nextCursor: "fresh")
    await tested.refreshMessages()
    #expect(tested.nextCursor == "fresh" && tested.didLoadMessages)
}

@MainActor @Test func retryingAnOlderAreasPendingMessageDoesNotEchoItInTheCurrentArea() async {
    let client = MockClient()
    let clock = Clock()
    client.pending = .init(
        requestID: "old-area", name: "Maja", text: "Treść", coordinate: .init(latitude: 52, longitude: 21),
        recoveryID: "snapshot")
    let tested = CommunitySession(client: client)
    await tested.connect(name: "Maja")
    await tested.setForeground(true)
    tested.updateLocation(clock.fix)
    client.onSend = { client.pending = nil }
    #expect(await tested.sendDraft())
    #expect(tested.draft.isEmpty && tested.messages.isEmpty)
}

@MainActor private final class PresentationObserver: CommunityPresentationObserver {
    var changes = 0
    var pending: Set<String> = []
    var foreground = false
    var chat = false
    func communityPresentationDidChange(_ session: CommunitySession) {
        changes += 1
        pending = session.blockingUserIDs
        foreground = session.isForeground
        chat = session.isChatOpen
    }
}

@MainActor @Test func presentationObserverIsWeakExclusiveAndNotifiedSynchronously() throws {
    let session = CommunitySession(client: MockClient())
    var observer: PresentationObserver? = PresentationObserver()
    weak var weakObserver = observer
    let other = PresentationObserver()
    try session.bindPresentationObserver(try #require(observer))
    #expect(observer?.changes == 1)
    #expect(throws: CommunityPresentationFailure.alreadyObserved) {
        try session.bindPresentationObserver(other)
    }
    session.unbindPresentationObserver(other)
    session.isChatOpen = true
    #expect(observer?.chat == true && observer?.changes == 2)
    observer = nil
    #expect(weakObserver == nil)
    try session.bindPresentationObserver(other)
    session.isChatOpen = false
    #expect(!other.chat)
    session.unbindPresentationObserver(other)
    let count = other.changes
    session.isChatOpen = true
    #expect(other.changes == count)
}

@MainActor @Test func presentationObserverSeesPendingBlockBeforeRPCAndCleanupAfterFailure() async throws {
    let client = MockClient()
    let session = CommunitySession(client: MockClient())
    let tested = CommunitySession(client: client)
    let observer = PresentationObserver()
    try tested.bindPresentationObserver(observer)
    await tested.connect(name: "Maja")
    await tested.setForeground(true)
    #expect(observer.foreground)
    client.onBlock = {
        #expect(observer.pending == ["peer"])
        #expect(tested.blockingUserIDs == ["peer"])
        throw ValidationError.message
    }
    await tested.block(userID: "peer")
    #expect(observer.pending.isEmpty && tested.blockingUserIDs.isEmpty)
    #expect(tested.blockedIDs.isEmpty)
    tested.invalidateForAccountChange()
    #expect(!observer.foreground)
}

@MainActor @Test func messageAppearsBeforeNetworkCompletionAndPreservesTheNextDraft() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client)
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    session.draft = "Pierwsza wiadomość"
    client.onSend = {
        #expect(session.isSending && session.messages.isEmpty)
        #expect(session.outgoingMessage?.text == "Pierwsza wiadomość")
        #expect(session.outgoingMessage?.state == .sending)
        #expect(session.draft.isEmpty)
        session.draft = "Nowy szkic"
    }
    #expect(await session.sendDraft())
    #expect(session.outgoingMessage == nil && !session.isSending)
    #expect(session.messages.count == 1 && session.messages.first?.text == "Pierwsza wiadomość")
    #expect(session.draft == "Nowy szkic")
}

@MainActor @Test func aFailedLocalEchoIsNeverMarkedSentAndDoesNotEraseANewerDraft() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client)
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    client.sendFails = true
    session.draft = "Wysyłana treść"
    client.onSend = { session.draft = "Następna wiadomość" }
    #expect(await session.sendDraft() == false)
    #expect(session.messages.isEmpty && session.outgoingMessage?.state == .unconfirmed)
    #expect(session.draft == "Następna wiadomość")
    session.invalidateForAccountChange()
    #expect(session.outgoingMessage == nil && session.draft.isEmpty)
}

@MainActor @Test func configurationAndBlocksOverlapOnlyAfterThePrivacyStop() async {
    let client = MockClient()
    let session = CommunitySession(client: client)
    var blockedReadBeforeConfigFinished = false
    client.onConfiguration = {
        #expect(client.stopCount == 1)
        // Bounded yields make the old sequential implementation fail without hanging the suite.
        for _ in 0..<100 where client.blockReads == 0 { await Task.yield() }
        blockedReadBeforeConfigFinished = client.blockReads == 1
    }
    await session.connect(name: "Gość")
    #expect(blockedReadBeforeConfigFinished && session.phase == .ready)
}

@MainActor @Test func aServerReadBeforeTheSendReplyReplacesLocalEchoWithoutDuplicatingTheMessage() async {
    let client = MockClient()
    let clock = Clock()
    let session = CommunitySession(client: client)
    await session.connect(name: "Gość")
    await session.setForeground(true)
    session.updateLocation(clock.fix)
    session.isChatOpen = true
    session.draft = "Jedna wiadomość"
    client.onSend = {
        guard let pending = session.outgoingMessage else {
            Issue.record("Local echo was missing before the send completed")
            return
        }
        client.page = .init(
            messages: [
                .init(
                    id: pending.id, text: pending.text,
                    senderName: pending.name, senderID: "viewer", timestamp: pending.timestamp,
                    expiresAt: pending.timestamp + 7_200_000)
            ], nextCursor: nil)
        await session.refreshMessages()
        #expect(session.isSending && session.outgoingMessage == nil)
        #expect(session.messages.count == 1)
    }
    #expect(await session.sendDraft())
    #expect(session.messages.count == 1 && session.outgoingMessage == nil)
}
