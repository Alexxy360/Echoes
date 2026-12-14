import Foundation
import Testing

@testable import EchoesCore

private let warmDate = Date(timeIntervalSince1970: 1_800_000_000)
private let warmPosition = Coordinate(latitude: 51.11, longitude: 17.03)
private let warmFix = LocationFix(coordinate: warmPosition, accuracy: 10, measuredAt: warmDate)

@MainActor private final class WarmSessionClient: CommunityClient {
    var events: [String] = []
    var pending: PendingCommunityMessage?
    var sendIDs: [String] = []
    var holdSend = false, holdPublish = false, holdNearby = false
    var sendWaiter: CheckedContinuation<Void, Never>?
    var publishWaiter: CheckedContinuation<Void, Never>?
    var nearbyWaiter: CheckedContinuation<Void, Never>?
    var generation = 0
    func connect() async throws -> String { events.append("connect"); return "owner" }
    func configuration() async throws -> URL? { events.append("configuration"); return nil }
    func visibilityGeneration() async throws -> Int { events.append("visibility"); return generation }
    func publish(name: String, coordinate: Coordinate, measuredAt: Date, song: String, songID: String, generation: Int) async throws {
        events.append("publish")
        if holdPublish { holdPublish = false; await withCheckedContinuation { publishWaiter = $0 } }
    }
    func stopSharing() async throws -> Int { events.append("stop"); generation += 1; return generation }
    func nearby(coordinate: Coordinate) async throws -> [NearbyProfile] {
        events.append("nearby")
        if holdNearby { holdNearby = false; await withCheckedContinuation { nearbyWaiter = $0 } }
        return [.init(id: "peer", name: "Maja", coordinate: warmPosition, lastSong: "", appleMusicID: "",
            expiresAt: warmDate.timeIntervalSince1970 * 1000 + 600000)]
    }
    func messages(coordinate: Coordinate, cursor: String?, knownIDs: [String]) async throws -> MessagePage {
        events.append("messages")
        return .init(messages: [.init(id: "peer-message", text: "Hej", senderName: "Maja", senderID: "peer",
            timestamp: warmDate.timeIntervalSince1970 * 1000, expiresAt: warmDate.timeIntervalSince1970 * 1000 + 7_200_000)], nextCursor: nil)
    }
    func send(text: String, name: String, coordinate: Coordinate, requestID: String) async throws -> ChatMessage {
        events.append("send")
        sendIDs.append(requestID)
        pending = .init(requestID: requestID, name: name, text: text, coordinate: coordinate, recoveryID: requestID)
        if holdSend { holdSend = false; await withCheckedContinuation { sendWaiter = $0 } }
        return .init(id: requestID, text: text, senderName: name, senderID: "owner",
            timestamp: warmDate.timeIntervalSince1970 * 1000, expiresAt: warmDate.timeIntervalSince1970 * 1000 + 7_200_000)
    }
    func block(userID: String, blocked: Bool) async throws {}
    func blockedUsers() async throws -> [String] { events.append("blocked"); return [] }
    func report(messageID: String, reason: String) async throws {}
    func deleteOwnData() async throws {}
    func pendingMessage() throws -> PendingCommunityMessage? { pending }
    func outgoingMessageID(requestID: String) throws -> String? { requestID }
}

@MainActor private func readyWarmSession(_ client: WarmSessionClient) async -> CommunitySession {
    let session = CommunitySession(client: client, now: { warmDate })
    await session.connect(name: "Właściciel")
    await session.setForeground(true)
    session.updateLocation(warmFix)
    return session
}

@Test @MainActor func hiddenWarmPauseKeepsOwnStateWithoutConnectingOrStoppingAgain() async {
    let client = WarmSessionClient()
    client.pending = .init(requestID: "pending-id", name: "Właściciel", text: "Szkic", coordinate: warmPosition, recoveryID: "recovery")
    let session = await readyWarmSession(client)
    session.isChatOpen = true
    await session.refreshUsers()
    await session.refreshMessages()
    session.draft = "Nowszy szkic"
    let pending = session.pendingMessage, before = client.events
    session.pauseForBackground()
    #expect(session.phase == .ready && session.userID == "owner" && session.name == "Właściciel")
    #expect(session.draft == "Nowszy szkic" && session.pendingMessage == pending && session.isChatOpen)
    #expect(!session.isForeground && !session.isSharing && !session.isChangingVisibility)
    #expect(session.users.isEmpty && session.messages.isEmpty && !session.didLoadUsers && !session.didLoadMessages)
    #expect(client.events == before)
    await session.setForeground(true)
    #expect(client.events == before)
    session.updateLocation(warmFix)
    await session.tick()
    #expect(client.events.filter { $0 == "connect" }.count == 1)
    #expect(client.events.filter { $0 == "configuration" }.count == 1)
    #expect(client.events.filter { $0 == "stop" }.count == 1)
    #expect(!client.events.contains("publish"))
}

