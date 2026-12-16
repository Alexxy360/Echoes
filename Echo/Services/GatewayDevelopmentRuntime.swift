import EchoesCloudKit
import EchoesCore
import Foundation
import Observation
import UIKit

/// Shared native composition. Each entry validates trusted configuration before constructing
/// native identity sources. Ordinary AppServices remains separate until the accepted cutover.
@MainActor private final class GatewayCommunityInvalidationRelay {
    weak var host: GatewayCommunityHost?
    weak var runtime: GatewayApplicationRuntime?
    weak var services: AppServices?
    weak var avatarEditor: GatewayAvatarEditorHost?
    weak var avatars: GatewayCommunityAvatarHost?
    weak var avatarReviews: GatewayAvatarReviewHost?
    weak var reportReviews: GatewayReportReviewHost?
    weak var avatarReports: GatewayAvatarReportPresenter?
    weak var avatarReportReviews: GatewayAvatarReportReviewHost?
    weak var bootstrap: GatewayCommunityBootstrap?
    func clearServices() {
        bootstrap?.invalidate()
        avatarReportReviews?.invalidate()
        avatarEditor?.invalidate()
        avatarReviews?.invalidate()
        reportReviews?.invalidate()
        avatarReports?.invalidate()
        services?.invalidateNativePresentation()
    }
}

@MainActor @Observable final class GatewayApplicationRuntime {
    // Profile photos are deferred while the CloudKit core is brought into use.
    static let avatarFeaturesEnabled = false
    let authentication: GatewaySignInHost
    let deletion: GatewayDeletionHost
    let community: GatewayCommunityHost
    let avatarCache: GatewayAvatarCache
    let avatarUploads: GatewayAvatarUploadJournal
    let avatarOwner: GatewayAvatarOwnerController
    let avatarEditor: GatewayAvatarEditorHost
    let avatars: GatewayCommunityAvatarHost
    let avatarReviewJournal: GatewayAvatarReviewJournal
    let avatarReviews: GatewayAvatarReviewHost
    let reportReviewJournal: GatewayReportReviewJournal
    let reportReviews: GatewayReportReviewHost
    let avatarReportJournal: GatewayAvatarReportJournal
    let avatarReports: GatewayAvatarReportPresenter
    let avatarReportReviewJournal: GatewayAvatarReportReviewJournal
    let avatarReportReviews: GatewayAvatarReportReviewHost
    private let communityBootstrap: GatewayCommunityBootstrap
    private(set) var communityServices: AppServices?
    private(set) var communityPresentationID: UUID?
    var openingCommunity: Bool { communityBootstrap.isOpening }
    private let relay: GatewayCommunityInvalidationRelay
    private let profileConfiguration: CloudKitConfiguration
    private let gatewayConfiguration: GatewayConfiguration
    private let musicCharts: MusicChartsClient?
    private let onboarding: GatewayOnboardingStore
    private let makeProfileDatabase: GatewayRuntimeProviders.ProfileFactory
    private let simulatedCoordinate: Coordinate?

    /// Close the old community domain synchronously before the report panel starts a new lease.
    func prepareReportReview() {
        community.invalidate()
        communityServices = nil
        communityPresentationID = nil
        avatarReviews.setForeground(false)
        avatarReports.invalidate()
    }

    func invalidateCommunityOpening() { communityBootstrap.invalidate() }
    func reconcileCommunityOpening() { communityBootstrap.reconcile() }

