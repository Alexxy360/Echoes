import Foundation

/// A future release reads its deployment exclusively from its signed bundle. This does not
/// activate a service, validate a signing profile or authorize CloudKit Production operations.
public struct GatewayApplicationConfiguration: Sendable {
    public let gateway: GatewayConfiguration
    public let cloudKit: CloudKitConfiguration

    public init(infoDictionary: [String: Any], bundleIdentifier: String?) throws {
        guard bundleIdentifier == "mpvEcho.Echo",
            let settings = infoDictionary["EchoesGatewayApplication"] as? [String: Any],
            Set(settings.keys) == ["enabled", "origin", "container", "environment"],
            settings["enabled"] as? Bool == true,
            settings["container"] as? String == "iCloud.mpvEcho.Echo",
            settings["environment"] as? String == CloudKitConfiguration.Environment.production.rawValue,
            let origin = settings["origin"] as? String, let url = URL(string: origin),
            [
                "EchoesGatewayAuthenticationTrial", "EchoesGatewayLifecycleTrial",
                "EchoesGatewayDevelopmentTrial",
            ]
            .allSatisfy({ infoDictionary[$0] == nil || infoDictionary[$0] as? Bool == false }),
            infoDictionary["EchoesGatewayDevelopment"] == nil
        else { throw GatewayFailure.configuration }
        gateway = try GatewayConfiguration(origin: url, environment: .production)
        cloudKit = try CloudKitConfiguration(
            containerIdentifier: "iCloud.mpvEcho.Echo", environment: .production)
    }
}
