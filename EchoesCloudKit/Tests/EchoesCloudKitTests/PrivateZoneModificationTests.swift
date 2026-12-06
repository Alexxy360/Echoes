import CloudKit
import Testing

@testable import EchoesCloudKit

@Test @MainActor func privateAtomicModificationPreservesConflictAndAbortedSibling() throws {
    let guardID = CKRecord.ID(recordName: "synthetic-guard")
    let profileID = CKRecord.ID(recordName: "synthetic-profile")
    do {
        _ = try NativePrivateZoneTransport.resolveModificationResults(
            saving: [guardID, profileID], deleting: [],
            saveResults: [
                guardID: .failure(CKError(.batchRequestFailed)),
                profileID: .failure(CKError(.serverRecordChanged)),
            ], deleteResults: [:])
        Issue.record("An unsuccessful atomic mutation must throw")
    } catch let error as CKError {
        #expect(error.code == .partialFailure)
        let failures = try #require(error.partialErrorsByItemID)
        #expect(failures.count == 2)
        #expect((failures[guardID] as? CKError)?.code == .batchRequestFailed)
        #expect((failures[profileID] as? CKError)?.code == .serverRecordChanged)
    }
}

@Test @MainActor func privateAtomicModificationIncludesDeletionFailureWithoutReturningSavedSubset() throws {
    let saved = CKRecord(recordType: "Synthetic", recordID: .init(recordName: "saved"))
    let deleted = CKRecord.ID(recordName: "deleted")
    do {
        _ = try NativePrivateZoneTransport.resolveModificationResults(
            saving: [saved.recordID], deleting: [deleted],
            saveResults: [saved.recordID: .success(saved)],
            deleteResults: [deleted: .failure(CKError(.permissionFailure))])
        Issue.record("A failed deletion must not return a successful subset")
    } catch let error as CKError {
        #expect(error.code == .partialFailure)
        let failures = try #require(error.partialErrorsByItemID)
        #expect(failures.count == 1)
        #expect((failures[deleted] as? CKError)?.code == .permissionFailure)
    }
}

@Test @MainActor func privateAtomicModificationRequiresCompleteResults() throws {
    let expected = CKRecord.ID(recordName: "missing")
    #expect(throws: CloudKitFailure.partialFailure) {
        try NativePrivateZoneTransport.resolveModificationResults(
            saving: [expected], deleting: [], saveResults: [:], deleteResults: [:])
    }
}

@Test @MainActor func privateAtomicModificationReturnsOnlyCompleteSuccess() throws {
    let saved = CKRecord(recordType: "Synthetic", recordID: .init(recordName: "saved"))
    let deleted = CKRecord.ID(recordName: "deleted")
    let result = try NativePrivateZoneTransport.resolveModificationResults(
        saving: [saved.recordID], deleting: [deleted],
        saveResults: [saved.recordID: .success(saved)], deleteResults: [deleted: .success(())])
    #expect(result.count == 1)
    #expect(result[saved.recordID] === saved)
}
