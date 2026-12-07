#if DEBUG
    import CloudKit
    import CryptoKit
    import EchoesCloudKit
    import Foundation
    import Observation

    @MainActor @Observable final class CloudKitACLObservation {
        private(set) var running = false
        private(set) var attempted = false
        private(set) var report: CloudKitACLObservationExecutor.Report?
        private(set) var error: String?
        private(set) var reportWriteFailed = false
        private let plan: CloudKitACLObservationPlan?

        init() {
            do {
                guard
                    let url = Bundle.main.url(
                        forResource: "EchoesCloudKitACLObservation", withExtension: "json"),
                    (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 4097) <= 4096
                else { throw GatewayFailure.configuration }
                plan = try .init(data: Data(contentsOf: url), bundleIdentifier: Bundle.main.bundleIdentifier)
            } catch {
                plan = nil
                self.error = "Brak aktywnego inwentarza obserwacji."
            }
        }
        var canRun: Bool { !attempted && !running && plan?.inventory.isActive() == true }

        func run() async {
            guard canRun, let plan else { return }
            attempted = true
            running = true
            defer { running = false }
            let source = NativeCloudKitAccountSource(
                configuration: plan.inventory.privateControl.configuration)
            let account = CloudKitAccountSession(source: source)
            account.startMonitoring()
            defer { account.stopMonitoring() }
            await account.refresh()
            guard account.state == .ready, let owner = account.userRecordName else {
                error = "Konto iCloud nie jest dostępne."
                return
            }
            let actual = SHA256.hash(data: Data(owner.utf8)).map { String(format: "%02x", $0) }.joined()
            let revision = account.identityRevision
            let authorize: @MainActor () async throws -> Void = {
                guard actual == plan.expectedAccountSHA256,
                    actual != plan.inventory.serviceIdentitySHA256,
                    account.state == .ready, account.userRecordName == owner,
                    account.identityRevision == revision,
                    try await source.availability() == .available,
                    try await source.userRecordName() == owner,
                    account.state == .ready, account.userRecordName == owner,
                    account.identityRevision == revision
                else { throw GatewayFailure.accountMismatch }
            }
            let privateControl = PrivateProfileSDKProbe(plan: plan.inventory.privateControl)
            let result = await CloudKitACLObservationExecutor().run(
                plan: plan, identitySHA256: actual,
                transport: NativeACLProbeTransport(plan: plan.inventory), authorize: authorize,
                publicControl: {
                    do {
                        try await authorize()
                        let container = CKContainer(
                            identifier: plan.inventory.privateControl.configuration.containerIdentifier)
                        let id = try await container.userRecordID()
                        guard id.recordName == owner else { return false }
                        let rows = try await container.publicCloudDatabase.records(for: [id], desiredKeys: [])
                        guard rows.count == 1, let row = rows[id] else { return false }
                        let record = try row.get()
                        try await authorize()
                        return record.recordID == id && record.recordType == "Users"
                            && record.allKeys().isEmpty
                    } catch { return false }
                },
                privateControl: {
                    await privateControl.run()
                    guard let result = privateControl.report else { return false }
                    return result.accountAvailable && result.namespacesInitiallyAbsent
                        && result.createdAndRestored && result.changeTagsPresent
                        && result.staleWriteRejectedByServer && result.sameICloudNamespacesIsolated
                        && result.deletionGuardEnforced && result.cleanedZoneCount == 2
                        && result.cleanupVerified && result.failedStage == nil
                        && result.error == nil && result.cleanupError == nil
                })
            report = result
            do {
                let directory = try FileManager.default.url(
                    for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(result).write(
                    to: directory.appendingPathComponent("cloudkit-acl-observation-result.json"),
                    options: [.atomic, .completeFileProtection])
            } catch { reportWriteFailed = true }
        }
    }
#endif
