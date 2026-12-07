#if DEBUG
    import CloudKit
    import CryptoKit
    import EchoesCloudKit
    import Foundation
    import Observation

    /// Read-only account comparison. Optional public control fetches only the current system Users ID.
    /// Never fetches profiles or reads/writes application content.
    @MainActor @Observable
    final class CloudKitIdentityCheck {
        struct Report: Codable {
            var runIdentifier = UUID().uuidString
            var startedAt = Date()
            var mode = "account-identity-only"
            var environment = "Development"
            var container = "iCloud.mpvEcho.Echo"
            var accountAvailable = false
            var accountMatchesServiceIdentity: Bool?
            var ownPublicSystemRecordReadable: Bool?
            var ownPublicSystemRecordErrorCode: Int?
            var comparedIdentitySHA256: String?
            var error: String?
        }
        private(set) var running = false
        private(set) var report: Report?
        private(set) var reportFileError = false

        func run() async {
            guard !running else { return }
            running = true
            reportFileError = false
            defer { running = false }
            var result = Report()
            do {
                let environment = ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_SERVICE_ID_HASH"]
                let bundledValue = Bundle.main.object(
                    forInfoDictionaryKey: "EchoesCloudKitServiceIdentitySHA256")
                let bundled = bundledValue as? String
                // The signed diagnostic can carry its comparison hash across cold starts.
                // Malformed or conflicting inputs fail before contacting CloudKit.
                guard bundledValue == nil || bundled != nil,
                    environment == nil || bundled == nil || environment == bundled,
                    let expected = bundled ?? environment,
                    expected.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil
                else { throw CloudKitFailure.configuration }
                let configuration = try CloudKitConfiguration(
                    containerIdentifier: result.container, environment: .development)
                let source = NativeCloudKitAccountSource(configuration: configuration)
                let account = CloudKitAccountSession(source: source)
                account.startMonitoring()
                defer { account.stopMonitoring() }
                await account.refresh()
                guard account.state == .ready, let identity = account.userRecordName else {
                    throw account.failure ?? CloudKitFailure.unavailable
                }
                result.accountAvailable = true
                let actual = SHA256.hash(data: Data(identity.utf8))
                    .map { String(format: "%02x", $0) }.joined()
                result.accountMatchesServiceIdentity = actual == expected
                if ProcessInfo.processInfo.environment["ECHOES_CLOUDKIT_OWN_PUBLIC_CONTROL"] == "1" {
                    result.ownPublicSystemRecordReadable = false
                    let revision = account.identityRevision
                    do {
                        let container = CKContainer(identifier: configuration.containerIdentifier)
                        let id = try await container.userRecordID()
                        guard account.state == .ready, account.identityRevision == revision,
                            id.recordName == identity, account.userRecordName == identity
                        else { throw CloudKitFailure.unavailable }
                        // Empty desiredKeys excludes every custom field, including the system Users roles.
                        let rows = try await container.publicCloudDatabase.records(
                            for: [id], desiredKeys: [])
                        guard rows.count == 1, let row = rows[id] else {
                            throw CloudKitFailure.unavailable
                        }
                        let record = try row.get()
                        guard record.recordID == id, record.recordType == "Users",
                            record.allKeys().isEmpty, account.state == .ready,
                            account.identityRevision == revision, account.userRecordName == identity,
                            try await source.availability() == .available,
                            try await source.userRecordName() == identity,
                            account.state == .ready, account.identityRevision == revision,
                            account.userRecordName == identity
                        else { throw CloudKitFailure.unavailable }
                        result.ownPublicSystemRecordReadable = true
                        // Kept only in the private diagnostic result, for comparing A against B offline.
                        result.comparedIdentitySHA256 = actual
                    } catch {
                        result.ownPublicSystemRecordErrorCode = (error as? CKError)?.code.rawValue
                        throw error
                    }
                }
            } catch {
                result.error = CloudKitFailure.classify(error).localizedDescription
            }
            report = result
            do {
                let directory = try FileManager.default.url(
                    for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                try encoder.encode(result).write(
                    to: directory.appendingPathComponent("cloudkit-identity-result.json"), options: .atomic)
            } catch { reportFileError = true }
        }
    }
#endif
