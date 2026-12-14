import CoreLocation
import EchoesCloudKit
import EchoesCore
import Observation
import SwiftUI

@MainActor
@Observable
final class AppServices {
    enum EntryState { case loading, profileUnavailable, needsConsent, ready }
    let session: CommunitySession
    let privateProfile: PrivateProfileStore?
    let avatars: GatewayCommunityAvatarBinding?
    let avatarReports: GatewayAvatarReportPresenter?
    private let reportOwnerID = UUID()
    private let avatarEditorHost: GatewayAvatarEditorHost?
    let avatarPreviewSelection: GatewayAvatarPreparation?
    @ObservationIgnored private weak var activeAvatarEditor: GatewayAvatarEditorSession?
    private(set) var isUpdatingName = false
    let location = LocationService()
    let music = MusicService()
    private let preferences: UserDefaults?
    private let onboarding: GatewayOnboardingStore?
    private let privateScope: PrivateAccountScope?
    private let demo: Bool
    let nativeEnvironment: CloudKitConfiguration.Environment?
    var usesGateway: Bool { nativeEnvironment != nil }
    var isGatewayDevelopment: Bool { nativeEnvironment == .development }
    private let isCurrent: @MainActor () -> Bool
    private let hasCommunityAccess: @MainActor () -> Bool
    private let simulatedCoordinate: Coordinate?
    @ObservationIgnored private var hasPreparedProfile = false
    private(set) var isPreparingProfile = false
    private(set) var hasAcceptedPrivacy: Bool
    private(set) var savedName: String

    init(
        client: any CommunityClient, preferences: UserDefaults = .standard, demo: Bool = false
    ) {
        privateProfile = nil
        avatars = nil
        avatarReports = nil
        avatarEditorHost = nil
        avatarPreviewSelection = nil
        self.preferences = preferences
        onboarding = nil
        privateScope = nil
        self.demo = demo
        nativeEnvironment = nil
        isCurrent = { true }
        hasCommunityAccess = { true }
        simulatedCoordinate = demo ? PreviewCommunityClient.center : nil
        session = CommunitySession(client: client)
        savedName = preferences.string(forKey: "userName") ?? ""
        hasAcceptedPrivacy = preferences.bool(forKey: "privacyAcceptedV2")
    }

    /// Controlled native presentation: no Firebase fallback or shared legacy preferences.
    init(
        nativeSession: CommunitySession,
        nativeEnvironment: CloudKitConfiguration.Environment = .development,
        privateProfile: PrivateProfileStore? = nil,
        onboarding: GatewayOnboardingStore? = nil,
        privateScope: PrivateAccountScope? = nil,
        avatars: GatewayCommunityAvatarBinding? = nil,
        avatarEditorHost: GatewayAvatarEditorHost? = nil,
        avatarReports: GatewayAvatarReportPresenter? = nil,
        avatarPreviewSelection: GatewayAvatarPreparation? = nil,
        simulatedCoordinate: Coordinate? = nil,
        isCurrent: @escaping @MainActor () -> Bool,
        canAccessCommunity: (@MainActor () -> Bool)? = nil
    ) {
        session = nativeSession
        self.privateProfile = privateProfile
        self.onboarding = onboarding
        self.privateScope = privateScope
        self.avatars = avatars
        self.avatarReports = avatarReports
        self.avatarEditorHost = avatarEditorHost
        self.avatarPreviewSelection = avatarPreviewSelection
        preferences = nil
        demo = simulatedCoordinate != nil
        self.simulatedCoordinate = simulatedCoordinate
        self.isCurrent = isCurrent
        hasCommunityAccess = canAccessCommunity ?? isCurrent
        self.nativeEnvironment = nativeEnvironment
        savedName = ""
        hasAcceptedPrivacy = false
    }

    func invalidateNativePresentation() {
        guard usesGateway else { return }
        avatarReports?.invalidate(ownerID: reportOwnerID)
        avatars?.invalidate()
        activeAvatarEditor?.close()
        activeAvatarEditor = nil
        hasPreparedProfile = true
        isPreparingProfile = false
        privateProfile?.clearCache()
        isUpdatingName = false
        location.reset()
        music.disable()
        savedName = ""
        hasAcceptedPrivacy = false
    }

