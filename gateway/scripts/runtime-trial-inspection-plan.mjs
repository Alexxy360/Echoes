import { publicUUID, plain } from "../src/public-record-schema.mjs";
import { checkpointFields } from "../src/public-registry-checkpoint.mjs";

export const runtimeTrialID = "373e6e88-9751-4cdd-aa50-80d0da85f4a2";
export const runtimeTrialService = "echoes-lifecycle-development";
export const runtimeTrialCheckpoint = "community-registry-checkpoint-trial-v1-" + runtimeTrialID;
const uuid = value => typeof value === "string" && publicUUID.test(value);

/** Pure, read-only SQL preparation. The operator must separately verify the actual namespace/object.
 * Never reads tokens, ciphertext, status capabilities, subject hashes or private profile fields.
 */
export function runtimeTrialInspectionPlan(input) {
  if (!plain(input) || Object.keys(input).sort().join() !== "accountID,namespaceID,objectID" ||
      !uuid(input.accountID) || typeof input.namespaceID !== "string" || !/^[a-f0-9]{32}$/.test(input.namespaceID) ||
      typeof input.objectID !== "string" || !/^[a-f0-9]{64}$/.test(input.objectID)) throw new Error("Exact runtime trial inventory required.");
  const a = input.accountID;
  return Object.freeze({ service: runtimeTrialService, trialID: runtimeTrialID, ...input,
    objectName: "echoes-auth-authority-development-v1", checkpointName: runtimeTrialCheckpoint,
    executed: false, networkRequests: 0, automaticAcceptance: false,
    reads: {
      bootstrap: `SELECT registry_id,initial_anchor,confirmed_value IS NOT NULL AS confirmed,pending_value IS NOT NULL AS pending,
        (SELECT count(*) FROM public_records_v1) AS registered_records,
        (SELECT count(*) FROM auth_accounts_v1) AS accounts FROM public_registry_checkpoint_v1 WHERE singleton=1 LIMIT 1;`,
      account: `SELECT account_id,generation,disabled FROM auth_accounts_v1 WHERE account_id='${a}' LIMIT 1;`,
      apple: `SELECT verified_at,revision,reauth_required,check_lease_id IS NOT NULL AS leased FROM auth_apple_state_v1 WHERE account_id='${a}' LIMIT 1;`,
      grants: `SELECT generation,expires_at,proof_sequence,lease_id IS NOT NULL AS leased FROM auth_renewal_grants_v1 WHERE account_id='${a}' LIMIT 2;`,
      content: `SELECT count(*) AS registered_records FROM public_records_v1 WHERE account_id='${a}';`,
      deletion: `SELECT deletion_id,created_at,settle_after,public_status,private_ack,apple_status,local_status,tokens_processed,completed_at
        FROM auth_account_deletions_v1 WHERE account_id='${a}' ORDER BY created_at LIMIT 2;`,
      remaining: `SELECT (SELECT count(*) FROM auth_accounts_v1 WHERE account_id='${a}') AS accounts,
        (SELECT count(*) FROM auth_sessions_v1 WHERE account_id='${a}') AS sessions,
        (SELECT count(*) FROM auth_renewal_grants_v1 WHERE account_id='${a}') AS grants,
        (SELECT count(*) FROM auth_refresh_credentials_v1 WHERE account_id='${a}') AS credentials,
        (SELECT count(*) FROM auth_apple_state_v1 WHERE account_id='${a}') AS apple_states;`,
    },
  });
}

/** Prepare one create-only body from the NEW hosted registry's observed empty metadata.
 * Does not sign, dispatch, create a local/remote checkpoint, or permit replacing an existing record.
 */
export function runtimeTrialBootstrapBody(row) {
  if (!plain(row) || Object.keys(row).sort().join() !== "accounts,confirmed,initial_anchor,pending,registered_records,registry_id" ||
      !uuid(row.registry_id) || !uuid(row.initial_anchor) || row.confirmed !== 0 || row.pending !== 0 ||
      row.accounts !== 0 || row.registered_records !== 0) throw new Error("Fresh empty hosted registry required.");
  const value = { schemaVersion: 1, registryID: row.registry_id, anchorID: row.initial_anchor,
    parentAnchorID: "", registeredCount: 0 };
  return { atomic: false, operations: [{ operationType: "create", record: {
    recordName: runtimeTrialCheckpoint, recordType: "EchoesRegistryCheckpointV1", fields: checkpointFields(value),
  } }] };
}
