#if DEBUG
    import CloudKit
    import CoreFoundation
    import CryptoKit
    import Foundation

    /// Read-only positive control for the exact twelve existing S2S seeds. Not an ACL result.
    public struct CloudKitACLOwnerControlPlan: Sendable {
        public static let purpose = "echoes-owner-public-control-development-v1"
        public let acl: CloudKitACLProbePlan
        let changeTags: [String]
        private struct Input: Decodable {
            let version: Int
            let purpose: String
            let canonicalSeedReceipt: String
        }
        private struct Receipt: Decodable {
            struct Window: Decodable {
                let id: String, mode: String
                let issuedAt: Int64, expiresAt: Int64
            }
            struct Seed: Decodable {
                let recordName: String, recordType: String, recordChangeTag: String
            }
            let schemaVersion: Int
            let planSHA256: String, runID: String, schemaSHA256: String, permitSHA256: String
            let keyID: String, publicKeySHA256: String
            let window: Window
            let seeds: [Seed]
        }
        public init(data: Data, bundleIdentifier: String?, now: Date = Date()) throws {
            do {
                guard data.count <= 16384,
                    let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                    Set(object.keys) == ["version", "purpose", "aclPlan", "canonicalSeedReceipt"],
                    let aclObject = object["aclPlan"] as? [String: Any]
                else { throw GatewayFailure.configuration }
                let input = try JSONDecoder().decode(Input.self, from: data)
                guard input.version == 1, input.purpose == Self.purpose else {
                    throw GatewayFailure.configuration
                }
                let acl = try CloudKitACLProbePlan(
                    data: JSONSerialization.data(withJSONObject: aclObject),
                    bundleIdentifier: bundleIdentifier, now: now)
                let bytes = Data(input.canonicalSeedReceipt.utf8)
                guard bytes.count <= 12288, ownerControlHash(bytes) == acl.seedReceiptSHA256,
                    let receiptObject = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                    Set(receiptObject.keys) == [
                        "schemaVersion", "planSHA256", "runID", "schemaSHA256", "window",
                        "permitSHA256", "keyID", "publicKeySHA256", "seeds",
                    ],
                    let window = receiptObject["window"] as? [String: Any],
                    Set(window.keys) == ["id", "issuedAt", "expiresAt", "mode"],
                    let seeds = receiptObject["seeds"] as? [[String: Any]], seeds.count == 12,
                    seeds.allSatisfy({ Set($0.keys) == ["recordName", "recordType", "recordChangeTag"] })
                else { throw GatewayFailure.configuration }
                let receipt = try JSONDecoder().decode(Receipt.self, from: bytes)
                let w = receipt.window
                guard receipt.schemaVersion == 1, receipt.runID == acl.runID,
                    receipt.schemaSHA256 == acl.schemaSHA256,
                    [receipt.planSHA256, receipt.permitSHA256, receipt.publicKeySHA256].allSatisfy(
                        ownerControlIsHash),
                    !receipt.keyID.isEmpty, receipt.keyID.utf8.count <= 128,
                    receipt.keyID.utf8.allSatisfy({
                        (48...57).contains($0) || (65...90).contains($0)
                            || (97...122).contains($0) || $0 == 45 || $0 == 95
                    }),
                    gatewayUUID(w.id), w.mode == "full", w.issuedAt >= 0,
                    w.expiresAt <= 9_007_199_254_740_991, w.expiresAt > w.issuedAt,
                    w.expiresAt - w.issuedAt <= 1_800_000,
                    Date(timeIntervalSince1970: Double(w.issuedAt / 1000)) == acl.notBefore,
                    Date(timeIntervalSince1970: Double(w.expiresAt / 1000)) == acl.expiresAt,
                    receipt.seeds.enumerated().allSatisfy({ index, seed in
                        seed.recordName == acl.targets[index].existingRecordName
                            && seed.recordType == acl.targets[index].recordType
                            && !seed.recordChangeTag.isEmpty && seed.recordChangeTag.utf8.count <= 512
                            && seed.recordChangeTag.utf8.allSatisfy({ (33...126).contains($0) })
                    })
                else { throw GatewayFailure.configuration }
                self.acl = acl
                changeTags = receipt.seeds.map(\.recordChangeTag)
            } catch { throw GatewayFailure.configuration }
        }
    }

    /// The native adapter drops all other record fields, including system identity metadata.
    public struct CloudKitACLOwnerControlRecord: Sendable {
        public let recordID: CKRecord.ID
        public let recordType: String
        public let changeTag: String?
        public let schemaVersion: Int64?
        public let onlySchemaVersionField: Bool
        public init(record: CKRecord) {
            recordID = record.recordID
            recordType = record.recordType
            changeTag = record.recordChangeTag
            onlySchemaVersionField = Set(record.allKeys()) == ["schemaVersion"]
            if let number = record["schemaVersion"] as? NSNumber,
                CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
                number.doubleValue == Double(number.int64Value)
            {
                schemaVersion = number.int64Value
            } else {
                schemaVersion = nil
            }
        }
        init(
            recordID: CKRecord.ID, recordType: String, changeTag: String?, schemaVersion: Int64?,
            onlySchemaVersionField: Bool
        ) {
            self.recordID = recordID
            self.recordType = recordType
            self.changeTag = changeTag
            self.schemaVersion = schemaVersion
            self.onlySchemaVersionField = onlySchemaVersionField
        }
    }

    @MainActor public protocol CloudKitACLOwnerControlTransport {
        var containerIdentifier: String { get }
        var databaseScope: CKDatabase.Scope { get }
        func read(_ target: CloudKitACLProbePlan.Target) async throws -> CloudKitACLOwnerControlRecord
    }

    @MainActor public final class CloudKitACLOwnerControlExecutor {
        public struct MatchedRecord: Codable, Sendable {
            public let recordType: String
            public let recordNameSHA256: String
            public let recordChangeTagSHA256: String
        }
        public struct Report: Codable, Sendable {
            public let purpose: String
            public let runID: String
            public let seedReceiptSHA256: String
            public let schemaSHA256: String
            public var ownerMatched = false
            public var records: [MatchedRecord] = []
            public var completed = false
            public var completedAt: Int64 = 0
            public var failure: String?
            public var cloudKitCode: Int?
        }
        private var attempted = false
        public init() {}
        public func run(
            plan: CloudKitACLOwnerControlPlan, transport: any CloudKitACLOwnerControlTransport,
            now: @escaping @MainActor () -> Date = { Date() },
            claim: @MainActor () throws -> Void,
            authorizeOwner: @escaping @MainActor () async throws -> String
        ) async -> Report {
            let acl = plan.acl
            var report = Report(
                purpose: CloudKitACLOwnerControlPlan.purpose, runID: acl.runID,
                seedReceiptSHA256: acl.seedReceiptSHA256, schemaSHA256: acl.schemaSHA256)
            func finish() -> Report {
                let finished = now()
                let value = finished.timeIntervalSince1970 * 1000
                report.completedAt =
                    value.isFinite && value >= 0 && value <= 9_007_199_254_740_991
                    ? Int64(value.rounded(.down)) : 0
                if report.completed && (!acl.isActive(at: finished) || Task.isCancelled) {
                    report.completed = false
                    report.failure = "scope"
                }
                return report
            }
            guard !attempted else {
                report.failure = "replayed"
                return finish()
            }
            attempted = true
            func check() async throws {
                guard acl.isActive(at: now()), !Task.isCancelled,
                    transport.containerIdentifier == acl.privateControl.configuration.containerIdentifier,
                    transport.databaseScope == .public
                else { throw GatewayFailure.configuration }
                guard try await authorizeOwner() == acl.serviceIdentitySHA256 else {
                    throw GatewayFailure.accountMismatch
                }
                guard acl.isActive(at: now()), !Task.isCancelled else { throw GatewayFailure.configuration }
            }
            var stage = "scope"
            do {
                try await check()
                report.ownerMatched = true
                stage = "claim"
                try claim()
                for (index, target) in acl.targets.enumerated() {
                    stage = "scope"
                    try await check()
                    stage = "read"
                    let record = try await transport.read(target)
                    stage = "scope"
                    try await check()
                    stage = "record"
                    guard record.recordID == CKRecord.ID(recordName: target.existingRecordName),
                        record.recordType == target.recordType, record.onlySchemaVersionField,
                        record.schemaVersion == Int64(acl.schemaMarker),
                        record.changeTag == plan.changeTags[index]
                    else { throw GatewayFailure.configuration }
                    report.records.append(
                        MatchedRecord(
                            recordType: target.recordType,
                            recordNameSHA256: ownerControlHash(Data(target.existingRecordName.utf8)),
                            recordChangeTagSHA256: ownerControlHash(Data(plan.changeTags[index].utf8))))
                }
                report.completed = report.records.count == 12
            } catch {
                report.failure = stage
                report.cloudKitCode = (error as? CKError)?.code.rawValue
            }
            return finish()
        }
    }

    private func ownerControlHash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    private func ownerControlIsHash(_ value: String) -> Bool {
        value.utf8.count == 64
            && value.utf8.allSatisfy {
                (48...57).contains($0) || (97...102).contains($0)
            }
    }
#endif
