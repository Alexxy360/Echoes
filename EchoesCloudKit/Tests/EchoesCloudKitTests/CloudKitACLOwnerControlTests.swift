#if DEBUG
    import CloudKit
    import CryptoKit
    import Foundation
    import Testing
    @testable import EchoesCloudKit

    private let ownerNow = Date(timeIntervalSince1970: 1_800_000_000)
    private func ownerInput() throws -> [String: Any] {
        let url = try #require(
            Bundle.module.url(
                forResource: "acl-owner-control-synthetic-input", withExtension: "json",
                subdirectory: "Fixtures"))
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(object["synthetic"] as? Bool == true)
        return try #require(object["input"] as? [String: Any])
    }
    private func ownerPlan(_ input: [String: Any]? = nil, now: Date = ownerNow) throws
        -> CloudKitACLOwnerControlPlan
    {
        try CloudKitACLOwnerControlPlan(
            data: JSONSerialization.data(withJSONObject: input ?? ownerInput()),
            bundleIdentifier: "mpvEcho.Echo", now: now)
    }
    private func ownerHash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private func ownerReboundInput(_ change: (inout [String: Any]) -> Void) throws -> [String: Any] {
        var input = try ownerInput()
        let canonicalReceipt = try #require(input["canonicalSeedReceipt"] as? String)
        var receipt = try #require(
            JSONSerialization.jsonObject(
                with: Data(canonicalReceipt.utf8)) as? [String: Any])
        change(&receipt)
        let canonical = String(
            decoding: try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]),
            as: UTF8.self)
        input["canonicalSeedReceipt"] = canonical
        var acl = try #require(input["aclPlan"] as? [String: Any])
        acl["seedReceiptSHA256"] = ownerHash(canonical)
        input["aclPlan"] = acl
        return input
    }
    @MainActor private final class OwnerModel: CloudKitACLOwnerControlTransport {
        var containerIdentifier = "iCloud.mpvEcho.Echo"
        var databaseScope: CKDatabase.Scope = .public
        let plan: CloudKitACLOwnerControlPlan
        var calls: [CloudKitACLProbePlan.Target] = []
        var transform: ((CloudKitACLOwnerControlRecord) -> CloudKitACLOwnerControlRecord)?
        var after: (() -> Void)?
        var failure: CKError?
        init(_ plan: CloudKitACLOwnerControlPlan) { self.plan = plan }
        func read(_ target: CloudKitACLProbePlan.Target) async throws -> CloudKitACLOwnerControlRecord {
            let index = calls.count
            calls.append(target)
            after?()
            if let failure { throw failure }
            let record = CloudKitACLOwnerControlRecord(
                recordID: CKRecord.ID(recordName: target.existingRecordName), recordType: target.recordType,
                changeTag: plan.changeTags[index], schemaVersion: Int64(plan.acl.schemaMarker),
                onlySchemaVersionField: true)
            return transform?(record) ?? record
        }
    }
    @Test func aclOwnerPlanMatchesTheServerFixtureAndContainsOnlyExistingSeeds() throws {
        let plan = try ownerPlan()
        #expect(plan.acl.targets.count == 12 && plan.changeTags.count == 12)
        #expect(plan.acl.runID == "92000000-0000-4000-8000-000000000001")
        #expect(plan.changeTags == (0..<12).map { "synthetic-tag-\($0)" })
        #expect(plan.acl.expiresAt == ownerNow.addingTimeInterval(1800))
    }
    @Test func aclOwnerPlanRejectsMissingExtraFieldsWrongPurposeAndWrongBundle() throws {
        let input = try ownerInput()
        for key in input.keys {
            var changed = input
            changed.removeValue(forKey: key)
            #expect(throws: GatewayFailure.configuration) { try ownerPlan(changed) }
        }
        for change in [["extra": true], ["purpose": "ordinary-acl"], ["version": 2]] as [[String: Any]] {
            #expect(throws: GatewayFailure.configuration) {
                try ownerPlan(input.merging(change) { _, value in value })
            }
        }
        #expect(throws: GatewayFailure.configuration) {
            try CloudKitACLOwnerControlPlan(
                data: JSONSerialization.data(withJSONObject: input), bundleIdentifier: "other", now: ownerNow)
        }
    }
    @Test func aclOwnerPlanRejectsChangedReceiptEvenWhenParsedObjectsLookEqual() throws {
        var changed = try ownerInput()
        changed["canonicalSeedReceipt"] = " " + (changed["canonicalSeedReceipt"] as? String ?? "")
        #expect(throws: GatewayFailure.configuration) { try ownerPlan(changed) }
        #expect(throws: GatewayFailure.configuration) {
            try CloudKitACLOwnerControlPlan(
                data: Data(repeating: 32, count: 16385), bundleIdentifier: "mpvEcho.Echo", now: ownerNow)
        }
    }
    @Test func aclOwnerPlanDoesNotAcceptRehashedForeignNamesTypesFieldsOrTags() throws {
        for kind in ["name", "type", "extra", "tag", "order"] {
            let changed = try ownerReboundInput { receipt in
                var seeds = receipt["seeds"] as! [[String: Any]]
                switch kind {
                case "name": seeds[0]["recordName"] = "foreign"
                case "type": seeds[0]["recordType"] = "Users"
                case "extra": seeds[0]["private"] = "never-read"
                case "tag": seeds[0]["recordChangeTag"] = "line\nbreak"
                default: seeds.reverse()
                }
                receipt["seeds"] = seeds
            }
            #expect(throws: GatewayFailure.configuration) { try ownerPlan(changed) }
        }
    }
    @Test func aclOwnerPlanRejectsRehashedReceiptWindowAndMetadataChanges() throws {
        for kind in ["window", "schema", "run", "version", "key", "hash"] {
            let changed = try ownerReboundInput { receipt in
                switch kind {
                case "window":
                    var w = receipt["window"] as! [String: Any]
                    w["mode"] = "cleanup"
                    receipt["window"] = w
                case "schema": receipt["schemaSHA256"] = String(repeating: "f", count: 64)
                case "run": receipt["runID"] = UUID().uuidString.lowercased()
                case "version": receipt["schemaVersion"] = 2
                case "key": receipt["keyID"] = "unsafe/key"
                default: receipt["permitSHA256"] = "bad"
                }
            }
            #expect(throws: GatewayFailure.configuration) { try ownerPlan(changed) }
        }
        #expect(throws: GatewayFailure.configuration) { try ownerPlan(now: ownerNow.addingTimeInterval(-1)) }
        #expect(throws: GatewayFailure.configuration) {
            try ownerPlan(now: ownerNow.addingTimeInterval(1800))
        }
    }
    @Test func aclOwnerNativeRecordExtractionRejectsBooleanFractionAndAdditionalFields() {
        let record = CKRecord(recordType: "EchoesAccessProbeV1")
        record["schemaVersion"] = NSNumber(value: true)
        #expect(CloudKitACLOwnerControlRecord(record: record).schemaVersion == nil)
        record["schemaVersion"] = NSNumber(value: 1.5)
        #expect(CloudKitACLOwnerControlRecord(record: record).schemaVersion == nil)
        record["schemaVersion"] = NSNumber(value: Int64(42))
        #expect(CloudKitACLOwnerControlRecord(record: record).schemaVersion == 42)
        #expect(CloudKitACLOwnerControlRecord(record: record).onlySchemaVersionField)
        record["private"] = "never-export"
        #expect(!CloudKitACLOwnerControlRecord(record: record).onlySchemaVersionField)
    }
    @MainActor @Test func aclOwnerExecutorNeedsExactOwnerAndScopeBeforeClaimOrAnyRead() async throws {
        for kind in ["owner", "container", "database"] {
            let plan = try ownerPlan()
            let model = OwnerModel(plan)
            var claims = 0
            if kind == "container" { model.containerIdentifier = "iCloud.other" }
            if kind == "database" { model.databaseScope = .private }
            let result = await CloudKitACLOwnerControlExecutor().run(
                plan: plan, transport: model, now: { ownerNow }, claim: { claims += 1 },
                authorizeOwner: {
                    kind == "owner" ? String(repeating: "b", count: 64) : plan.acl.serviceIdentitySHA256
                })
            #expect(!result.completed && !result.ownerMatched && claims == 0 && model.calls.isEmpty)
        }
    }
    @MainActor @Test func aclOwnerExecutorReadsOnlyTwelveExactSeedsAndExportsNoRawIdentifiers() async throws {
        let plan = try ownerPlan()
        let model = OwnerModel(plan)
        var claims = 0
        let result = await CloudKitACLOwnerControlExecutor().run(
            plan: plan, transport: model, now: { ownerNow }, claim: { claims += 1 },
            authorizeOwner: { plan.acl.serviceIdentitySHA256 })
        #expect(
            result.completed && result.ownerMatched && result.records.count == 12 && result.failure == nil)
        #expect(claims == 1 && model.calls == plan.acl.targets)
        for (index, row) in result.records.enumerated() {
            #expect(row.recordNameSHA256 == ownerHash(plan.acl.targets[index].existingRecordName))
            #expect(row.recordChangeTagSHA256 == ownerHash(plan.changeTags[index]))
        }
        let text = String(decoding: try JSONEncoder().encode(result), as: UTF8.self)
        #expect(
            !text.contains("echoes-acl-v1.") && !text.contains("synthetic-tag-")
                && !text.contains("accountID"))
        #expect(result.completedAt == 1_800_000_000_000)
    }
    @MainActor @Test func aclOwnerExecutorDoesNotRetryFailedReadOrReuseTheSameInstance() async throws {
        let plan = try ownerPlan()
        let model = OwnerModel(plan)
        model.failure = CKError(.unknownItem)
        let executor = CloudKitACLOwnerControlExecutor()
        let result = await executor.run(
            plan: plan, transport: model, now: { ownerNow }, claim: {},
            authorizeOwner: { plan.acl.serviceIdentitySHA256 })
        #expect(
            !result.completed && result.failure == "read" && result.cloudKitCode == 11
                && model.calls.count == 1)
        let replay = await executor.run(
            plan: plan, transport: model, now: { ownerNow }, claim: {},
            authorizeOwner: { plan.acl.serviceIdentitySHA256 })
        #expect(replay.failure == "replayed" && model.calls.count == 1)
    }
    @MainActor @Test func aclOwnerExecutorCannotReadAfterDurableClaimFailure() async throws {
        let plan = try ownerPlan()
        let model = OwnerModel(plan)
        let result = await CloudKitACLOwnerControlExecutor().run(
            plan: plan, transport: model, now: { ownerNow },
            claim: { throw PrivateProfileProbeClaimFailure.replayed },
            authorizeOwner: { plan.acl.serviceIdentitySHA256 })
        #expect(!result.completed && result.failure == "claim" && model.calls.isEmpty)
    }
    @MainActor @Test func aclOwnerExecutorRejectsLateResponsesAndIdentityChanges() async throws {
        for kind in ["expiry", "identity", "scope"] {
            let plan = try ownerPlan()
            let model = OwnerModel(plan)
            var clock = ownerNow
            var owner = plan.acl.serviceIdentitySHA256
            model.after = {
                if kind == "expiry" { clock = plan.acl.expiresAt }
                if kind == "identity" { owner = String(repeating: "b", count: 64) }
                if kind == "scope" { model.databaseScope = .private }
            }
            let result = await CloudKitACLOwnerControlExecutor().run(
                plan: plan, transport: model, now: { clock }, claim: {}, authorizeOwner: { owner })
            #expect(
                !result.completed && result.failure == "scope" && result.records.isEmpty
                    && model.calls.count == 1)
        }
    }
    @MainActor @Test func aclOwnerExecutorRejectsWrongRecordZoneTypeMarkerTagOrFields() async throws {
        for kind in ["id", "zone", "type", "marker", "tag", "fields"] {
            let plan = try ownerPlan()
            let model = OwnerModel(plan)
            model.transform = { row in
                CloudKitACLOwnerControlRecord(
                    recordID: kind == "id"
                        ? CKRecord.ID(recordName: "foreign")
                        : kind == "zone"
                            ? CKRecord.ID(
                                recordName: row.recordID.recordName,
                                zoneID: CKRecordZone.ID(
                                    zoneName: "other", ownerName: CKCurrentUserDefaultName)) : row.recordID,
                    recordType: kind == "type" ? "Users" : row.recordType,
                    changeTag: kind == "tag" ? "other" : row.changeTag,
                    schemaVersion: kind == "marker" ? 1 : row.schemaVersion,
                    onlySchemaVersionField: kind != "fields")
            }
            let result = await CloudKitACLOwnerControlExecutor().run(
                plan: plan, transport: model, now: { ownerNow }, claim: {},
                authorizeOwner: { plan.acl.serviceIdentitySHA256 })
            #expect(
                !result.completed && result.failure == "record" && result.records.isEmpty
                    && model.calls.count == 1)
        }
    }
#endif
