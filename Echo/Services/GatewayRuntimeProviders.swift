import EchoesCloudKit
import EchoesCore
import Foundation
import UIKit

/// Leaf dependencies for the shared runtime. A synthetic composition supplies every provider;
/// it never falls through to a native credential, CloudKit, network, or Keychain dependency.
@MainActor struct GatewayRuntimeProviders {
    typealias ProfileFactory = @MainActor (
        CloudKitConfiguration, CloudKitAccountSession,
        @escaping @MainActor (PrivateAccountScope) async throws -> Void
    ) -> any PrivateProfileDatabase
    let authenticationAPI: any GatewayAuthenticationAPI
    let deletionAPI: any GatewayAccountDeletionAPI
    let communityAPI: any GatewayCommunityAPI
    let musicCharts: MusicChartsClient?
    let avatarMutationAPI: any GatewayAvatarMutationAPI
    let avatarPreviewAPI: any GatewayAvatarOwnerPreviewAPI
    let avatarReadAPI: any GatewayAvatarReadAPI
    let avatarReviewAPI: any GatewayAvatarReviewAPI
    let reportReviewAPI: any GatewayReportReviewAPI
    let avatarReportReviewAPI: any GatewayAvatarReportReviewAPI
    let avatarReportAPI: any GatewayAvatarReportAPI
    let sessionStorage: any GatewaySessionStorage
    let deletionStorage: any GatewayDeletionStorage
    let communityStorage: any GatewayCommunityJournalStorage
    let avatarReviewStorage: any GatewayAvatarReviewJournalStorage
    let reportReviewStorage: any GatewayReportReviewJournalStorage
    let avatarReportReviewStorage: any GatewayAvatarReportReviewJournalStorage
    let avatarReportStorage: any GatewayAvatarReportJournalStorage
    let cloudKit: any CloudKitAccountSource
    let deletionCloudKit: any CloudKitAccountSource
    let apple: any AppleGatewayIdentitySource
    let authorizer: any AppleGatewayAuthorizer
    let deletionAuthorizer: any AppleGatewayAuthorizer
    let bootstrap: GatewayCommunityBootstrap?
    let onboarding: GatewayOnboardingStore
    let notificationCenter: NotificationCenter
    let now: @Sendable () -> Date
    let cachesRoot: URL
    let supportRoot: URL
    let simulatedCoordinate: Coordinate?
    let makeProfileDatabase: ProfileFactory
    let makePrivateCleanup: @MainActor (CloudKitConfiguration, CloudKitAccountSession) -> any GatewayPrivateAccountCleanup

    static func native(
        activation: GatewayRuntimeActivation, anchor: @escaping @MainActor () -> UIWindow?
    ) throws -> Self {
        #if DEBUG
            try activation.validateBuildConfiguration(isDebug: true)
        #else
            try activation.validateBuildConfiguration(isDebug: false)
        #endif
        let configuration = activation.configuration
        let cloudKit = activation.cloudKit
        let avatars = GatewayApplicationRuntime.avatarFeaturesEnabled
        let client = GatewayHTTPClient(configuration: configuration)
        return try Self(
            authenticationAPI: ActivatedGatewayAuthenticationAPI(api: client, activation: activation),
            deletionAPI: ActivatedGatewayAccountDeletionAPI(api: client, activation: activation),
            communityAPI: ActivatedGatewayCommunityAPI(
                api: GatewayCommunityHTTPClient(configuration: configuration, diagnostic: { event in
                    #if DEBUG
                        FileHandle.standardOutput.write(Data(
                            "ECHOES_COMMUNITY_HTTP operation=\(event.operationPath) status=\(event.status) code=\(event.code.rawValue)\n".utf8))
                    #endif
                }), activation: activation),
            musicCharts: MusicChartsClient(origin: configuration.origin, usesNativeCatalog: true),
            avatarMutationAPI: GatewayAvatarMutationHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() && avatars }),
            avatarPreviewAPI: GatewayAvatarOwnerPreviewHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() && avatars }),
            avatarReadAPI: GatewayAvatarHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() && avatars }),
            avatarReviewAPI: GatewayAvatarReviewHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() && avatars }),
            reportReviewAPI: GatewayReportReviewHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() }),
            avatarReportReviewAPI: GatewayAvatarReportReviewHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() && avatars }),
            avatarReportAPI: GatewayAvatarReportHTTPClient(
                configuration: configuration, isEnabled: { activation.isActive() && avatars }),
            sessionStorage: KeychainGatewaySessionStorage(configuration: configuration),
            deletionStorage: KeychainGatewayDeletionStorage(configuration: configuration, cloudKit: cloudKit),
            communityStorage: KeychainGatewayCommunityJournalStorage(),
            avatarReviewStorage: KeychainGatewayAvatarReviewJournalStorage(),
            reportReviewStorage: KeychainGatewayReportReviewJournalStorage(),
            avatarReportReviewStorage: KeychainGatewayAvatarReportReviewJournalStorage(),
            avatarReportStorage: KeychainGatewayAvatarReportJournalStorage(),
            cloudKit: NativeCloudKitAccountSource(configuration: cloudKit),
            deletionCloudKit: NativeCloudKitAccountSource(configuration: cloudKit),
            apple: NativeAppleGatewayIdentitySource(),
            authorizer: NativeAppleGatewayAuthorizer(anchor: anchor),
            deletionAuthorizer: NativeAppleGatewayAuthorizer(anchor: anchor),
            bootstrap: nil, onboarding: GatewayOnboardingStore(), notificationCenter: .default,
            now: { Date() },
            cachesRoot: FileManager.default.url(
                for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true),
            supportRoot: FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true),
            simulatedCoordinate: nil,
            makeProfileDatabase: { configuration, account, authorize in
                NativePrivateProfileDatabase(
                    configuration: configuration, account: account, authorizeWrite: authorize)
            },
            makePrivateCleanup: { configuration, account in
                NativePrivateProfileDatabase(
                    configuration: configuration, account: account,
                    authorizeWrite: { _ in throw PrivateDataFailure.accountDeleted })
            })
    }
}
