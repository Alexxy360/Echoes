#if DEBUG
    import CloudKit
    import CryptoKit
    import EchoesCloudKit
    import Foundation
    import Observation

    /// Explicit diagnostic bundle only. Reads the existing S2S seeds, never modifies CloudKit.
    @MainActor @Observable final class CloudKitACLOwnerControlProbe {
        private(set) var running = false
        private(set) var attempted = false
        private(set) var report: CloudKitACLOwnerControlExecutor.Report?
        private(set) var error: String?
        private(set) var reportWriteFailed = false
        private let plan: CloudKitACLOwnerControlPlan?
        init() {
            do {
                guard
                    Bundle.main.object(forInfoDictionaryKey: "EchoesCloudKitACLOwnerControl") as? Bool
                        == true,
                    let url = Bundle.main.url(
                        forResource: "EchoesCloudKitACLOwnerControl", withExtension: "json"),
                    (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 16385) <= 16384
                else { throw GatewayFailure.configuration }
                plan = try CloudKitACLOwnerControlPlan(
                    data: Data(contentsOf: url), bundleIdentifier: Bundle.main.bundleIdentifier)
            } catch {
                plan = nil
                self.error = "Brak aktywnego zestawu kontrolnego."
            }
        }
        var canRun: Bool { !attempted && !running && plan?.acl.isActive() == true }
        private func claim(_ plan: PrivateProfileProbePlan) throws {
            let documents = try FileManager.default.url(
                for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let directory = documents.appendingPathComponent("CloudKitACLOwnerControl", isDirectory: true)
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700, .protectionKey: FileProtectionType.complete])
            let values = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw GatewayFailure.configuration
            }
            try PrivateProfileProbeClaim(directory: directory).claim(plan)
        }
        func run() async {
            guard canRun, let plan else { return }
            attempted = true
            running = true
            defer { running = false }
            let source = NativeCloudKitAccountSource(configuration: plan.acl.privateControl.configuration)
            let account = CloudKitAccountSession(source: source)
            account.startMonitoring()
            defer { account.stopMonitoring() }
            await account.refresh()
            let owner = account.userRecordName
            let revision = account.identityRevision
            let authorizeOwner: @MainActor () async throws -> String = {
                guard let owner, account.state == .ready, account.userRecordName == owner,
                    account.identityRevision == revision,
                    try await source.availability() == .available, try await source.userRecordName() == owner,
                    account.state == .ready, account.userRecordName == owner,
                    account.identityRevision == revision
                else { throw GatewayFailure.accountMismatch }
                return SHA256.hash(data: Data(owner.utf8)).map { String(format: "%02x", $0) }.joined()
            }
            let result = await CloudKitACLOwnerControlExecutor().run(
                plan: plan, transport: NativeACLOwnerControlTransport(plan: plan),
                claim: { try self.claim(plan.acl.privateControl) }, authorizeOwner: authorizeOwner)
            report = result
            do {
                let directory = try FileManager.default.url(
                    for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(result).write(
                    to: directory.appendingPathComponent("cloudkit-acl-owner-control-result.json"),
                    options: [.atomic, .completeFileProtection])
            } catch { reportWriteFailed = true }
        }
    }

    @MainActor private final class NativeACLOwnerControlTransport: CloudKitACLOwnerControlTransport {
        private let container: CKContainer
        private let database: CKDatabase
        var containerIdentifier: String { container.containerIdentifier ?? "" }
        var databaseScope: CKDatabase.Scope { database.databaseScope }
        init(plan: CloudKitACLOwnerControlPlan) {
            container = CKContainer(identifier: plan.acl.privateControl.configuration.containerIdentifier)
            database = container.publicCloudDatabase
        }
        func read(_ target: CloudKitACLProbePlan.Target) async throws -> CloudKitACLOwnerControlRecord {
            // Same API and default CKRecord.ID construction as the ordinary-account read.
            let id = CKRecord.ID(recordName: target.existingRecordName)
            return CloudKitACLOwnerControlRecord(record: try await database.record(for: id))
        }
    }
#endif