    var canEnterProfile: Bool {
        isCurrent() && hasCommunityAccess() && !isUpdatingName && (privateProfile?.didLoad ?? true)
            && !(privateProfile?.isBusy ?? false)
    }
    var entryState: EntryState {
        if hasAcceptedPrivacy { return .ready }
        guard let privateProfile else { return .needsConsent }
        if !hasPreparedProfile || isPreparingProfile { return .loading }
        return privateProfile.didLoad ? .needsConsent : .profileUnavailable
    }
    var canReportAvatar: Bool { isCurrent() && avatarReports != nil }
    func openAvatarReport(photo: GatewayAvatarReportPhoto? = nil) throws -> GatewayAvatarReportSession {
        guard canReportAvatar, let avatarReports else { throw GatewayFailure.signInRequired }
        return try avatarReports.open(
            photo: photo, ownerID: reportOwnerID, isCurrent: { [weak self] in self?.isCurrent() == true })
    }
    var canEditAvatar: Bool { isCurrent() && avatarEditorHost != nil }
    func openAvatarEditor() throws -> GatewayAvatarEditorSession {
        guard canEditAvatar, let avatarEditorHost else { throw GatewayFailure.signInRequired }
        let session = try avatarEditorHost.open(isCurrent: isCurrent)
        activeAvatarEditor = session
        return session
    }
    func prepareProfile(force: Bool = false) async {
        guard isCurrent(), hasCommunityAccess(), let privateProfile, !Task.isCancelled else { return }
        guard force || !hasPreparedProfile else { return }
        hasPreparedProfile = true
        isPreparingProfile = true
        defer { isPreparingProfile = false }
        await privateProfile.load()
        guard isCurrent(), !Task.isCancelled, privateProfile.didLoad, !hasAcceptedPrivacy else { return }
        savedName = privateProfile.profile?.displayName ?? ""
        if !savedName.isEmpty, let onboarding, let privateScope {
            hasAcceptedPrivacy = onboarding.hasAcceptedRules(for: privateScope)
        }
    }

    var canUseNativeSensors: Bool { isCurrent() && hasCommunityAccess() && !demo }

    private var musicSharingPreference: Bool {
        if let onboarding, let privateScope {
            return onboarding.isMusicSharingEnabled(for: privateScope)
        }
        return preferences?.bool(forKey: "musicSharingEnabled") ?? false
    }

    private func saveMusicSharingPreference(_ enabled: Bool) {
        if let onboarding, let privateScope {
            onboarding.setMusicSharingEnabled(enabled, for: privateScope)
        } else {
            preferences?.set(enabled, forKey: "musicSharingEnabled")
        }
    }

    func setMusicSharing(_ enabled: Bool) async {
        guard hasAcceptedPrivacy, canUseNativeSensors else { return }
        if enabled {
            await music.enable()
            guard hasAcceptedPrivacy, canUseNativeSensors, !Task.isCancelled else {
                music.disable()
                return
            }
        } else {
            music.disable()
        }
        saveMusicSharingPreference(music.isEnabled)
        session.updateTrack(title: music.title, id: music.songID)
    }

    func requestLocationPermission() {
        guard canUseNativeSensors else { return }
        location.requestPermission()
    }

    func enter(name: String) async {
        guard await acceptRulesAndSaveName(name: name) else { return }
        await session.connect(name: savedName)
    }

    @discardableResult func acceptRulesAndSaveName(name: String) async -> Bool {
        guard canEnterProfile, !Task.isCancelled else { return false }
        isUpdatingName = true
        defer { isUpdatingName = false }
        do {
            let validated = try InputValidation.name(name)
            if let privateProfile, privateProfile.profile?.displayName != validated {
                guard await privateProfile.save(displayName: validated), isCurrent(), !Task.isCancelled else {
                    return false
                }
            }
            preferences?.set(validated, forKey: "userName")
            preferences?.set(true, forKey: "privacyAcceptedV2")
            if let onboarding, let privateScope { onboarding.acceptRules(for: privateScope) }
            savedName = validated
            hasAcceptedPrivacy = true
            return true
        } catch {
            session.errorMessage = error.localizedDescription
            return false
        }
    }

    /// Parent startup owns connection preparation. Sensors start only when the ready map appears.
    func prepareConnectionForPresentation() async {
        guard hasAcceptedPrivacy, isCurrent(), hasCommunityAccess(), !Task.isCancelled else { return }
        await session.setForeground(true)
        guard isCurrent(), hasCommunityAccess(), !Task.isCancelled else { return }
        if session.phase == .idle { await session.connect(name: savedName) }
    }

    func activate() async {
        guard isCurrent(), hasCommunityAccess(), !Task.isCancelled else { return }
        if hasAcceptedPrivacy, canUseNativeSensors, musicSharingPreference {
            music.restore()
        }
        session.updateTrack(title: music.title, id: music.songID)
        await session.setForeground(true)
        guard isCurrent(), hasCommunityAccess(), !Task.isCancelled else { return }
        if hasAcceptedPrivacy {
            if session.phase == .idle { await session.connect(name: savedName) }
            if isCurrent(), !demo { location.resume() }
        }
    }

    func deactivate() async {
        avatarReports?.invalidate(ownerID: reportOwnerID)
        activeAvatarEditor?.close()
        location.pause()
        guard isCurrent() else { return }
        await session.setForeground(false)
    }

