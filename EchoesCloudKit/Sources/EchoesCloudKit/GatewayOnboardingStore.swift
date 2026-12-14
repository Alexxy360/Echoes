import EchoesCore
import Foundation

/// Device-local rules receipt and sharing choice, scoped to the verified Echoes account,
/// iCloud identity, container and environment. A new rules version requires explicit acceptance.
@MainActor public final class GatewayOnboardingStore {
    public static let rulesVersion = 1
    private let preferences: UserDefaults

    public init(preferences: UserDefaults = .standard) { self.preferences = preferences }

    public func hasAcceptedRules(for scope: PrivateAccountScope) -> Bool {
        preferences.integer(forKey: key(scope)) == Self.rulesVersion
    }
    public func acceptRules(for scope: PrivateAccountScope) {
        preferences.set(Self.rulesVersion, forKey: key(scope))
    }
    public func isMusicSharingEnabled(for scope: PrivateAccountScope) -> Bool {
        preferences.bool(forKey: musicKey(scope))
    }
    public func setMusicSharingEnabled(_ enabled: Bool, for scope: PrivateAccountScope) {
        if enabled {
            preferences.set(true, forKey: musicKey(scope))
        } else {
            preferences.removeObject(forKey: musicKey(scope))
        }
    }
    public func isBackgroundPresenceEnabled(for scope: PrivateAccountScope) -> Bool {
        preferences.bool(forKey: backgroundKey(scope))
    }
    public func setBackgroundPresenceEnabled(_ enabled: Bool, for scope: PrivateAccountScope) {
        if enabled {
            preferences.set(true, forKey: backgroundKey(scope))
        } else {
            preferences.removeObject(forKey: backgroundKey(scope))
        }
    }
    public func presenceRefreshInterval(for scope: PrivateAccountScope) -> PresenceRefreshInterval {
        PresenceRefreshInterval(rawValue: preferences.integer(forKey: frequencyKey(scope))) ?? .oneMinute
    }
    public func setPresenceRefreshInterval(_ interval: PresenceRefreshInterval, for scope: PrivateAccountScope) {
        preferences.set(interval.rawValue, forKey: frequencyKey(scope))
    }
    public func locationPrecision(for scope: PrivateAccountScope) -> PresenceLocationPrecision {
        PresenceLocationPrecision(rawValue: preferences.integer(forKey: locationPrecisionKey(scope))) ?? .oneKilometer
    }
    public func setLocationPrecision(_ precision: PresenceLocationPrecision, for scope: PrivateAccountScope) {
        preferences.set(precision.rawValue, forKey: locationPrecisionKey(scope))
    }
    public func erase(scope: PrivateAccountScope) {
        preferences.removeObject(forKey: frequencyKey(scope))
        preferences.removeObject(forKey: locationPrecisionKey(scope))
        preferences.removeObject(forKey: backgroundKey(scope))
        preferences.removeObject(forKey: key(scope))
        preferences.removeObject(forKey: musicKey(scope))
    }
    private func key(_ scope: PrivateAccountScope) -> String { "echoes.rules." + scope.digest }
    private func musicKey(_ scope: PrivateAccountScope) -> String { "echoes.music-sharing." + scope.digest }
    private func backgroundKey(_ scope: PrivateAccountScope) -> String {
        "echoes.background-presence." + scope.digest
    }
    private func locationPrecisionKey(_ scope: PrivateAccountScope) -> String {
        "echoes.presence-location-precision." + scope.digest
    }
    private func frequencyKey(_ scope: PrivateAccountScope) -> String {
        "echoes.background-presence-frequency." + scope.digest
    }
}
