#if DEBUG
    import CloudKit
    import Foundation

    /// Version 2 records native observations. Only the server witness can establish isolation.
    /// The version 1 explicit-permission-denial protocol remains unchanged.
    public struct CloudKitACLObservationPlan: Sendable {
        public let inventory: CloudKitACLProbePlan
        public let participant: String
        public let expectedAccountSHA256: String

        public init(data: Data, bundleIdentifier: String?, now: Date = Date()) throws {
            do {
                struct Header: Decodable { let version: Int }
                guard data.count <= 4096,
                    try JSONDecoder().decode(Header.self, from: data).version == 2,
                    var value = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                    let participant = value.removeValue(forKey: "participant") as? String,
                    ["A", "B"].contains(participant),
                    let expected = value.removeValue(forKey: "expectedAccountSHA256") as? String,
                    expected.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil,
                    expected != value["serviceIdentitySHA256"] as? String
                else { throw GatewayFailure.configuration }
                value["version"] = 1
                inventory = try CloudKitACLProbePlan(
                    data: JSONSerialization.data(withJSONObject: value),
                    bundleIdentifier: bundleIdentifier, now: now)
                self.participant = participant
                expectedAccountSHA256 = expected
            } catch { throw GatewayFailure.configuration }
        }
    }

    public struct CloudKitACLObservationOutcome: Codable, Equatable, Sendable {
        public enum Disposition: String, Codable, Sendable {
            case permissionDenied, notDisclosed, deleteAcknowledged, unexpectedlyAllowed, inconclusive
        }
        public let disposition: Disposition
        public let rootCode: Int?
        public let itemCode: Int?
        public static let unexpectedlyAllowed = Self(
            disposition: .unexpectedlyAllowed, rootCode: nil, itemCode: nil)

        /// A successful delete response is only an acknowledgement. The independent server
        /// witness must still prove that the known existing seed was NOT deleted or changed.
        public static func deletionResult(
            _ results: [CKRecord.ID: Result<Void, any Error>], recordID: CKRecord.ID
        ) -> Self {
            guard results.count == 1, let result = results[recordID] else {
                return .init(disposition: .inconclusive, rootCode: nil, itemCode: nil)
            }
            switch result {
            case .success:
                return .init(disposition: .deleteAcknowledged, rootCode: nil, itemCode: nil)
            case .failure(let error): return .classify(error, recordID: recordID)
            }
        }

        public static func classify(_ error: any Error, recordID: CKRecord.ID) -> Self {
            guard let error = error as? CKError else {
                return .init(disposition: .inconclusive, rootCode: nil, itemCode: nil)
            }
            var code = error.code
            var itemCode: Int?
            if code == .partialFailure {
                guard let items = error.partialErrorsByItemID, items.count == 1,
                    let nested = items[recordID] as? CKError
                else {
                    return .init(disposition: .inconclusive, rootCode: code.rawValue, itemCode: nil)
                }
                code = nested.code
                itemCode = code.rawValue
            }
            let disposition: Disposition =
                code == .permissionFailure
                ? .permissionDenied
                : code == .unknownItem ? .notDisclosed : .inconclusive
            return .init(disposition: disposition, rootCode: error.code.rawValue, itemCode: itemCode)
        }

        public func permitsObservation(of operation: CloudKitACLProbeOperation) -> Bool {
            disposition == .permissionDenied || (disposition == .notDisclosed && operation != .create)
                || (disposition == .deleteAcknowledged && operation == .delete)
        }
    }

    @MainActor public protocol CloudKitACLObservationTransport {
        func observe(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> CloudKitACLObservationOutcome
    }

    @MainActor public final class CloudKitACLObservationExecutor {
        public struct Entry: Codable, Sendable {
            public let recordType: String
            public let operation: CloudKitACLProbeOperation
            public let outcome: CloudKitACLObservationOutcome
        }
        public struct Report: Encodable, Sendable {
            public let version = 2
            public let runID: String
            public let participant: String
            public let accountIdentitySHA256: String
            public let seedReceiptSHA256: String
            public let schemaSHA256: String
            public var ownPublicSystemControlPassed = false
            public var privateControlPassed = false
            public var operations: [Entry] = []
            public var failure: String?
            public var observationsCompleted = false
            // Deliberately no `isolationAccepted`: an independent server postcondition is mandatory.
        }
        private var attempted = false
        public init() {}
        public func run(
            plan: CloudKitACLObservationPlan, identitySHA256: String,
            transport: any CloudKitACLObservationTransport,
            now: @escaping @MainActor () -> Date = { Date() },
            authorize: @escaping @MainActor () async throws -> Void,
            publicControl: @escaping @MainActor () async -> Bool,
            privateControl: @escaping @MainActor () async -> Bool
        ) async -> Report {
            let inventory = plan.inventory
            var result = Report(
                runID: inventory.runID, participant: plan.participant,
                accountIdentitySHA256: identitySHA256,
                seedReceiptSHA256: inventory.seedReceiptSHA256, schemaSHA256: inventory.schemaSHA256)
            guard !attempted else {
                result.failure = "replayed"
                return result
            }
            attempted = true
            func check() async throws {
                guard identitySHA256 == plan.expectedAccountSHA256,
                    identitySHA256 != inventory.serviceIdentitySHA256,
                    inventory.isActive(at: now()), !Task.isCancelled
                else { throw GatewayFailure.configuration }
                try await authorize()
                guard inventory.isActive(at: now()), !Task.isCancelled else {
                    throw GatewayFailure.configuration
                }
            }
            do {
                try await check()
                guard await publicControl() else {
                    result.failure = "public-control"
                    return result
                }
                try await check()
                result.ownPublicSystemControlPassed = true
                guard await privateControl() else {
                    result.failure = "private-control"
                    return result
                }
                try await check()
                result.privateControlPassed = true
                for target in inventory.targets {
                    for operation in CloudKitACLProbeOperation.allCases {
                        try await check()
                        let outcome = await transport.observe(operation, target: target)
                        try await check()
                        result.operations.append(
                            .init(
                                recordType: target.recordType, operation: operation, outcome: outcome))
                        guard outcome.permitsObservation(of: operation) else {
                            result.failure =
                                outcome.disposition == .unexpectedlyAllowed
                                ? "public-access-allowed" : "inconclusive"
                            return result
                        }
                    }
                }
                result.observationsCompleted = result.operations.count == 48
            } catch { result.failure = "scope-or-lifecycle-changed" }
            return result
        }
    }
#endif