@Test @MainActor func visibleWarmPauseHidesBeforeResumedReadsAndNeverRepublishesAutomatically() async {
    let client = WarmSessionClient(), session = await readyWarmSession(client)
    await session.setSharing(true)
    #expect(session.isSharing)
    let before = client.events.count
    session.pauseForBackground()
    #expect(client.events.count == before && !session.isSharing)
    await session.setForeground(true)
    session.updateLocation(warmFix)
    await session.tick()
    #expect(Array(client.events.dropFirst(before)).first == "stop")
    #expect(client.events.filter { $0 == "publish" }.count == 1)
    #expect(!session.isSharing && session.phase == .ready)
}

@Test @MainActor func optedInBackgroundPresencePreservesVisibilityAndFencesForegroundActions() async {
    let client = WarmSessionClient(), session = await readyWarmSession(client)
    await session.setSharing(true)
    let generation = session.backgroundVisibilityGeneration
    #expect(generation != nil && generation == client.generation)
    session.pauseForBackground(keepingPresence: true)
    #expect(session.isSharing && !session.isForeground && session.backgroundVisibilityGeneration == generation)
    let before = client.events
    session.updateLocation(warmFix)
    await session.refreshUsers()
    session.draft = "Test"
    #expect(!(await session.sendDraft()))
    await session.tick()
    #expect(client.events == before)

    // If the background HTTP stop fails or is interrupted, foreground visibility cleanup still runs.
    session.queueBackgroundPresenceStop()
    #expect(!session.isSharing && session.backgroundVisibilityGeneration == nil)
    await session.setForeground(true)
    await session.tick()
    #expect(client.events.dropFirst(before.count).first == "stop")
    #expect(client.events.filter { $0 == "publish" }.count == 1)
}

@Test @MainActor func aLatePublicationCannotRestoreSharingAfterWarmPause() async {
    let client = WarmSessionClient(), session = await readyWarmSession(client)
    client.holdPublish = true
    let old = Task { await session.setSharing(true) }
    while client.publishWaiter == nil { await Task.yield() }
    session.pauseForBackground()
    await session.setForeground(true)
    session.updateLocation(warmFix)
    client.publishWaiter?.resume()
    client.publishWaiter = nil
    await old.value
    #expect(!session.isSharing && !session.isChangingVisibility)
    await session.tick()
    #expect(client.events.filter { $0 == "stop" }.count == 2)
    #expect(client.events.filter { $0 == "publish" }.count == 1)
}

@Test @MainActor func warmPausePreservesTheSendIDAndRejectsLateAcknowledgementOrPeerData() async {
    let client = WarmSessionClient(), session = await readyWarmSession(client)
    client.holdSend = true
    session.draft = "Hej"
    let old = Task { await session.sendDraft() }
    while client.sendWaiter == nil { await Task.yield() }
    let id = client.sendIDs[0]
    session.pauseForBackground()
    #expect(session.draft == "Hej" && session.pendingMessage?.requestID == id)
    #expect(session.outgoingMessage?.state == .unconfirmed && !session.isSending)
    await session.setForeground(true)
    session.updateLocation(warmFix)
    client.sendWaiter?.resume()
    client.sendWaiter = nil
    #expect(await old.value == false)
    #expect(session.pendingMessage?.requestID == id && session.messages.isEmpty)
    #expect(await session.retryPendingMessage())
    #expect(client.sendIDs == [id, id])
    client.holdNearby = true
    let oldRead = Task { await session.refreshUsers() }
    while client.nearbyWaiter == nil { await Task.yield() }
    session.pauseForBackground()
    await session.setForeground(true)
    session.updateLocation(warmFix)
    client.nearbyWaiter?.resume()
    client.nearbyWaiter = nil
    await oldRead.value
    #expect(session.users.isEmpty && !session.didLoadUsers && !session.isLoadingUsers)
}
