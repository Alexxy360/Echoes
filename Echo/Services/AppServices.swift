import CoreLocation
import EchoesCloudKit
import EchoesCore
import Observation
import SwiftUI
import UIKit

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
    private let backgroundPresenceClient: GatewayCommunityClient?
    private(set) var backgroundPresenceEnabled = false
    private(set) var presenceRefreshInterval: PresenceRefreshInterval = .oneMinute
    private(set) var locationPrecision: PresenceLocationPrecision = .oneKilometer
    private(set) var lastBackgroundPublication: (title: String, date: Date)?
    private(set) var backgroundPresenceNotice: String?
    @ObservationIgnored private var backgroundLease: GatewayCommunityClient.BackgroundPresenceLease?
    @ObservationIgnored private var backgroundTask: Task<Void, Never>?
    @ObservationIgnored private var nextBackgroundLeaseAttempt = Date.distantPast
    @ObservationIgnored private var backgroundStopTaskID = UIBackgroundTaskIdentifier.invalid
    @ObservationIgnored private var backgroundStartTaskID = UIBackgroundTaskIdentifier.invalid
    #if DEBUG
        @ObservationIgnored private let backgroundTrialDeadline: Date = {
            guard let raw = ProcessInfo.processInfo.environment["ECHOES_BACKGROUND_PRESENCE_DEADLINE"] else {
                return .distantFuture
            }
            guard let timestamp = TimeInterval(raw), timestamp.isFinite else { return .distantPast }
            return Date(timeIntervalSince1970: timestamp)
        }()
    #else
        private let backgroundTrialDeadline = Date.distantFuture
    #endif
    private let demo: Bool
    let nativeEnvironment: CloudKitConfiguration.Environment?
    let musicCharts: MusicChartsClient?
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
        backgroundPresenceClient = nil
        self.demo = demo
        nativeEnvironment = nil
        musicCharts = nil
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
        musicCharts: MusicChartsClient? = nil,
        privateProfile: PrivateProfileStore? = nil,
        onboarding: GatewayOnboardingStore? = nil,
        privateScope: PrivateAccountScope? = nil,
        backgroundPresenceClient: GatewayCommunityClient? = nil,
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
        self.backgroundPresenceClient = backgroundPresenceClient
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
        self.musicCharts = musicCharts
        savedName = ""
        hasAcceptedPrivacy = false
        if let onboarding, let privateScope {
            backgroundPresenceEnabled = backgroundPresenceClient != nil && onboarding.isBackgroundPresenceEnabled(for: privateScope)
            presenceRefreshInterval = onboarding.presenceRefreshInterval(for: privateScope)
            locationPrecision = onboarding.locationPrecision(for: privateScope)
            session.configurePresence(refreshInterval: presenceRefreshInterval, locationPrecision: locationPrecision)
        }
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
        endBackgroundActivity()
        backgroundTask = nil
        lastBackgroundPublication = nil
        backgroundPresenceNotice = nil
        disarmBackgroundPresence()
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
            disarmBackgroundPresence()
        }
        saveMusicSharingPreference(music.isEnabled)
        session.updateTrack(title: music.title, id: music.songID)
    }

    var supportsBackgroundPresence: Bool { backgroundPresenceClient != nil && !demo }

    var backgroundPresenceStatus: String {
        if let backgroundPresenceNotice { return backgroundPresenceNotice }
        if location.backgroundUpdatesEnabled { return "Gotowe do udostępniania w tle" }
        if !session.isSharing { return "Profil ukryty" }
        if !music.isEnabled { return "Włącz udostępnianie utworu" }
        if music.title.isEmpty { return "Brak wykrytego utworu" }
        if location.coordinate == nil { return "Oczekiwanie na położenie" }
        return "Oczekiwanie na potwierdzenie serwera"
    }

    func setBackgroundPresence(_ enabled: Bool) {
        guard supportsBackgroundPresence, canUseNativeSensors, hasAcceptedPrivacy,
            let onboarding, let privateScope else { return }
        backgroundPresenceEnabled = enabled
        onboarding.setBackgroundPresenceEnabled(enabled, for: privateScope)
        nextBackgroundLeaseAttempt = .distantPast
        backgroundPresenceNotice = nil
        if !enabled {
            lastBackgroundPublication = nil
            disarmBackgroundPresence()
        }
    }

    var hasPresenceSettings: Bool { onboarding != nil && privateScope != nil }
    var canChangePresenceSettings: Bool { isCurrent() && hasCommunityAccess() && hasAcceptedPrivacy }

    func setPresenceRefreshInterval(_ interval: PresenceRefreshInterval) {
        guard canChangePresenceSettings, let onboarding, let privateScope else { return }
        onboarding.setPresenceRefreshInterval(interval, for: privateScope)
        presenceRefreshInterval = interval
        session.configurePresence(refreshInterval: interval, locationPrecision: locationPrecision)
    }

    func setLocationPrecision(_ precision: PresenceLocationPrecision) {
        guard canChangePresenceSettings, let onboarding, let privateScope else { return }
        onboarding.setLocationPrecision(precision, for: privateScope)
        locationPrecision = precision
        session.configurePresence(refreshInterval: presenceRefreshInterval, locationPrecision: precision)
    }

    func endBackgroundActivity() {
        guard let backgroundTask else { return }
        backgroundTask.cancel()
        location.pause()
        finishBackgroundStartTask()
        finishBackgroundStopTask()
    }

    private func finishBackgroundStartTask() {
        guard backgroundStartTaskID != .invalid else { return }
        let identifier = backgroundStartTaskID
        backgroundStartTaskID = .invalid
        UIApplication.shared.endBackgroundTask(identifier)
    }

    private func finishBackgroundStopTask() {
        guard backgroundStopTaskID != .invalid else { return }
        let identifier = backgroundStopTaskID
        backgroundStopTaskID = .invalid
        UIApplication.shared.endBackgroundTask(identifier)
    }

    private func disarmBackgroundPresence() {
        backgroundLease = nil
        location.setBackgroundUpdates(false)
    }

    private func prepareBackgroundPresenceIfNeeded() async {
        guard backgroundPresenceEnabled, music.isEnabled, !music.title.isEmpty,
            Date() < backgroundTrialDeadline, location.hasAuthorization, location.coordinate != nil, let backgroundPresenceClient,
            let generation = session.backgroundVisibilityGeneration, session.isForeground else {
            disarmBackgroundPresence()
            return
        }
        if let backgroundLease, backgroundLease.generation == generation,
            backgroundLease.expiresAt.timeIntervalSinceNow > 35 {
            location.setBackgroundUpdates(true)
            return
        }
        guard Date() >= nextBackgroundLeaseAttempt else { return }
        nextBackgroundLeaseAttempt = Date().addingTimeInterval(30)
        disarmBackgroundPresence()
        do {
            let lease = try await backgroundPresenceClient.prepareBackgroundPresence(generation: generation)
            guard !Task.isCancelled, isCurrent(), hasCommunityAccess(), session.isForeground,
                backgroundPresenceEnabled, music.isEnabled, !music.title.isEmpty,
                session.backgroundVisibilityGeneration == generation else { return }
            backgroundLease = lease
            backgroundPresenceNotice = nil
            location.setBackgroundUpdates(true)
        } catch {
            if !Task.isCancelled, isCurrent(), hasCommunityAccess(), session.isForeground {
                backgroundPresenceNotice = "Serwer nie potwierdził gotowości do pracy w tle"
            }
        }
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
        if let backgroundTask {
            endBackgroundActivity()
            await backgroundTask.value
            guard isCurrent(), hasCommunityAccess(), !Task.isCancelled else { return }
            self.backgroundTask = nil
        }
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

    var hasActiveBackgroundPresence: Bool { backgroundTask?.isCancelled == false && !session.isForeground }

    /// Close interactive work even when a presence-only lease can continue.
    @discardableResult func pauseForBackground(requiresPresence: Bool = false) -> Bool {
        if hasActiveBackgroundPresence { return true }
        let lease = eligibleBackgroundLease
        if lease == nil, backgroundPresenceEnabled, session.isSharing {
            backgroundPresenceNotice = "Udostępnianie w tle nie było gotowe przed blokadą"
        }
        if requiresPresence, lease == nil { return false }
        avatarReports?.invalidate(ownerID: reportOwnerID)
        activeAvatarEditor?.close()
        activeAvatarEditor = nil
        privateProfile?.pauseRequestsKeepingCache()
        isUpdatingName = false
        if let lease, let backgroundPresenceClient {
            let (events, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
            location.backgroundLocationDidChange = { wake.yield(()) }
            music.playbackDidChange = { wake.yield(()) }
            let firstPublicationDelay = session.secondsUntilPresencePublication
            session.pauseForBackground(keepingPresence: true)
            // Complete a due write through the lock transition even when the device is stationary.
            if firstPublicationDelay <= CommunityPolicy.minimumPresencePublicationInterval {
                backgroundStartTaskID = UIApplication.shared.beginBackgroundTask(withName: "Start Echoes presence") {
                    [weak self] in self?.finishBackgroundStartTask()
                }
            }
            wake.yield(())
            backgroundTask = Task { [weak self] in
                await self?.runBackgroundPresence(
                    client: backgroundPresenceClient, lease: lease, events: events,
                    wake: wake, firstPublicationDelay: firstPublicationDelay)
            }
        } else {
            endBackgroundActivity()
            disarmBackgroundPresence()
            location.pause()
            session.pauseForBackground()
        }
        return true
    }

    private var eligibleBackgroundLease: GatewayCommunityClient.BackgroundPresenceLease? {
        // Only the foreground can arm the lease. Once armed, a transient playback read during
        // the lock transition is handled by the background loop's bounded grace period.
        guard session.isForeground, backgroundPresenceEnabled, location.backgroundUpdatesEnabled,
            music.isEnabled, location.hasAuthorization, let lease = backgroundLease, backgroundPresenceClient != nil,
            min(lease.expiresAt, backgroundTrialDeadline).timeIntervalSinceNow > 30,
            session.backgroundVisibilityGeneration == lease.generation else { return nil }
        return lease
    }

    private func runBackgroundPresence(
        client: GatewayCommunityClient, lease: GatewayCommunityClient.BackgroundPresenceLease,
        events: AsyncStream<Void>, wake: AsyncStream<Void>.Continuation, firstPublicationDelay: TimeInterval
    ) async {
        let heartbeat = Task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { break }
                wake.yield(())
            }
        }
        defer {
            heartbeat.cancel()
            wake.finish()
            location.backgroundLocationDidChange = nil
            music.playbackDidChange = nil
            finishBackgroundStartTask()
        }
        let publicationInterval = TimeInterval(presenceRefreshInterval.rawValue)
        var nextPublish = Date().addingTimeInterval(firstPublicationDelay)
        var signalMissingAt: Date?
        var stopReason = "Sesja udostępniania w tle wygasła"
        for await _ in events {
            guard !Task.isCancelled, isCurrent(), session.backgroundVisibilityGeneration == lease.generation,
                min(lease.expiresAt, backgroundTrialDeadline).timeIntervalSinceNow > 25 else { break }
            let now = Date()
            music.refresh()
            guard music.isEnabled, location.hasAuthorization else {
                stopReason = "Cofnięto zgodę na muzykę lub lokalizację"
                break
            }
            guard !music.title.isEmpty, let fix = currentLocationFix, fix.isUsable(at: now) else {
                // A media transition or a late location update may briefly produce no usable sample.
                if signalMissingAt == nil { signalMissingAt = now }
                if let signalMissingAt, now.timeIntervalSince(signalMissingAt) < 12 { continue }
                stopReason = music.title.isEmpty ? "Brak odtwarzanego utworu w tle" : "Brak aktualnego położenia w tle"
                break
            }
            signalMissingAt = nil
            guard now >= nextPublish else { continue }
            let title = music.title
            let songID = music.songID
            let publicFix = LocationFix(
                coordinate: session.publicPresenceCoordinate(for: fix.coordinate),
                accuracy: fix.accuracy, measuredAt: fix.measuredAt)
            do {
                try await client.publishInBackground(
                    lease: lease, requestID: UUID().uuidString.lowercased(), name: session.name,
                    fix: publicFix, song: title, songID: songID)
                guard !Task.isCancelled, isCurrent() else { break }
                let confirmedAt = Date()
                session.confirmBackgroundPresencePublication(title: title, songID: songID, at: confirmedAt)
                nextPublish = confirmedAt.addingTimeInterval(publicationInterval)
                lastBackgroundPublication = (title, confirmedAt)
                finishBackgroundStartTask()
            } catch let failure as GatewayCommunityFailure {
                guard case .limited(let retryAfter) = failure else {
                    stopReason = "Serwer odrzucił aktualizację punktu w tle"
                    break
                }
                nextPublish = Date().addingTimeInterval(TimeInterval(max(5, retryAfter ?? 30)))
            } catch {
                stopReason = "Utracono dostęp do publikowania w tle"
                break
            }
        }
        guard !Task.isCancelled, isCurrent(), session.backgroundVisibilityGeneration == lease.generation else {
            return
        }
        backgroundPresenceNotice = stopReason
        backgroundStopTaskID = UIApplication.shared.beginBackgroundTask(withName: "Hide Echoes presence") {
            [weak self] in
            self?.backgroundTask?.cancel()
            self?.finishBackgroundStopTask()
        }
        defer { finishBackgroundStopTask() }
        location.pause()
        // Queue the normal foreground stop before attempting the background stop. If iOS suspends
        // or cancels that attempt, the existing foreground path still reconciles visibility.
        session.queueBackgroundPresenceStop()
        do {
            try await client.stopInBackground(lease: lease, requestID: UUID().uuidString.lowercased())
            if !Task.isCancelled, isCurrent(), !session.isForeground {
                session.confirmBackgroundPresenceStopped()
            }
        } catch {}
        if !Task.isCancelled {
            backgroundTask = nil
            backgroundLease = nil
        }
    }

    private var currentLocationFix: LocationFix? {
        location.location.map {
            .init(
                coordinate: .init(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude),
                accuracy: $0.horizontalAccuracy, measuredAt: $0.timestamp)
        }
    }

    func run() async {
        guard hasAcceptedPrivacy, isCurrent(), hasCommunityAccess() else { return }
        while !Task.isCancelled, isCurrent(), hasCommunityAccess() {
            if Date() >= backgroundTrialDeadline, session.isSharing {
                await session.setSharing(false)
                guard !Task.isCancelled, isCurrent(), hasCommunityAccess() else { return }
            }
            if let simulatedCoordinate {
                session.updateLocation(
                    .init(coordinate: simulatedCoordinate, accuracy: 10, measuredAt: Date()))
            } else {
                location.refreshIfNeeded()
                session.updateLocation(currentLocationFix)
            }
            session.updateTrack(title: music.title, id: music.songID)
            await session.tick()
            guard !Task.isCancelled, isCurrent(), hasCommunityAccess() else { return }
            await prepareBackgroundPresenceIfNeeded()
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
