import Foundation
import Testing

@testable import EchoesCloudKit

@Test @MainActor func rulesReceiptSurvivesRecreationAndIsIsolatedFromOtherAccountsAndEnvironments()
    throws
{
    let suite = "EchoesRulesTests-" + UUID().uuidString
    let preferences = try #require(UserDefaults(suiteName: suite))
    defer { preferences.removePersistentDomain(forName: suite) }
    let development = try CloudKitConfiguration(
        containerIdentifier: "iCloud.example.rules", environment: .development)
    let account = "10000000-0000-4000-8000-000000000001"
    let a = try PrivateAccountScope(configuration: development, accountID: account, cloudKitRecordName: "A")
    let b = try PrivateAccountScope(
        configuration: development, accountID: "10000000-0000-4000-8000-000000000002",
        cloudKitRecordName: "A")
    let otherICloud = try PrivateAccountScope(
        configuration: development, accountID: account, cloudKitRecordName: "B")
    let production = try PrivateAccountScope(
        configuration: .init(containerIdentifier: "iCloud.example.rules", environment: .production),
        accountID: account, cloudKitRecordName: "A")
    preferences.set(true, forKey: "privacyAcceptedV2")
    let first = GatewayOnboardingStore(preferences: preferences)
    #expect(!first.hasAcceptedRules(for: a))
    first.acceptRules(for: a)
    #expect(!first.isMusicSharingEnabled(for: a))
    first.setMusicSharingEnabled(true, for: a)
    #expect(!first.isBackgroundPresenceEnabled(for: a))
    first.setBackgroundPresenceEnabled(true, for: a)
    #expect(first.backgroundPresenceFrequency(for: a) == .balanced)
    first.setBackgroundPresenceFrequency(.saver, for: a)
    let reopened = GatewayOnboardingStore(preferences: preferences)
    #expect(reopened.hasAcceptedRules(for: a))
    #expect(!reopened.hasAcceptedRules(for: b))
    #expect(!reopened.hasAcceptedRules(for: otherICloud))
    #expect(!reopened.hasAcceptedRules(for: production))
    #expect(reopened.isBackgroundPresenceEnabled(for: a))
    #expect(reopened.backgroundPresenceFrequency(for: a) == .saver)
    #expect(reopened.backgroundPresenceFrequency(for: b) == .balanced)
    #expect(reopened.backgroundPresenceFrequency(for: otherICloud) == .balanced)
    #expect(reopened.backgroundPresenceFrequency(for: production) == .balanced)
    #expect(!reopened.isBackgroundPresenceEnabled(for: b))
    #expect(!reopened.isBackgroundPresenceEnabled(for: otherICloud))
    #expect(!reopened.isBackgroundPresenceEnabled(for: production))
    #expect(reopened.isMusicSharingEnabled(for: a))
    #expect(!reopened.isMusicSharingEnabled(for: b))
    #expect(!reopened.isMusicSharingEnabled(for: otherICloud))
    #expect(!reopened.isMusicSharingEnabled(for: production))
    reopened.setMusicSharingEnabled(false, for: a)
    #expect(!first.isMusicSharingEnabled(for: a))
    reopened.setMusicSharingEnabled(true, for: a)
    reopened.acceptRules(for: b)
    reopened.erase(scope: a)
    #expect(!first.isBackgroundPresenceEnabled(for: a))
    #expect(first.backgroundPresenceFrequency(for: a) == .balanced)
    #expect(!first.isMusicSharingEnabled(for: a))
    #expect(!first.hasAcceptedRules(for: a))
    #expect(first.hasAcceptedRules(for: b))
    #expect(preferences.bool(forKey: "privacyAcceptedV2"))
}

@Test @MainActor func olderOrUnknownRulesReceiptDoesNotAcceptTheCurrentRules() throws {
    let suite = "EchoesRulesTests-" + UUID().uuidString
    let preferences = try #require(UserDefaults(suiteName: suite))
    defer { preferences.removePersistentDomain(forName: suite) }
    let scope = try PrivateAccountScope(
        configuration: .init(containerIdentifier: "iCloud.example.rules", environment: .development),
        accountID: "10000000-0000-4000-8000-000000000001", cloudKitRecordName: "A")
    let store = GatewayOnboardingStore(preferences: preferences)
    store.acceptRules(for: scope)
    let key = try #require(
        preferences.dictionaryRepresentation().keys.first { $0.hasPrefix("echoes.rules.") })
    for version in [0, GatewayOnboardingStore.rulesVersion + 1] {
        preferences.set(version, forKey: key)
        #expect(!store.hasAcceptedRules(for: scope))
    }
}
