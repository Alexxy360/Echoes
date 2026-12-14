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
            if ProcessInfo.processInfo.environment["ECHOES_GATEWAY_STARTUP_UI_PREVIEW"] != nil
                || ProcessInfo.processInfo.environment["ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"] != nil
            {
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
        _services = State(initialValue: AppServices.inactive())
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
                } else if let startupPreview = ProcessInfo.processInfo.environment[
                    "ECHOES_GATEWAY_STARTUP_UI_PREVIEW"]
                {
                    GatewayStartupPreviewView(mode: startupPreview)
                } else if let entryPreview = ProcessInfo.processInfo.environment[
                    "ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"]
                {
                    if entryPreview == "1" {
                        GatewayAccountRootView()
                    } else {
                        GatewayEntryPreviewView(mode: entryPreview)
                    }
                } else if Self.isDevelopmentGatewayTrial {
                    if Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayAuthenticationTrial") as? Bool
                        == true
                        || Bundle.main.object(forInfoDictionaryKey: "EchoesGatewayLifecycleTrial") as? Bool
                            == true
                        || ProcessInfo.processInfo.environment["ECHOES_GATEWAY_AUTH_CHECK"] == "1"
                    {
                        GatewayAuthCheckView()
                    } else {
                        GatewayAccountRootView()
                    }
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
                } else if ProcessInfo.processInfo.environment["ECHOES_DEMO_MODE"] == "1" {
                    ContentView(services: services)
                } else {
                    GatewayAccountRootView()
                }
            #else
                GatewayAccountRootView()
            #endif
        }
    }
}