    @discardableResult func openCommunity(
        supportsBackgroundPresence: Bool = false,
        isCurrent isCurrentScreen: @escaping @MainActor () -> Bool = { true }
    ) async throws -> UUID {
        guard !openingCommunity else { throw GatewayAvatarReviewFailure.busy }
        // Close every old presentation before the first journal await, even if a peek fails.
        community.invalidate()
        communityServices = nil
        communityPresentationID = nil
        avatarReports.invalidate()
        avatarReviews.setForeground(false)
        reportReviews.setForeground(false)
        avatarReportReviews.setForeground(false)
        let auth = authentication
        let configuration = profileConfiguration
        guard let native = auth.communityAuthorization,
            let scope = auth.privateDataScope(configuration: configuration)
        else { throw GatewayFailure.signInRequired }
        let bootstrap = communityBootstrap
        let pending = try await bootstrap.load(
            configuration: gatewayConfiguration, owner: scope, binding: native.identity.binding,
            isCurrent: {
                isCurrentScreen() && auth.communityAuthorization == native
                    && auth.privateDataScope(configuration: configuration) == scope
            })
        guard isCurrentScreen(), auth.communityAuthorization == native,
            auth.privateDataScope(configuration: configuration) == scope, bootstrap.isCurrent(pending)
        else { throw GatewayFailure.signInRequired }
        try Task.checkCancellation()
        let presentation = try community.open()
        let id = presentation.id
        let current: @MainActor () -> Bool = { [weak community, weak auth] in
            community?.isCurrent(id) == true && auth?.communityPresentationAuthorization == native
                && auth?.retainedPrivateDataScope(configuration: configuration) == scope
        }
        let authorize: @MainActor (PrivateAccountScope) async throws -> Void = { requested in
            guard current(), requested == scope else { throw PrivateDataFailure.invalidScope }
            try await auth.authorizePrivateWrite(requested)
            guard current() else { throw PrivateDataFailure.invalidScope }
        }
        let database = makeProfileDatabase(configuration, auth.cloudKitAccount, authorize)
        let profile = PrivateProfileStore(
            account: auth.cloudKitAccount,
            scope: { current() ? scope : nil }, database: database, authorizeRead: authorize)
        var avatarBinding: GatewayCommunityAvatarBinding? = nil
        do {
            // The new domain owns presentation lifetime after this synchronous handoff.
            guard bootstrap.isCurrent(pending), isCurrentScreen() else {
                throw GatewayCommunityFailure.superseded
            }
            if Self.avatarFeaturesEnabled {
                avatarBinding = try avatars.bind(
                    session: presentation.domain.session,
                    pendingModeration: pending.upload, pendingReportedPhotoModeration: pending.reportedPhoto,
                    isCurrent: current)
            }
        } catch {
            community.invalidate()
            throw error
        }
        let services = AppServices(
            nativeSession: presentation.domain.session,
            nativeEnvironment: configuration.environment,
            musicCharts: musicCharts,
            privateProfile: profile, onboarding: onboarding, privateScope: scope,
            backgroundPresenceClient: supportsBackgroundPresence ? presentation.domain.client : nil,
            avatars: avatarBinding,
            avatarEditorHost: Self.avatarFeaturesEnabled ? avatarEditor : nil,
            avatarReports: Self.avatarFeaturesEnabled ? avatarReports : nil,
            simulatedCoordinate: simulatedCoordinate, isCurrent: current,
            canAccessCommunity: { [weak auth] in
                auth?.communityAuthorization == native
                    && auth?.privateDataScope(configuration: configuration) == scope
            })
        relay.services = services
        communityServices = services
        communityPresentationID = id
        return id
    }

    /// Keep a ready map's ownership and camera while closing access before the next await.
    /// During protected-data loss only an already armed background presence can retain the map.
    func pauseReadyCommunity(_ id: UUID, requiresBackgroundPresence: Bool = false) -> Bool {
        guard communityPresentationID == id, community.isCurrent(id),
            let services = communityServices, services.hasAcceptedPrivacy,
            services.session.phase == .ready
        else { return false }
        // Snapshot a pending send from its local journal before closing the live grant.
        // This synchronous MainActor boundary cannot interleave another dispatch.
        let alreadyInBackground = services.hasActiveBackgroundPresence
        guard services.pauseForBackground(requiresPresence: requiresBackgroundPresence) else { return false }
        if alreadyInBackground, authentication.isCommunityAccessPaused { return true }
        community.presentation?.domain.client.pauseRequests()
        guard authentication.pauseCommunityAccess() else { return false }
        avatarReports.invalidate()
        avatarReviews.setForeground(false)
        reportReviews.setForeground(false)
        avatarReportReviews.setForeground(false)
        return true
    }
    private func pausePresenceForProtectedDataLoss() -> Bool {
        guard let id = communityPresentationID else { return false }
        return pauseReadyCommunity(id, requiresBackgroundPresence: true)
    }

    /// Startup owns the presentation until profile and privacy cleanup finish. The map is mounted later.
    func prepareCommunity(id: UUID) async {
        guard communityPresentationID == id, community.isCurrent(id), let services = communityServices else {
            return
        }
        await services.prepareProfile()
        guard communityPresentationID == id, community.isCurrent(id), !Task.isCancelled else {
            return
        }
        if services.hasAcceptedPrivacy {
            await services.prepareConnectionForPresentation()
            guard communityPresentationID == id, community.isCurrent(id), !Task.isCancelled else {
                return
            }
        }
    }

    /// The parent may disappear between async return and its navigation handoff.
    func discardCommunity(_ id: UUID) {
        guard communityPresentationID == id else { return }
        community.invalidate()
        communityServices = nil
        communityPresentationID = nil
    }
    func closeCommunity(_ id: UUID) async {
        await community.close(id)
        if communityPresentationID == id {
            communityServices = nil
            communityPresentationID = nil
        }
    }
    #if DEBUG
        convenience init(anchor: @escaping @MainActor () -> UIWindow?) throws {
            let activation = try GatewayDevelopmentActivation(
                infoDictionary: Bundle.main.infoDictionary ?? [:],
                bundleIdentifier: Bundle.main.bundleIdentifier)
            try self.init(activation: .development(activation), anchor: anchor)
        }
    #endif

