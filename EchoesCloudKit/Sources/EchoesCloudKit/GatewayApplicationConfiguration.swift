import Foundation

/// The application reads its deployment exclusively from its signed bundle. This does not
/// activate a service, validate a signing profile or authorize CloudKit Production operations.
public struct GatewayApplicationConfiguration: Sendable {
    public let gateway: GatewayConfiguration
    public let cloudKit: CloudKitConfiguration

    public init(
        infoDictionary: [String: Any], bundleIdentifier: String?,
        expectedEnvironment: CloudKitConfiguration.Environment = .production
    ) throws {
        guard bundleIdentifier == "mpvEcho.Echo",
            let settings = infoDictionary["EchoesGatewayApplication"] as? [String: Any],
            Set(settings.keys) == ["enabled", "origin", "container", "environment"],
            settings["enabled"] as? Bool == true,
            settings["container"] as? String == "iCloud.mpvEcho.Echo",
            settings["environment"] as? String == expectedEnvironment.rawValue,
            let origin = settings["origin"] as? String, let url = URL(string: origin),
            [
                "EchoesGatewayAuthenticationTrial", "EchoesGatewayLifecycleTrial",
                "EchoesGatewayDevelopmentTrial",
            ]
            .allSatisfy({ infoDictionary[$0] == nil || infoDictionary[$0] as? Bool == false }),
            infoDictionary["EchoesGatewayDevelopment"] == nil
        else { throw GatewayFailure.configuration }
        gateway = try GatewayConfiguration(origin: url, environment: expectedEnvironment)
        cloudKit = try CloudKitConfiguration(
            containerIdentifier: "iCloud.mpvEcho.Echo", environment: expectedEnvironment)
    }
}

/// Distinct trusted entry points share composition without removing the Development deadline.
/// Application lifetime is independent of test windows; token/provider permissions still apply.
public enum GatewayRuntimeActivation: Sendable {
    case development(GatewayDevelopmentActivation)
    case application(GatewayApplicationConfiguration)

    public var configuration: GatewayConfiguration {
        switch self {
        case .development(let value): value.configuration
        case .application(let value): value.gateway
        }
    }
    public var cloudKit: CloudKitConfiguration {
        switch self {
        case .development(let value): value.cloudKit
        case .application(let value): value.cloudKit
        }
    }
    public func isActive(at date: Date = Date()) -> Bool {
        switch self {
        case .development(let value): value.isActive(at: date)
        case .application: true
        }
    }

    /// Native CloudKit selects its database environment from the signed app, not an HTTP value.
    /// Build tooling must additionally verify the effective entitlements before distribution.
    public func validateBuildConfiguration(isDebug: Bool) throws {
        guard cloudKit.environment == (isDebug ? .development : .production) else {
            throw GatewayFailure.configuration
        }
    }
}
