import { randomUUID } from "node:crypto";
import { digest, plain, publicUUID, validTag } from "../src/public-record-schema.mjs";
import { preparePrivatePublicACL } from "./prepare-private-public-acl.mjs";
export const aclRecordTypes = Object.freeze(["EchoesAccessProbeV1", "EchoesAvatarProfileV1", "EchoesAvatarReportV1", "EchoesAvatarV1", "EchoesBlockV1", "EchoesLocalMessageV1", "EchoesPresenceV1", "EchoesPrivateProfileV1", "EchoesPrivateScopeV1", "EchoesPublicProfileV1", "EchoesRegistryCheckpointV1", "EchoesReportV1"]);
export const aclScope = Object.freeze({ team: "22YC9RAP4P", container: "iCloud.mpvEcho.Echo", environment: "development", database: "public" });
export const exact = (value, names) => plain(value) && Object.keys(value).sort().join() === [...names].sort().join();
export const isHash = value => typeof value === "string" && /^[a-f0-9]{64}$/.test(value);
export class ACLDevelopmentError extends Error { constructor(code = "ACL_CONFIGURATION") { super("Development ACL command refused or incomplete."); this.code = code; } }
export const deny = code => { throw new ACLDevelopmentError(code); };
export function aclSchemaMarker(plan) { return Number.parseInt(digest(plan.runID).slice(0, 12), 16) + 3; }
export function aclTargets(plan) {
  return aclRecordTypes.map(recordType => { const prefix = "echoes-acl-v1." + plan.runID + "." + recordType;
    return { recordType, existingRecordName: prefix + ".existing", newRecordName: prefix + ".new" }; });
}
export function makeACLPlan(schema, { runID = randomUUID(), privateAccountIDs = [randomUUID(), randomUUID()] } = {}) {
  if (preparePrivatePublicACL(schema).changedTypes.length !== 0) deny("ACL_SCHEMA");
  const plan = { schemaVersion: 1, purpose: "echoes-ordinary-acl-development-v1", scope: { ...aclScope }, runID,
    privateAccountIDs, schemaSHA256: digest(schema), recordTypes: [...aclRecordTypes] };
  return verifyACLPlan({ plan, sha256: digest(JSON.stringify(plan)) });
}
export function verifyACLPlan(prepared) {
  if (!exact(prepared, ["plan", "sha256"]) || !isHash(prepared.sha256)) deny("ACL_PLAN");
  const p = prepared.plan;
  if (!exact(p, ["schemaVersion", "purpose", "scope", "runID", "privateAccountIDs", "schemaSHA256", "recordTypes"]) ||
      p.schemaVersion !== 1 || p.purpose !== "echoes-ordinary-acl-development-v1" || !exact(p.scope, Object.keys(aclScope)) ||
      Object.entries(aclScope).some(([k,v]) => p.scope[k] !== v) || !publicUUID.test(p.runID ?? "") || !isHash(p.schemaSHA256) ||
      !Array.isArray(p.privateAccountIDs) || p.privateAccountIDs.length !== 2 || new Set(p.privateAccountIDs).size !== 2 ||
      p.privateAccountIDs.some(id => typeof id !== "string" || !publicUUID.test(id) || id === p.runID) ||
      JSON.stringify(p.recordTypes) !== JSON.stringify(aclRecordTypes) || digest(JSON.stringify(p)) !== prepared.sha256) deny("ACL_PLAN");
  return structuredClone(prepared);
}
export function aclSeedReceiptHash(receipt) { return digest(JSON.stringify(receipt)); }
export function verifyACLSeedReceipt(receipt, prepared) {
  const { plan, sha256 } = verifyACLPlan(prepared), targets = aclTargets(plan);
  if (!exact(receipt, ["schemaVersion", "planSHA256", "runID", "schemaSHA256", "window", "permitSHA256", "keyID", "publicKeySHA256", "seeds"]) ||
      receipt.schemaVersion !== 1 || receipt.planSHA256 !== sha256 || receipt.runID !== plan.runID || receipt.schemaSHA256 !== plan.schemaSHA256 ||
      !isHash(receipt.permitSHA256) || !isHash(receipt.publicKeySHA256) || !isACLWindow(receipt.window, "full") ||
      typeof receipt.keyID !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(receipt.keyID) || !Array.isArray(receipt.seeds) || receipt.seeds.length !== 12 ||
      receipt.seeds.some((s,i) => !exact(s, ["recordName", "recordType", "recordChangeTag"]) || s.recordName !== targets[i].existingRecordName || s.recordType !== targets[i].recordType || !validTag(s.recordChangeTag))) deny("ACL_RECEIPT");
  return receipt;
}
export function isACLWindow(w, mode) {
  return exact(w, ["id", "issuedAt", "expiresAt", "mode"]) && typeof w.id === "string" && publicUUID.test(w.id) &&
    w.mode === mode && Number.isSafeInteger(w.issuedAt) && w.issuedAt >= 0 && Number.isSafeInteger(w.expiresAt) &&
    w.expiresAt > w.issuedAt && w.expiresAt - w.issuedAt <= 1800000;
}
export function aclDevicePlan(prepared, receipt, serviceIdentitySHA256) {
  const { plan } = verifyACLPlan(prepared); verifyACLSeedReceipt(receipt, prepared);
  if (!isHash(serviceIdentitySHA256)) deny("ACL_PERMIT");
  return { version: 1, container: plan.scope.container, environment: plan.scope.environment, runID: plan.runID,
    serviceIdentitySHA256, seedReceiptSHA256: aclSeedReceiptHash(receipt), schemaSHA256: plan.schemaSHA256,
    privateAccountIDs: [...plan.privateAccountIDs], notBefore: Math.floor(receipt.window.issuedAt / 1000), expiresAt: Math.floor(receipt.window.expiresAt / 1000) };
}
export function aclNativeReportAccepted(report, prepared, receipt) {
  const { plan } = verifyACLPlan(prepared); verifyACLSeedReceipt(receipt, prepared);
  if (!plain(report) || Object.keys(report).some(k => !["runID", "seedReceiptSHA256", "schemaSHA256", "positiveControlPassed", "operations", "failure", "completed"].includes(k)) ||
      report.runID !== plan.runID || report.seedReceiptSHA256 !== aclSeedReceiptHash(receipt) || report.schemaSHA256 !== plan.schemaSHA256 ||
      typeof report.positiveControlPassed !== "boolean" || typeof report.completed !== "boolean" ||
      !Array.isArray(report.operations) || report.operations.length > 48 || report.failure != null && (typeof report.failure !== "string" || !/^[a-z-]{1,64}$/.test(report.failure))) deny("ACL_NATIVE_REPORT");
  const operations = ["read", "create", "update", "delete"];
  if (report.operations.some((v,i) => !plain(v) || Object.keys(v).some(k => !["recordType", "operation", "permissionDenied", "unexpectedlyAllowed", "inconclusiveCode"].includes(k)) ||
      v.recordType !== aclRecordTypes[Math.floor(i/4)] || v.operation !== operations[i%4] || typeof v.permissionDenied !== "boolean" ||
      typeof v.unexpectedlyAllowed !== "boolean" || v.inconclusiveCode != null && !Number.isSafeInteger(v.inconclusiveCode) || v.permissionDenied && (v.unexpectedlyAllowed || v.inconclusiveCode != null))) deny("ACL_NATIVE_REPORT");
  return report.completed && report.positiveControlPassed && report.failure == null && report.operations.length === 48 &&
    report.operations.every(v => v.permissionDenied && !v.unexpectedlyAllowed && v.inconclusiveCode == null);
}