    convenience init(
        application: GatewayApplicationConfiguration, anchor: @escaping @MainActor () -> UIWindow?
    ) throws {
        try self.init(activation: .application(application), anchor: anchor)
    }

    private convenience init(
        activation: GatewayRuntimeActivation, anchor: @escaping @MainActor () -> UIWindow?
    ) throws {
        try self.init(activation: activation, providers: .native(activation: activation, anchor: anchor))
    }

    init(activation: GatewayRuntimeActivation, providers: GatewayRuntimeProviders) throws {
        #if DEBUG
            try activation.validateBuildConfiguration(isDebug: true)
        #else
            try activation.validateBuildConfiguration(isDebug: false)
        #endif
        let avatarsEnabled = Self.avatarFeaturesEnabled
        profileConfiguration = activation.cloudKit
        gatewayConfiguration = activation.configuration
        musicCharts = providers.musicCharts
        onboarding = providers.onboarding
        makeProfileDatabase = providers.makeProfileDatabase
        simulatedCoordinate = providers.simulatedCoordinate
        let authenticationAPI = providers.authenticationAPI
        let deletionAPI = providers.deletionAPI
        let session = GatewaySessionController(
            api: authenticationAPI, storage: providers.sessionStorage, now: providers.now)
        let relay = GatewayCommunityInvalidationRelay()
        self.relay = relay
        let auth = GatewaySignInHost(
            api: authenticationAPI, session: session,
            cloudKitAccount: .init(source: providers.cloudKit),
            apple: providers.apple, authorizer: providers.authorizer,
            isEnabled: { activation.isActive() }, now: providers.now,
            notificationCenter: providers.notificationCenter,
            prepareForProtectedDataLoss: { relay.runtime?.pausePresenceForProtectedDataLoss() == true },
            clearDomainState: { relay.host?.invalidate() })
        authentication = auth
        let account = CloudKitAccountSession(source: providers.deletionCloudKit)
        let storage = providers.deletionStorage
        let local = try GatewayLocalAccountData(root: providers.cachesRoot)
        let avatarCache = try GatewayAvatarCache(root: providers.cachesRoot, clock: providers.now)
        self.avatarCache = avatarCache
        let avatarUploads = try GatewayAvatarUploadJournal(root: providers.supportRoot, clock: providers.now)
        self.avatarUploads = avatarUploads
        avatarOwner = try GatewayAvatarOwnerController(
            api: providers.avatarMutationAPI,
            configuration: activation.configuration, cloudKit: activation.cloudKit,
            authorization: auth, journal: avatarUploads,
            isEnabled: { activation.isActive() && avatarsEnabled },
            presentationChanged: { relay.avatars?.observeOwner($0, snapshot: $1) })
        avatarEditor = try GatewayAvatarEditorHost(
            controller: avatarOwner, cloudKit: activation.cloudKit, authorization: auth,
            ownerPreview: GatewayAvatarOwnerPreviewHost(
                api: providers.avatarPreviewAPI,
                configuration: activation.configuration, cloudKit: activation.cloudKit,
                authorization: auth,
                isEnabled: { activation.isActive() && avatarsEnabled }),
            isEnabled: { activation.isActive() && avatarsEnabled })
        relay.avatarEditor = avatarEditor
        avatars = try GatewayCommunityAvatarHost(
            api: providers.avatarReadAPI,
            configuration: activation.configuration, cloudKit: activation.cloudKit,
            authorization: auth, cache: avatarCache, isEnabled: { activation.isActive() && avatarsEnabled })
        relay.avatars = avatars
        let reviewJournal = GatewayAvatarReviewJournal(
            storage: providers.avatarReviewStorage)
        avatarReviewJournal = reviewJournal
        let reviews = try GatewayAvatarReviewHost(
            api: providers.avatarReviewAPI,
            configuration: activation.configuration, cloudKit: activation.cloudKit,
            authorization: auth, journal: reviewJournal,
            isEnabled: { activation.isActive() && avatarsEnabled },
            publicationChanged: { [weak avatars = self.avatars] in avatars?.observeModeration($0) })
        avatarReviews = reviews
        relay.avatarReviews = reviews
        let reportJournal = GatewayReportReviewJournal(
            storage: providers.reportReviewStorage)
        reportReviewJournal = reportJournal
        let reports = try GatewayReportReviewHost(
            api: providers.reportReviewAPI,
            configuration: activation.configuration, cloudKit: activation.cloudKit,
            authorization: auth, journal: reportJournal, isEnabled: { activation.isActive() })
        reportReviews = reports
        relay.reportReviews = reports
        let photoReviewJournal = GatewayAvatarReportReviewJournal(
            storage: providers.avatarReportReviewStorage)
        avatarReportReviewJournal = photoReviewJournal
        let photoReviews = try GatewayAvatarReportReviewHost(
            api: providers.avatarReportReviewAPI,
            configuration: activation.configuration, cloudKit: activation.cloudKit,
            authorization: auth, journal: photoReviewJournal,
            isEnabled: { activation.isActive() && avatarsEnabled },
            publicationChanged: { [weak avatars = self.avatars] in avatars?.observeModeration($0) })
        avatarReportReviews = photoReviews
        relay.avatarReportReviews = photoReviews
        let bootstrap = providers.bootstrap ?? GatewayCommunityBootstrap(
            upload: reviewJournal, reportedPhoto: photoReviewJournal)
        communityBootstrap = bootstrap
        relay.bootstrap = bootstrap
        let photoJournal = GatewayAvatarReportJournal(
            storage: providers.avatarReportStorage)
        avatarReportJournal = photoJournal
        let photoReports = GatewayAvatarReportPresenter(
            host: try GatewayAvatarReportHost(
                api: providers.avatarReportAPI,
                configuration: activation.configuration, cloudKit: activation.cloudKit,
                authorization: auth, journal: photoJournal,
                isEnabled: { activation.isActive() && avatarsEnabled },
                canCancel: { activation.isActive() && avatarsEnabled }))
        avatarReports = photoReports
        relay.avatarReports = photoReports
        let communityStorage = providers.communityStorage
        let communityAPI = providers.communityAPI
        community = GatewayCommunityHost(
            api: communityAPI, configuration: activation.configuration, cloudKit: activation.cloudKit,
            authorization: auth, storage: communityStorage, isEnabled: { activation.isActive() },
            clearLocalState: { relay.clearServices() }, now: providers.now)
        relay.host = community
        let onboarding = self.onboarding
        deletion = GatewayDeletionHost(
            api: deletionAPI, cloudKitAccount: account,
            apple: providers.apple, authorizer: providers.deletionAuthorizer,
            currentAuthentication: { auth.authenticatedIdentity },
            resumeBindings: { name in
                try GatewayDeletionController.resumeBindings(
                    configuration: activation.cloudKit, origin: deletionAPI.origin,
                    storage: storage, cloudKitRecordName: name)
            },
            makeController: { binding in
                // Erasure-only dependency.
                let database = providers.makePrivateCleanup(activation.cloudKit, account)
                return GatewayDeletionController(
                    configuration: activation.cloudKit, binding: binding,
                    api: deletionAPI, storage: storage, account: account, cleanup: database,
                    isEnabled: { activation.isActive() },
                    fenceLocalAccess: { binding, accountID in
                        reviews.invalidate()
                        reports.invalidate()
                        photoReports.invalidate()
                        photoReviews.invalidate()
                        bootstrap.invalidate()
                        try photoReviewJournal.fenceForAccountDeletion(
                            binding: binding, accountID: accountID)
                        try reviewJournal.fenceForAccountDeletion(binding: binding, accountID: accountID)
                        try reportJournal.fenceForAccountDeletion(binding: binding, accountID: accountID)
                        try photoJournal.fenceForAccountDeletion(binding: binding, accountID: accountID)
                        do {
                            try await auth.prepareForAccountDeletion(
                                binding: binding, accountID: accountID)
                        } catch {
                            await local.fence(binding: binding, accountID: accountID)
                            await avatarCache.fence(binding: binding, accountID: accountID)
                            try await avatarUploads.fenceForAccountDeletion(
                                binding: binding, accountID: accountID)
                            throw error
                        }
                        await local.fence(binding: binding, accountID: accountID)
                        await avatarCache.fence(binding: binding, accountID: accountID)
                        try await avatarUploads.fenceForAccountDeletion(
                            binding: binding, accountID: accountID)
                    },
                    clearLocalData: { scope in
                        onboarding.erase(scope: scope)
                        try await local.erase(scope: scope)
                        try await avatarCache.erase(scope: scope)
                        try await avatarUploads.erase(scope: scope)
                        try await reviewJournal.erase(owner: scope)
                        try await reportJournal.erase(owner: scope)
                        try await photoJournal.erase(owner: scope)
                        try await photoReviewJournal.erase(owner: scope)
                        let journalScope = try GatewayCommunityScope(
                            configuration: activation.configuration, privateScope: scope, binding: binding
                        )
                        try communityStorage.remove(scope: journalScope)
                    })
            }, isEnabled: { activation.isActive() }, notificationCenter: providers.notificationCenter)
        relay.runtime = self
    }
}

#if DEBUG
    typealias GatewayDevelopmentRuntime = GatewayApplicationRuntime
#endif
