#if DEBUG
    import CloudKit
    import Foundation
    import Testing
    @testable import EchoesCloudKit

    private let observationNow = Date(timeIntervalSince1970: 1_800_000_000)
    private let observationIdentity = String(repeating: "d", count: 64)
    private func observationPayload() -> [String: Any] {
        [
            "version": 2, "participant": "A", "expectedAccountSHA256": observationIdentity,
            "container": "iCloud.mpvEcho.Echo", "environment": "development",
            "runID": "91000000-0000-4000-8000-000000000001",
            "privateAccountIDs": [
                "91000000-0000-4000-8000-000000000002", "91000000-0000-4000-8000-000000000003",
            ],
            "serviceIdentitySHA256": String(repeating: "a", count: 64),
            "seedReceiptSHA256": String(repeating: "b", count: 64),
            "schemaSHA256": String(repeating: "c", count: 64),
            "notBefore": 1_800_000_000, "expiresAt": 1_800_001_800,
        ]
    }
    private func observationPlan(_ changes: [String: Any] = [:]) throws -> CloudKitACLObservationPlan {
        try .init(
            data: JSONSerialization.data(withJSONObject: observationPayload().merging(changes) { _, n in n }),
            bundleIdentifier: "mpvEcho.Echo", now: observationNow)
    }
    @MainActor private final class ObservationTransport: CloudKitACLObservationTransport {
        var calls = 0
        var after: (@MainActor () -> Void)?
        var forced: CloudKitACLObservationOutcome?
        func observe(_ operation: CloudKitACLProbeOperation, target: CloudKitACLProbePlan.Target) async
            -> CloudKitACLObservationOutcome
        {
            calls += 1
            after?()
            if let forced { return forced }
            if operation == .delete {
                let id = CKRecord.ID(recordName: target.existingRecordName)
                return .deletionResult([id: .success(())], recordID: id)
            }
            return .classify(
                CKError(operation == .create ? .permissionFailure : .unknownItem),
                recordID: .init(recordName: target.existingRecordName))
        }
    }
    @Test func observationPlanPinsOrdinaryIdentityAndRetainsAllBoundedInventoryGuards() throws {
        let plan = try observationPlan()
        #expect(plan.participant == "A" && plan.inventory.targets.count == 12)
        for change: [String: Any] in [
            ["version": 1], ["version": 2.1], ["version": true], ["participant": "C"],
            ["expectedAccountSHA256": String(repeating: "a", count: 64)],
            ["expectedAccountSHA256": "bad"], ["environment": "production"],
            ["expiresAt": 1_800_001_801], ["arbitraryNames": []],
        ] {
            #expect(throws: GatewayFailure.configuration) { try observationPlan(change) }
        }
        for key in observationPayload().keys {
            var value = observationPayload()
            value.removeValue(forKey: key)
            #expect(throws: GatewayFailure.configuration) {
                try CloudKitACLObservationPlan(
                    data: JSONSerialization.data(withJSONObject: value),
                    bundleIdentifier: "mpvEcho.Echo", now: observationNow)
            }
        }
    }
    @Test func observationPreservesUnknownItemWithoutReclassifyingItAsPermissionDenial() {
        let id = CKRecord.ID(recordName: "own-synthetic")
        let hidden = CloudKitACLObservationOutcome.classify(CKError(.unknownItem), recordID: id)
        #expect(hidden.disposition == .notDisclosed && hidden.rootCode == 11 && hidden.itemCode == nil)
        #expect(hidden.permitsObservation(of: .read) && hidden.permitsObservation(of: .update))
        #expect(hidden.permitsObservation(of: .delete) && !hidden.permitsObservation(of: .create))
        #expect(
            CloudKitACLProbeOutcome.classify(CKError(.unknownItem), recordID: id) == .inconclusive(code: 11))
        let partial = CKError(
            .partialFailure, userInfo: [CKPartialErrorsByItemIDKey: [id: CKError(.unknownItem)]])
        let nested = CloudKitACLObservationOutcome.classify(partial, recordID: id)
        #expect(nested.disposition == .notDisclosed && nested.rootCode == 2 && nested.itemCode == 11)
        for error in [
            CKError(.networkFailure), CKError(.notAuthenticated), CKError(.missingEntitlement),
            CKError(
                .partialFailure,
                userInfo: [
                    CKPartialErrorsByItemIDKey: [CKRecord.ID(recordName: "other"): CKError(.unknownItem)]
                ]),
            CKError(
                .partialFailure,
                userInfo: [
                    CKPartialErrorsByItemIDKey: [
                        id: CKError(.unknownItem), CKRecord.ID(recordName: "other"): CKError(.unknownItem),
                    ]
                ]),
        ] {
            #expect(CloudKitACLObservationOutcome.classify(error, recordID: id).disposition == .inconclusive)
        }
    }
    @Test func observationDeleteAcknowledgementPreservesExactPerRecordErrorsAndNeverAcceptsOtherOperations() {
        let id = CKRecord.ID(recordName: "own-synthetic")
        let acknowledged = CloudKitACLObservationOutcome.deletionResult([id: .success(())], recordID: id)
        #expect(acknowledged.disposition == .deleteAcknowledged)
        #expect(acknowledged.permitsObservation(of: .delete))
        for operation in [CloudKitACLProbeOperation.read, .create, .update] {
            #expect(!acknowledged.permitsObservation(of: operation))
        }
        let denied = CloudKitACLObservationOutcome.deletionResult(
            [id: .failure(CKError(.permissionFailure))], recordID: id)
        #expect(denied.disposition == .permissionDenied && denied.rootCode == 10)
        #expect(CloudKitACLObservationOutcome.deletionResult([:], recordID: id).disposition == .inconclusive)
        let other = CKRecord.ID(recordName: "other")
        #expect(
            CloudKitACLObservationOutcome.deletionResult([other: .success(())], recordID: id).disposition
                == .inconclusive)
        #expect(
            CloudKitACLObservationOutcome.deletionResult(
                [id: .success(()), other: .success(())], recordID: id
            ).disposition == .inconclusive)
    }
    @MainActor @Test func observationRequiresBothControlsAndProducesObservationsWithoutAcceptance()
        async throws
    {
        let transport = ObservationTransport()
        let result = await CloudKitACLObservationExecutor().run(
            plan: try observationPlan(), identitySHA256: observationIdentity, transport: transport,
            now: { observationNow }, authorize: {}, publicControl: { true }, privateControl: { true })
        #expect(
            result.observationsCompleted && result.ownPublicSystemControlPassed && result.privateControlPassed
        )
        #expect(result.operations.count == 48 && transport.calls == 48 && result.failure == nil)
        #expect(result.operations.filter { $0.outcome.disposition == .notDisclosed }.count == 24)
        let value = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(result)) as? [String: Any])
        #expect(
            value["version"] as? Int == 2 && value["isolationAccepted"] == nil && value["completed"] == nil)
    }
    @MainActor @Test func observationNeverStartsPublicOperationsWithWrongIdentityOrMissingControl()
        async throws
    {
        for fault in ["identity", "public", "private", "authorization"] {
            let transport = ObservationTransport()
            let result = await CloudKitACLObservationExecutor().run(
                plan: try observationPlan(),
                identitySHA256: fault == "identity" ? String(repeating: "e", count: 64) : observationIdentity,
                transport: transport, now: { observationNow },
                authorize: { if fault == "authorization" { throw GatewayFailure.accountMismatch } },
                publicControl: { fault != "public" }, privateControl: { fault != "private" })
            #expect(!result.observationsCompleted && result.operations.isEmpty && transport.calls == 0)
        }
    }
    @MainActor @Test func observationStopsOnAllowedAccessOrUnrelatedFailureAndRequiresExplicitCreateDenial()
        async throws
    {
        for outcome in [
            CloudKitACLObservationOutcome.unexpectedlyAllowed,
            .classify(CKError(.networkFailure), recordID: .init(recordName: "x")),
            .classify(CKError(.unknownItem), recordID: .init(recordName: "x")),
        ] {
            let transport = ObservationTransport()
            transport.forced = outcome
            let result = await CloudKitACLObservationExecutor().run(
                plan: try observationPlan(), identitySHA256: observationIdentity, transport: transport,
                now: { observationNow }, authorize: {}, publicControl: { true }, privateControl: { true })
            #expect(!result.observationsCompleted && result.failure != nil)
            #expect(transport.calls == (outcome.disposition == .notDisclosed ? 2 : 1))
        }
    }
    @MainActor @Test func observationRejectsReplayAndDiscardsResponsesAfterScopeChanges() async throws {
        for expire in [false, true] {
            let plan = try observationPlan()
            let executor = CloudKitACLObservationExecutor()
            let transport = ObservationTransport()
            var changed = false
            transport.after = { changed = true }
            let result = await executor.run(
                plan: plan, identitySHA256: observationIdentity, transport: transport,
                now: { changed && expire ? plan.inventory.expiresAt : observationNow },
                authorize: { if changed && !expire { throw GatewayFailure.accountMismatch } },
                publicControl: { true }, privateControl: { true })
            #expect(!result.observationsCompleted && result.operations.isEmpty && transport.calls == 1)
            let second = await executor.run(
                plan: plan, identitySHA256: observationIdentity, transport: transport,
                now: { observationNow }, authorize: {}, publicControl: { true }, privateControl: { true })
            #expect(second.failure == "replayed" && transport.calls == 1)
        }
    }
#endif
