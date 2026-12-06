#if DEBUG
    import CloudKit
    import Foundation
    import Testing

    @testable import EchoesCloudKit

    private let aclNow = Date(timeIntervalSince1970: 1_800_000_000)
    private func aclPayload() -> [String: Any] {
        [
            "version": 1, "container": "iCloud.mpvEcho.Echo", "environment": "development",
            "runID": "91000000-0000-4000-8000-000000000001",
            "privateAccountIDs": [
                "91000000-0000-4000-8000-000000000002", "91000000-0000-4000-8000-000000000003",
            ],
            "serviceIdentitySHA256": String(repeating: "a", count: 64),
            "seedReceiptSHA256": String(repeating: "b", count: 64),
            "schemaSHA256": String(repeating: "c", count: 64), "notBefore": 1_800_000_000,
            "expiresAt": 1_800_001_800,
        ]
    }
    private func aclPlan(_ changes: [String: Any] = [:]) throws -> CloudKitACLProbePlan {
        let payload = aclPayload().merging(changes) { _, new in new }
        return try CloudKitACLProbePlan(
            data: JSONSerialization.data(withJSONObject: payload), bundleIdentifier: "mpvEcho.Echo",
            now: aclNow)
    }
    @MainActor private final class ACLProbeModel: CloudKitACLProbeTransport {
        var calls: [(CloudKitACLProbeOperation, CloudKitACLProbePlan.Target)] = []
        var outcome: CloudKitACLProbeOutcome = .permissionDenied
        var after: (@MainActor () -> Void)?
        func perform(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> CloudKitACLProbeOutcome
        {
            calls.append((operation, target))
            after?()
            return outcome
        }
    }
    @Test func aclPlanRequiresTrustedClosedDevelopmentConfiguration() throws {
        let base = try aclPlan()
        #expect(base.targets.count == 12)
        #expect(Set(base.targets.map(\.existingRecordName)).count == 12)
        #expect(
            Set(base.targets.map(\.newRecordName)).isDisjoint(
                with: Set(base.targets.map(\.existingRecordName))))
        #expect(
            base.targets.allSatisfy { $0.existingRecordName.hasPrefix("echoes-acl-v1." + base.runID + ".") })
        let payload = try JSONSerialization.data(withJSONObject: aclPayload())
        #expect(throws: GatewayFailure.configuration) {
            try CloudKitACLProbePlan(data: payload, bundleIdentifier: "other", now: aclNow)
        }
        #expect(throws: GatewayFailure.configuration) { try aclPlan(["records": []]) }
        for value in ["production", "Development", "../development", ""] {
            #expect(throws: GatewayFailure.configuration) { try aclPlan(["environment": value]) }
        }
        #expect(throws: GatewayFailure.configuration) { try aclPlan(["container": "iCloud.other"]) }
        #expect(throws: GatewayFailure.configuration) { try aclPlan(["runID": "../record"]) }
        #expect(throws: GatewayFailure.configuration) {
            try CloudKitACLProbePlan(
                data: Data(repeating: 32, count: 4097), bundleIdentifier: "mpvEcho.Echo", now: aclNow)
        }
    }
    @Test func aclPlanRejectsMissingFieldsUnsafeDigestsNamespacesAndTimes() throws {
        for key in aclPayload().keys {
            var payload = aclPayload()
            payload.removeValue(forKey: key)
            #expect(throws: GatewayFailure.configuration) {
                try CloudKitACLProbePlan(
                    data: JSONSerialization.data(withJSONObject: payload), bundleIdentifier: "mpvEcho.Echo",
                    now: aclNow)
            }
        }
        for key in ["schemaSHA256", "seedReceiptSHA256", "serviceIdentitySHA256"] {
            for value in [
                "", String(repeating: "a", count: 63), String(repeating: "A", count: 64),
                String(repeating: "g", count: 64),
            ] {
                #expect(throws: GatewayFailure.configuration) { try aclPlan([key: value]) }
            }
        }
        for ids in [
            [], ["bad", "bad"],
            ["91000000-0000-4000-8000-000000000001", "91000000-0000-4000-8000-000000000002"],
        ] {
            #expect(throws: GatewayFailure.configuration) { try aclPlan(["privateAccountIDs": ids]) }
        }
        for change in [
            ["notBefore": 1_800_000_001], ["expiresAt": 1_800_000_000], ["expiresAt": 1_800_001_801],
        ] {
            #expect(throws: GatewayFailure.configuration) { try aclPlan(change) }
        }
    }
    @MainActor @Test func aclExecutorRequiresPositivePrivateControlThenExactTwelveTypesAndFourOperations()
        async throws
    {
        let model = ACLProbeModel()
        var checks = 0
        var controls = 0
        let plan = try aclPlan()
        let result = await CloudKitACLProbeExecutor().run(
            plan: plan, transport: model, now: { aclNow }, authorize: { checks += 1 },
            positiveControl: {
                controls += 1
                return true
            })
        #expect(result.completed && result.positiveControlPassed && result.failure == nil)
        #expect(model.calls.count == 48 && result.operations.count == 48)
        #expect(
            result.operations.allSatisfy {
                $0.permissionDenied && !$0.unexpectedlyAllowed && $0.inconclusiveCode == nil
            })
        #expect(checks == 98 && controls == 1)
        for (index, target) in plan.targets.enumerated() {
            let calls = Array(model.calls[(index * 4)..<(index * 4 + 4)])
            #expect(calls.map { $0.0 } == [.read, .create, .update, .delete])
            #expect(calls.allSatisfy { $0.1 == target })
        }
    }
    @MainActor @Test func aclExecutorNeverCountsContainerFailureOrMissingPrivateControlAsPublicDenial()
        async throws
    {
        for failAuthorization in [false, true] {
            let model = ACLProbeModel()
            var controls = 0
            let result = await CloudKitACLProbeExecutor().run(
                plan: try aclPlan(), transport: model, now: { aclNow },
                authorize: { if failAuthorization { throw GatewayFailure.signInRequired } },
                positiveControl: {
                    controls += 1
                    return false
                })
            #expect(!result.completed && !result.positiveControlPassed && result.operations.isEmpty)
            #expect(model.calls.isEmpty && controls == (failAuthorization ? 0 : 1))
        }
    }
    @MainActor @Test func aclExecutorStopsAtFirstAllowedOrAmbiguousOperationWithoutAutomaticRetry()
        async throws
    {
        for outcome in [
            CloudKitACLProbeOutcome.unexpectedlyAllowed, .inconclusive(code: 11), .inconclusive(code: 4),
            .inconclusive(code: nil),
        ] {
            let model = ACLProbeModel()
            model.outcome = outcome
            let result = await CloudKitACLProbeExecutor().run(
                plan: try aclPlan(), transport: model, now: { aclNow }, authorize: {},
                positiveControl: { true })
            #expect(model.calls.count == 1 && result.operations.count == 1 && !result.completed)
            #expect(result.operations.allSatisfy { !$0.permissionDenied })
        }
    }
    @MainActor @Test func aclExecutorRefusesReplayAndExpiredPlanBeforeIO() async throws {
        let executor = CloudKitACLProbeExecutor()
        let model = ACLProbeModel()
        let plan = try aclPlan()
        let first = await executor.run(
            plan: plan, transport: model, now: { plan.expiresAt }, authorize: {}, positiveControl: { true })
        #expect(first.failure != nil && model.calls.isEmpty)
        let second = await executor.run(
            plan: plan, transport: model, now: { aclNow }, authorize: {}, positiveControl: { true })
        #expect(second.failure == "replayed" && model.calls.isEmpty)
    }
    @MainActor @Test func aclExecutorDiscardsAResponseAfterScopeChangeOrExpiry() async throws {
        for expire in [false, true] {
            let model = ACLProbeModel()
            let plan = try aclPlan()
            var changed = false
            model.after = { changed = true }
            let result = await CloudKitACLProbeExecutor().run(
                plan: plan, transport: model, now: { changed && expire ? plan.expiresAt : aclNow },
                authorize: { if changed && !expire { throw GatewayFailure.accountMismatch } },
                positiveControl: { true })
            #expect(!result.completed && result.operations.isEmpty && model.calls.count == 1)
            #expect(result.failure == "scope-or-lifecycle-changed")
        }
    }
    @Test func aclErrorClassificationAcceptsOnlyAnExplicitPermissionFailureForTheExactRecord() {
        let id = CKRecord.ID(recordName: "owned-synthetic")
        let other = CKRecord.ID(recordName: "foreign")
        #expect(
            CloudKitACLProbeOutcome.classify(CKError(.permissionFailure), recordID: id) == .permissionDenied)
        let exact = CKError(
            .partialFailure, userInfo: [CKPartialErrorsByItemIDKey: [id: CKError(.permissionFailure)]])
        #expect(CloudKitACLProbeOutcome.classify(exact, recordID: id) == .permissionDenied)
        for error in [
            CKError(.unknownItem), CKError(.networkFailure), CKError(.missingEntitlement),
            CKError(.notAuthenticated),
            CKError(
                .partialFailure, userInfo: [CKPartialErrorsByItemIDKey: [other: CKError(.permissionFailure)]]),
            CKError(
                .partialFailure,
                userInfo: [
                    CKPartialErrorsByItemIDKey: [
                        id: CKError(.permissionFailure), other: CKError(.networkFailure),
                    ]
                ]),
            CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: [id: CKError(.unknownItem)]]),
        ] {
            #expect(CloudKitACLProbeOutcome.classify(error, recordID: id) != .permissionDenied)
        }
        #expect(CloudKitACLProbeOutcome.classify(GatewayFailure.transport, recordID: id) != .permissionDenied)
    }
    @Test func aclPlanAcceptsServerPreparedSyntheticFixtureAndMatchesItsOwnershipMarker() throws {
        let file = try #require(
            Bundle.module.url(
                forResource: "acl-server-synthetic-plan", withExtension: "json", subdirectory: "Fixtures"))
        let envelope = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        #expect(envelope["synthetic"] as? Bool == true)
        let data = try JSONSerialization.data(withJSONObject: #require(envelope["devicePlan"]))
        let plan = try CloudKitACLProbePlan(data: data, bundleIdentifier: "mpvEcho.Echo", now: aclNow)
        #expect(plan.schemaMarker == (envelope["expectedSchemaMarker"] as? NSNumber)?.intValue)
        #expect(plan.schemaMarker >= 3 && plan.schemaMarker < (1 << 48) + 3)
        #expect(plan.targets.count == 12 && plan.privateControl.accountIDs.count == 2)
        #expect(plan.runID == "91000000-0000-4000-8000-000000000001")
        #expect(plan.expiresAt == aclNow.addingTimeInterval(1800))
    }
#endif