    /// A warm pause preserves account-owned cache, but fences pending work and stops sensors.
    /// The parent must reopen native authorization before activate/run can be called again.
    func pauseForBackground() {
        avatarReports?.invalidate(ownerID: reportOwnerID)
        activeAvatarEditor?.close()
        activeAvatarEditor = nil
        location.pause()
        privateProfile?.pauseRequestsKeepingCache()
        isUpdatingName = false
        session.pauseForBackground()
    }

    func run() async {
        guard hasAcceptedPrivacy, isCurrent(), hasCommunityAccess() else { return }
        while !Task.isCancelled, isCurrent(), hasCommunityAccess() {
            if let simulatedCoordinate {
                session.updateLocation(
                    .init(coordinate: simulatedCoordinate, accuracy: 10, measuredAt: Date()))
            } else {
                location.refreshIfNeeded()
                session.updateLocation(
                    location.location.map {
                        .init(
                            coordinate: .init(
                                latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude),
                            accuracy: $0.horizontalAccuracy, measuredAt: $0.timestamp)
                    })
            }
            session.updateTrack(title: music.title, id: music.songID)
            await session.tick()
            do { try await Task.sleep(for: .seconds(1)) } catch { break }
        }
    }

    @discardableResult func saveName(_ value: String) async -> Bool {
        guard canEnterProfile, !Task.isCancelled else { return false }
        isUpdatingName = true
        defer { isUpdatingName = false }
        do {
            let validated = try InputValidation.name(value)
            if let privateProfile {
                guard await privateProfile.save(displayName: validated), isCurrent(), !Task.isCancelled else {
                    return false
                }
            }
            try session.changeName(validated)
            savedName = session.name
            preferences?.set(savedName, forKey: "userName")
            if privateProfile != nil { session.statusMessage = "Pseudonim został zapisany w iCloud." }
            return true
        } catch {
            if isCurrent(), !Task.isCancelled { session.errorMessage = error.localizedDescription }
            return false
        }
    }

    func deleteOwnData() async {
        guard isCurrent(), !usesGateway else { return }
        if await session.deleteOwnData() {
            music.disable()
            location.pause()
            preferences?.removeObject(forKey: "userName")
            preferences?.removeObject(forKey: "privacyAcceptedV2")
            preferences?.removeObject(forKey: "musicSharingEnabled")
            hasAcceptedPrivacy = false
            savedName = ""
        }
    }

    static func inactive() -> AppServices {
        AppServices(nativeSession: CommunitySession(client: PreviewCommunityClient()), isCurrent: { false })
    }

    static func preview() -> AppServices {
        let preferences = UserDefaults(suiteName: "EchoesPreview-" + UUID().uuidString) ?? .standard
        preferences.set("Gość", forKey: "userName")
        preferences.set(
            ProcessInfo.processInfo.environment["ECHOES_DEMO_ONBOARDING"] != "1",
            forKey: "privacyAcceptedV2")
        return AppServices(client: PreviewCommunityClient(), preferences: preferences, demo: true)
    }
}

@MainActor
final class PreviewCommunityClient: CommunityClient {
    static let center = Coordinate(latitude: 51.11, longitude: 17.03)
    private var entries: [ChatMessage] = []
    func connect() async throws -> String { "preview-viewer" }
    func configuration() async throws -> URL? { nil }
    func visibilityGeneration() async throws -> Int { 0 }
    func publish(
        name: String, coordinate: Coordinate, measuredAt: Date, song: String, songID: String,
        generation: Int
    ) async throws {}
    func stopSharing() async throws -> Int { 0 }
    func nearby(coordinate: Coordinate) async throws -> [NearbyProfile] {
        [
            .init(
                id: "preview-person", name: "Maja", coordinate: .init(latitude: 51.112, longitude: 17.034),
                lastSong: "Echoes — Pink Floyd", appleMusicID: "",
                expiresAt: Date().addingTimeInterval(600).timeIntervalSince1970 * 1000)
        ]
    }
    func messages(coordinate: Coordinate, cursor: String?, knownIDs: [String]) async throws
        -> MessagePage
    { .init(messages: entries, nextCursor: nil) }
    func send(text: String, name: String, coordinate: Coordinate, requestID: String) async throws
        -> ChatMessage
    {
        if ProcessInfo.processInfo.environment["ECHOES_DEMO_FAIL_SEND"] == "1" {
            throw CommunityFailure.unavailable
        }
        let message = ChatMessage(
            id: requestID, text: text, senderName: name, senderID: "preview-viewer",
            timestamp: Date().timeIntervalSince1970 * 1000,
            expiresAt: Date().addingTimeInterval(7200).timeIntervalSince1970 * 1000)
        entries.append(message)
        return message
    }
    func block(userID: String, blocked: Bool) async throws {}
    func blockedUsers() async throws -> [String] { [] }
    func report(messageID: String, reason: String) async throws {}
    func deleteOwnData() async throws { entries = [] }
}
