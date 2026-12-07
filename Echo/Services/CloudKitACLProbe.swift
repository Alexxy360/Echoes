#if DEBUG
    import CloudKit
    import CryptoKit
    import EchoesCloudKit
    import Foundation
    import Observation

    /// Diagnostic-only. Its fixed public inventory never overlaps application record names.
    @MainActor @Observable final class CloudKitACLProbe {
        private(set) var running = false
        private(set) var attempted = false
        private(set) var report: CloudKitACLProbeExecutor.Report?
        private(set) var error: String?
        private(set) var reportWriteFailed = false
        private let plan: CloudKitACLProbePlan?
        init() {
            do {
                guard let url = Bundle.main.url(forResource: "EchoesCloudKitACLProbe", withExtension: "json"),
                    (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 4097) <= 4096
                else { throw GatewayFailure.configuration }
                plan = try CloudKitACLProbePlan(
                    data: Data(contentsOf: url), bundleIdentifier: Bundle.main.bundleIdentifier)
            } catch {
                plan = nil
                self.error = "Brak aktywnego inwentarza testu."
            }
        }
        var canRun: Bool { !attempted && !running && plan?.isActive() == true }
        func run() async {
            if plan?.isActive() == false {
                error = "Okno próby wygasło."
                return
            }
            guard canRun, let plan else { return }
            attempted = true
            running = true
            defer { running = false }
            let source = NativeCloudKitAccountSource(configuration: plan.privateControl.configuration)
            let account = CloudKitAccountSession(source: source)
            account.startMonitoring()
            defer { account.stopMonitoring() }
            await account.refresh()
            guard account.state == .ready, let owner = account.userRecordName,
                SHA256.hash(data: Data(owner.utf8)).map({ String(format: "%02x", $0) }).joined()
                    != plan.serviceIdentitySHA256
            else {
                error = "Potrzebne jest zwykłe konto iCloud inne niż konto administratora."
                return
            }
            let revision = account.identityRevision
            let authorize: @MainActor () async throws -> Void = {
                guard account.state == .ready, account.userRecordName == owner,
                    account.identityRevision == revision,
                    try await source.availability() == .available, try await source.userRecordName() == owner,
                    account.state == .ready, account.userRecordName == owner,
                    account.identityRevision == revision
                else { throw GatewayFailure.accountMismatch }
            }
            let control = PrivateProfileSDKProbe(plan: plan.privateControl)
            let transport = NativeACLProbeTransport(plan: plan)
            let result = await CloudKitACLProbeExecutor().run(
                plan: plan, transport: transport, authorize: authorize,
                positiveControl: {
                    await control.run()
                    guard let report = control.report else { return false }
                    return report.accountAvailable && report.namespacesInitiallyAbsent
                        && report.createdAndRestored
                        && report.changeTagsPresent && report.staleWriteRejectedByServer
                        && report.sameICloudNamespacesIsolated
                        && report.deletionGuardEnforced && report.cleanedZoneCount == 2
                        && report.cleanupVerified
                        && report.failedStage == nil && report.error == nil && report.cleanupError == nil
                })
            report = result
            do {
                let directory = try FileManager.default.url(
                    for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let file = directory.appendingPathComponent("cloudkit-acl-result.json")
                try encoder.encode(result).write(to: file, options: [.atomic, .completeFileProtection])
            } catch { reportWriteFailed = true }
        }
    }

    @MainActor
    final class NativeACLProbeTransport: CloudKitACLProbeTransport,
        CloudKitACLObservationTransport
    {
        private let database: CKDatabase
        private let marker: Int
        init(plan: CloudKitACLProbePlan) {
            database =
                CKContainer(identifier: plan.privateControl.configuration.containerIdentifier)
                .publicCloudDatabase
            marker = plan.schemaMarker
        }
        func perform(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> CloudKitACLProbeOutcome
        {
            switch await result(operation, target: target) {
            case .success: return .unexpectedlyAllowed
            case .failure(let error):
                let id = recordID(operation, target: target)
                return .classify(error, recordID: id)
            }
        }
        func observe(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> CloudKitACLObservationOutcome
        {
            if operation == .delete {
                let id = recordID(operation, target: target)
                do {
                    // Inspect the exact per-record result; the convenience delete API
                    // cannot establish whether a hidden record was actually deleted.
                    let response = try await database.modifyRecords(
                        saving: [], deleting: [id], savePolicy: .ifServerRecordUnchanged, atomically: false)
                    guard response.saveResults.isEmpty else {
                        return .classify(GatewayFailure.configuration, recordID: id)
                    }
                    return .deletionResult(response.deleteResults, recordID: id)
                } catch { return .classify(error, recordID: id) }
            }
            switch await result(operation, target: target) {
            case .success: return .unexpectedlyAllowed
            case .failure(let error): return .classify(error, recordID: recordID(operation, target: target))
            }
        }
        private func recordID(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target)
            -> CKRecord.ID
        {
            CKRecord.ID(recordName: operation == .create ? target.newRecordName : target.existingRecordName)
        }
        private func result(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> Result<Void, any Error>
        {
            let id = recordID(operation, target: target)
            do {
                switch operation {
                case .read:
                    _ = try await database.record(for: id)
                case .create, .update:
                    let record = CKRecord(recordType: target.recordType, recordID: id)
                    record["schemaVersion"] = (operation == .create ? marker : marker + 1) as NSNumber
                    let response = try await database.modifyRecords(
                        saving: [record], deleting: [],
                        savePolicy: operation == .create ? .ifServerRecordUnchanged : .changedKeys,
                        atomically: false)
                    guard response.saveResults.count == 1, let value = response.saveResults[id] else {
                        return .failure(GatewayFailure.configuration)
                    }
                    _ = try value.get()
                case .delete:
                    _ = try await database.deleteRecord(withID: id)
                }
                return .success(())
            } catch { return .failure(error) }
        }
    }
#endif
