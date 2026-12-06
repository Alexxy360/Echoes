#if DEBUG
    import Foundation
    import CloudKit
    import CryptoKit

    /// Installed only in a bounded diagnostic bundle. No arbitrary record names, fields or databases.
    public struct CloudKitACLProbePlan: Sendable {
        public static let recordTypes = [
            "EchoesAccessProbeV1", "EchoesAvatarProfileV1", "EchoesAvatarReportV1", "EchoesAvatarV1",
            "EchoesBlockV1", "EchoesLocalMessageV1", "EchoesPresenceV1", "EchoesPrivateProfileV1",
            "EchoesPrivateScopeV1", "EchoesPublicProfileV1", "EchoesRegistryCheckpointV1", "EchoesReportV1",
        ]
        public let runID: String
        public let serviceIdentitySHA256: String
        public let seedReceiptSHA256: String
        public let schemaSHA256: String
        public let notBefore: Date
        public let expiresAt: Date
        public let privateControl: PrivateProfileProbePlan
        public struct Target: Sendable, Equatable, Codable {
            public let recordType: String
            public let existingRecordName: String
            public let newRecordName: String
        }
        public var schemaMarker: Int {
            SHA256.hash(data: Data(runID.utf8)).prefix(6).reduce(0) { ($0 << 8) | Int($1) } + 3
        }
        public var targets: [Target] {
            Self.recordTypes.map { type in
                let prefix = "echoes-acl-v1." + runID + "." + type
                return Target(
                    recordType: type, existingRecordName: prefix + ".existing", newRecordName: prefix + ".new"
                )
            }
        }
        public init(data: Data, bundleIdentifier: String?, now: Date = Date()) throws {
            struct Payload: Decodable {
                let version: Int, container: String, environment: String, runID: String
                let serviceIdentitySHA256: String, seedReceiptSHA256: String, schemaSHA256: String
                let privateAccountIDs: [String], notBefore: Int64, expiresAt: Int64
            }
            do {
                guard data.count <= 4096, bundleIdentifier == "mpvEcho.Echo",
                    let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                    Set(object.keys) == [
                        "version", "container", "environment", "runID", "serviceIdentitySHA256",
                        "seedReceiptSHA256", "schemaSHA256", "privateAccountIDs", "notBefore", "expiresAt",
                    ]
                else { throw GatewayFailure.configuration }
                let value = try JSONDecoder().decode(Payload.self, from: data)
                guard value.version == 1, value.container == "iCloud.mpvEcho.Echo",
                    value.environment == "development",
                    gatewayUUID(value.runID),
                    [value.serviceIdentitySHA256, value.seedReceiptSHA256, value.schemaSHA256].allSatisfy({
                        $0.utf8.count == 64
                            && $0.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
                    })
                else { throw GatewayFailure.configuration }
                let control = try JSONSerialization.data(withJSONObject: [
                    "version": 1, "container": value.container, "environment": value.environment,
                    "runID": value.runID,
                    "accountIDs": value.privateAccountIDs, "notBefore": value.notBefore,
                    "expiresAt": value.expiresAt,
                ])
                privateControl = try PrivateProfileProbePlan(
                    data: control, bundleIdentifier: bundleIdentifier, now: now)
                runID = value.runID
                serviceIdentitySHA256 = value.serviceIdentitySHA256
                seedReceiptSHA256 = value.seedReceiptSHA256
                schemaSHA256 = value.schemaSHA256
                notBefore = privateControl.notBefore
                expiresAt = privateControl.expiresAt
            } catch { throw GatewayFailure.configuration }
        }
        public func isActive(at date: Date = Date()) -> Bool { privateControl.isActive(at: date) }
    }

    public enum CloudKitACLProbeOperation: String, Codable, CaseIterable, Sendable {
        case read, create, update, delete
    }
    public enum CloudKitACLProbeOutcome: Equatable, Sendable {
        case permissionDenied, unexpectedlyAllowed
        case inconclusive(code: Int?)
        public static func classify(_ error: any Error, recordID: CKRecord.ID) -> Self {
            guard let error = error as? CKError else { return .inconclusive(code: nil) }
            if error.code == .permissionFailure { return .permissionDenied }
            if error.code == .partialFailure, let errors = error.partialErrorsByItemID, errors.count == 1,
                let nested = errors[recordID] as? CKError, nested.code == .permissionFailure
            {
                return .permissionDenied
            }
            return .inconclusive(code: error.code.rawValue)
        }
    }
    @MainActor public protocol CloudKitACLProbeTransport {
        func perform(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> CloudKitACLProbeOutcome
    }

    /// Positive native/private control is required before counting any public denial.
    /// The application provides the persistent one-shot claim through that private SDK control.
    @MainActor public final class CloudKitACLProbeExecutor {
        public struct Entry: Codable, Sendable {
            public let recordType: String
            public let operation: CloudKitACLProbeOperation
            public let permissionDenied: Bool
            public let unexpectedlyAllowed: Bool
            public let inconclusiveCode: Int?
        }
        public struct Report: Codable, Sendable {
            public let runID: String
            public let seedReceiptSHA256: String
            public let schemaSHA256: String
            public var positiveControlPassed = false
            public var operations: [Entry] = []
            public var failure: String?
            public var completed = false
        }
        private var attempted = false
        public init() {}
        public func run(
            plan: CloudKitACLProbePlan, transport: any CloudKitACLProbeTransport,
            now: @escaping @MainActor () -> Date = { Date() },
            authorize: @escaping @MainActor () async throws -> Void,
            positiveControl: @escaping @MainActor () async -> Bool
        ) async -> Report {
            var result = Report(
                runID: plan.runID, seedReceiptSHA256: plan.seedReceiptSHA256, schemaSHA256: plan.schemaSHA256)
            guard !attempted else {
                result.failure = "replayed"
                return result
            }
            attempted = true
            func check() async throws {
                guard plan.isActive(at: now()), !Task.isCancelled else { throw GatewayFailure.configuration }
                try await authorize()
                guard plan.isActive(at: now()), !Task.isCancelled else { throw GatewayFailure.configuration }
            }
            do {
                try await check()
                guard await positiveControl() else {
                    result.failure = "private-control"
                    return result
                }
                try await check()
                result.positiveControlPassed = true
                for target in plan.targets {
                    for operation in CloudKitACLProbeOperation.allCases {
                        try await check()
                        let outcome = await transport.perform(operation, target: target)
                        try await check()
                        let denied = outcome == .permissionDenied
                        let allowed = outcome == .unexpectedlyAllowed
                        let code: Int?
                        if case .inconclusive(let value) = outcome { code = value } else { code = nil }
                        result.operations.append(
                            .init(
                                recordType: target.recordType, operation: operation,
                                permissionDenied: denied, unexpectedlyAllowed: allowed, inconclusiveCode: code
                            ))
                        guard denied else {
                            result.failure = allowed ? "public-access-allowed" : "inconclusive"
                            return result
                        }
                    }
                }
                result.completed = result.operations.count == CloudKitACLProbePlan.recordTypes.count * 4
            } catch { result.failure = "scope-or-lifecycle-changed" }
            return result
        }
    }
#endif
