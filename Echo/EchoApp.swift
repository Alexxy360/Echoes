import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFunctions
import SwiftUI

@main
struct EchoApp: App {
    @State private var services: AppServices

    #if DEBUG
        private static var isCloudKitIdentityCheck: Bool {
            Bundle.main.object(forInfoDictionaryKey: "EchoesCloudKitIdentityCheck") as? Bool == true
                || ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_IDENTITY_CHECK"] == "1"
        }

        private static var isCloudKitACLProbe: Bool {
            Bundle.main.object(forInfoDictionaryKey: "EchoesCloudKitACLProbe") as? Bool == true
        }

        private static var isCloudKitACLOwnerControlPreview: Bool {
            ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_ACL_OWNER_VIEW_PREVIEW"] == "1"
        }

        private static var isDevelopmentGatewayTrial: Bool {
            Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayAuthenticationTrial") as? Bool == true
                || Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayLifecycleTrial") as? Bool == true
                || Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayDevelopmentTrial") as? Bool == true
        }
    #endif

    init() {
        #if DEBUG
            // A locally signed diagnostic must stay read-only after launching from its icon,
            // even if another development flag or demo environment is still present.
            if Self.isCloudKitIdentityCheck {
                _services = State(initialValue: AppServices.inactive())
                return
            }
            if Self.isCloudKitACLProbe || Self.isCloudKitACLOwnerControlPreview {
                _services = State(initialValue: AppServices.inactive())
                return
            }
            if ProcessInfo.processInfo.environment["ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"] == "1" {
                _services = State(initialValue: AppServices.inactive())
                return
            }
            if Self.isDevelopmentGatewayTrial
                || ProcessInfo.processInfo.environment["ECHOES_PRIVATE_PROFILE_SDK_TEST"] == "1"
                || ProcessInfo.processInfo.environment["ECHOES_AVATAR_REPORT_REVIEW_UI_PREVIEW"] != nil
                || ProcessInfo.processInfo.environment["ECHOES_REPORT_REVIEW_UI_PREVIEW"] != nil
                || ProcessInfo.processInfo.environment["ECHOES_AVATAR_REVIEW_UI_PREVIEW"] != nil
                || ProcessInfo.processInfo.environment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] != nil
                || ProcessInfo.processInfo.environment["ECHOES_GATEWAY_DELETION_UI_PREVIEW"] != nil
                || ProcessInfo.processInfo.environment["ECHOES_DEMO_MODE"] == "1"
                || ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_PROBE"] == "1"
                || ProcessInfo.processInfo.environment["ECHOES_GATEWAY_STORAGE_CHECK"] == "1"
                || ProcessInfo.processInfo.environment["ECHOES_GATEWAY_AUTH_CHECK"] == "1"
            {
                _services = State(
                    initialValue: ProcessInfo.processInfo.environment["ECHOES_DEMO_MODE"] == "1"
                        ? AppServices.preview() : AppServices.inactive())
                return
            }
        #endif
        Self.configureFirebase()
        _services = State(initialValue: AppServices(client: FirebaseCommunityAPI()))
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
                if Self.isCloudKitIdentityCheck {
                    CloudKitIdentityCheckView()
                } else if Self.isCloudKitACLProbe {
                    CloudKitACLProbeView()
                } else if Self.isCloudKitACLOwnerControlPreview {
                    CloudKitACLOwnerControlView()
                } else if ProcessInfo.processInfo.environment["ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"] == "1"
                {
                    GatewayAccountRootView()
                } else if Self.isDevelopmentGatewayTrial {
                    GatewayAuthCheckView()
                } else if ProcessInfo.processInfo.environment["ECHOES_PRIVATE_PROFILE_SDK_TEST"] == "1" {
                    PrivateProfileSDKProbeView()
                } else if let mode = ProcessInfo.processInfo.environment[
                    "ECHOES_AVATAR_REPORT_REVIEW_UI_PREVIEW"]
                {
                    AvatarReportReviewPreviewView(mode: mode)
                } else if let mode = ProcessInfo.processInfo.environment["ECHOES_REPORT_REVIEW_UI_PREVIEW"] {
                    ReportReviewPreviewView(mode: mode)
                } else if let mode = ProcessInfo.processInfo.environment["ECHOES_AVATAR_REVIEW_UI_PREVIEW"] {
                    AvatarReviewPreviewView(mode: mode)
                } else if let mode = ProcessInfo.processInfo.environment[
                    "ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"]
                {
                    GatewayCommunityPreviewView(mode: mode)
                } else if let mode = ProcessInfo.processInfo.environment["ECHOES_GATEWAY_DELETION_UI_PREVIEW"]
                {
                    GatewayDeletionPreviewView(mode: mode)
                } else if ProcessInfo.processInfo.environment["ECHOES_GATEWAY_AUTH_CHECK"] == "1" {
                    GatewayAuthCheckView()
                } else if ProcessInfo.processInfo.environment["ECHOES_GATEWAY_STORAGE_CHECK"] == "1" {
                    GatewayStorageCheckView()

                } else if ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_PROBE"] == "1" {
                    CloudKitProbeView()
                } else {
                    ContentView(services: services)
                }
            #else
                ContentView(services: services)
            #endif
        }
    }

    private static func configureFirebase() {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
            let options = FirebaseOptions(contentsOfFile: path)
        else { return }
        AppCheck.setAppCheckProviderFactory(EchoesAppCheckFactory())
        #if DEBUG
            let emulator = ProcessInfo.processInfo.environment["ECHOES_USE_EMULATORS"] == "1"
            if emulator { options.projectID = "demo-echoes" }
        #endif
        FirebaseApp.configure(options: options)
        #if DEBUG
            if emulator {
                let host = ProcessInfo.processInfo.environment["ECHOES_EMULATOR_HOST"] ?? "127.0.0.1"
                Auth.auth().useEmulator(withHost: host, port: 9099)
                Functions.functions(region: "europe-west1").useEmulator(withHost: host, port: 5001)
            }
        #endif
    }
}

private final class EchoesAppCheckFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        #if DEBUG
            return AppCheckDebugProvider(app: app)
        #else
            return AppAttestProvider(app: app) ?? DeviceCheckProvider(app: app)
        #endif
    }
}
