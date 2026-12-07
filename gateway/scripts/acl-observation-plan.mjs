import { digest, plain, validTag } from "../src/public-record-schema.mjs";
import { aclDevicePlan, aclRecordTypes, aclTargets, aclSchemaMarker, aclSeedReceiptHash, exact, isHash, deny, verifyACLPlan, verifyACLSeedReceipt } from "./acl-development-plan.mjs";

/** Local diagnostic protocol. A native NOT_FOUND is an observation, never an explicit denial. */
export function aclObservationDevicePlan(prepared, receipt, serviceIdentitySHA256, participant, expectedAccountSHA256) {
  if (!["A", "B"].includes(participant) || !isHash(expectedAccountSHA256) || expectedAccountSHA256 === serviceIdentitySHA256) deny("ACL_OBSERVATION_PLAN");
  return { ...aclDevicePlan(prepared, receipt, serviceIdentitySHA256), version: 2, participant, expectedAccountSHA256 };
}
function verifiedEnvelope(envelope, prepared, receipt, serviceIdentitySHA256) {
  if (!exact(envelope, ["devicePlan", "nativeReport"])) deny("ACL_OBSERVATION_REPORT");
  const { devicePlan: device, nativeReport: report } = envelope;
  if (!plain(device)) deny("ACL_OBSERVATION_PLAN");
  const expected = aclObservationDevicePlan(prepared, receipt, serviceIdentitySHA256, device.participant, device.expectedAccountSHA256);
  if (!exact(device, Object.keys(expected)) || Object.entries(expected).some(([k, v]) => JSON.stringify(device[k]) !== JSON.stringify(v))) deny("ACL_OBSERVATION_PLAN");
  const required = ["version", "runID", "participant", "accountIdentitySHA256", "seedReceiptSHA256", "schemaSHA256", "ownPublicSystemControlPassed", "privateControlPassed", "operations", "observationsCompleted"];
  if (!plain(report) || required.some(k => !Object.hasOwn(report, k)) || Object.keys(report).some(k => ![...required, "failure"].includes(k)) ||
      report.version !== 2 || report.runID !== device.runID || report.participant !== device.participant ||
      report.accountIdentitySHA256 !== device.expectedAccountSHA256 || report.seedReceiptSHA256 !== device.seedReceiptSHA256 || report.schemaSHA256 !== device.schemaSHA256 ||
      typeof report.ownPublicSystemControlPassed !== "boolean" || typeof report.privateControlPassed !== "boolean" || typeof report.observationsCompleted !== "boolean" ||
      report.failure != null && (typeof report.failure !== "string" || !/^[a-z-]{1,64}$/.test(report.failure)) || !Array.isArray(report.operations) || report.operations.length > 48) deny("ACL_OBSERVATION_REPORT");
  const operations = ["read", "create", "update", "delete"];
  for (const [i, entry] of report.operations.entries()) {
    const outcome = entry?.outcome;
    if (!exact(entry, ["recordType", "operation", "outcome"]) || entry.recordType !== aclRecordTypes[Math.floor(i / 4)] || entry.operation !== operations[i % 4] ||
        !plain(outcome) || !Object.hasOwn(outcome, "disposition") || Object.keys(outcome).some(k => !["disposition", "rootCode", "itemCode"].includes(k)) ||
        !["permissionDenied", "notDisclosed", "deleteAcknowledged", "unexpectedlyAllowed", "inconclusive"].includes(outcome.disposition) ||
        [outcome.rootCode, outcome.itemCode].some(v => v != null && !Number.isSafeInteger(v))) deny("ACL_OBSERVATION_REPORT");
    const code = outcome.disposition === "permissionDenied" ? 10 : outcome.disposition === "notDisclosed" ? 11 : null;
    if (code !== null && !(outcome.rootCode === code && outcome.itemCode == null || outcome.rootCode === 2 && outcome.itemCode === code) ||
        ["unexpectedlyAllowed", "deleteAcknowledged"].includes(outcome.disposition) && (outcome.rootCode != null || outcome.itemCode != null)) deny("ACL_OBSERVATION_REPORT");
  }
  return { device, report };
}
export function aclNativeObservationsComplete(envelope, prepared, receipt, serviceIdentitySHA256) {
  const { report } = verifiedEnvelope(envelope, prepared, receipt, serviceIdentitySHA256);
  return report.observationsCompleted && report.ownPublicSystemControlPassed && report.privateControlPassed && report.failure == null && report.operations.length === 48 &&
    report.operations.every(({ operation, outcome }) => outcome.disposition === "permissionDenied" || operation !== "create" && outcome.disposition === "notDisclosed" || operation === "delete" && outcome.disposition === "deleteAcknowledged");
}
/** Requires all existing seeds unchanged AND all twelve attempted creates absent after this participant. */
export function aclObservationServerWitness(rows, prepared, receipt) {
  const { plan } = verifyACLPlan(prepared); verifyACLSeedReceipt(receipt, prepared);
  const targets = aclTargets(plan), names = targets.flatMap(t => [t.existingRecordName, t.newRecordName]);
  if (!Array.isArray(rows) || rows.length !== 24 || rows.some(r => !plain(r) || !names.includes(r.recordName)) || new Set(rows.map(r => r.recordName)).size !== 24) deny("ACL_OBSERVATION_WITNESS");
  const records = new Map(rows.map(r => [r.recordName, r]));
  return targets.every((target, i) => {
    const seed = records.get(target.existingRecordName), created = records.get(target.newRecordName);
    return created.serverErrorCode === "NOT_FOUND" && !seed.serverErrorCode && seed.deleted !== true && seed.recordType === target.recordType &&
      validTag(seed.recordChangeTag) && seed.recordChangeTag === receipt.seeds[i].recordChangeTag && exact(seed.fields, ["schemaVersion"]) &&
      plain(seed.fields.schemaVersion) && Object.keys(seed.fields.schemaVersion).every(k => ["value", "type"].includes(k)) &&
      [undefined, "INT64"].includes(seed.fields.schemaVersion.type) && seed.fields.schemaVersion.value === aclSchemaMarker(plan);
  });
}
export function aclObservationReceipt(envelope, rows, prepared, receipt, serviceIdentitySHA256) {
  const nativeComplete = aclNativeObservationsComplete(envelope, prepared, receipt, serviceIdentitySHA256);
  const serverUnchanged = aclObservationServerWitness(rows, prepared, receipt);
  const { nativeReport: report } = envelope;
  return { version: 2, participant: report.participant, planSHA256: prepared.sha256, seedReceiptSHA256: report.seedReceiptSHA256,
    accountIdentitySHA256: report.accountIdentitySHA256, reportSHA256: digest(JSON.stringify(report)), nativeComplete, serverUnchanged,
    observationAccepted: nativeComplete && serverUnchanged };
}
export function aclObservationPairAccepted(a, b, cleanup, prepared, receipt) {
  verifyACLPlan(prepared); verifyACLSeedReceipt(receipt, prepared);
  const expectedNames = aclTargets(prepared.plan).flatMap(t => [t.existingRecordName, t.newRecordName]);
  const keys = ["version", "participant", "planSHA256", "seedReceiptSHA256", "accountIdentitySHA256", "reportSHA256", "nativeComplete", "serverUnchanged", "observationAccepted"];
  if (![a, b].every(r => exact(r, keys) && r.version === 2 && ["planSHA256", "seedReceiptSHA256", "accountIdentitySHA256", "reportSHA256"].every(k => isHash(r[k])) &&
      ["nativeComplete", "serverUnchanged", "observationAccepted"].every(k => typeof r[k] === "boolean"))) deny("ACL_OBSERVATION_PAIR");
  return a.participant === "A" && b.participant === "B" && a.planSHA256 === prepared.sha256 && a.planSHA256 === b.planSHA256 &&
    a.seedReceiptSHA256 === aclSeedReceiptHash(receipt) && a.seedReceiptSHA256 === b.seedReceiptSHA256 &&
    a.accountIdentitySHA256 !== b.accountIdentitySHA256 && [a, b].every(r => r.nativeComplete && r.serverUnchanged && r.observationAccepted) &&
    cleanup?.status === "cleanup_verified" && cleanup.planSHA256 === a.planSHA256 && cleanup.cleanupVerified === true &&
    Array.isArray(cleanup.skippedExistingNames) && cleanup.skippedExistingNames.length === 0 &&
    Array.isArray(cleanup.checkedAbsentNames) && cleanup.checkedAbsentNames.length === 24 && new Set(cleanup.checkedAbsentNames).size === 24 &&
    cleanup.checkedAbsentNames.every(name => expectedNames.includes(name));
}
