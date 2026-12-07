import Foundation

/// Device-local rules receipt, scoped to the verified Echoes account, iCloud identity, container
/// and environment. Contains only the accepted version; names and credentials remain elsewhere.
/// A new account or rules version requires explicit acceptance again.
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
    public func erase(scope: PrivateAccountScope) {
        preferences.removeObject(forKey: key(scope))
    }
    private func key(_ scope: PrivateAccountScope) -> String { "echoes.rules." + scope.digest }
}
