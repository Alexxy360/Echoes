import { aclDevicePlan, aclSeedReceiptHash, aclTargets, exact, deny, verifyACLPlan, verifyACLSeedReceipt } from "./acl-development-plan.mjs";
import { digest, plain } from "../src/public-record-schema.mjs";

/** Offline input only: no key, transport, write/delete permission, or network operation. */
export function aclOwnerControlInput(prepared, receipt, serviceIdentitySHA256, now = Date.now()) {
  verifyACLPlan(prepared); verifyACLSeedReceipt(receipt, prepared);
  if (!Number.isSafeInteger(now) || now < receipt.window.issuedAt || now >= receipt.window.expiresAt) deny("ACL_OWNER_INPUT_WINDOW");
  const input = { version: 1, purpose: "echoes-owner-public-control-development-v1",
    aclPlan: aclDevicePlan(prepared, receipt, serviceIdentitySHA256), canonicalSeedReceipt: JSON.stringify(receipt) };
  if (Buffer.byteLength(JSON.stringify(input)) > 16384) deny("ACL_OWNER_INPUT_SIZE");
  return input;
}

/** An owner read is only a namespace/control result. It never accepts ordinary-account ACL. */
export function aclOwnerControlReportAccepted(report, prepared, receipt, now = Date.now()) {
  const { plan } = verifyACLPlan(prepared); verifyACLSeedReceipt(receipt, prepared);
  const required = ["purpose", "runID", "seedReceiptSHA256", "schemaSHA256", "ownerMatched", "records", "completed", "completedAt"];
  if (!plain(report) || required.some(key => !Object.hasOwn(report, key)) ||
      Object.keys(report).some(key => ![...required, "failure", "cloudKitCode"].includes(key)) ||
      report.purpose !== "echoes-owner-public-control-development-v1" || report.runID !== plan.runID ||
      report.seedReceiptSHA256 !== aclSeedReceiptHash(receipt) || report.schemaSHA256 !== plan.schemaSHA256 ||
      typeof report.ownerMatched !== "boolean" || typeof report.completed !== "boolean" ||
      !Number.isSafeInteger(report.completedAt) || !Array.isArray(report.records) || report.records.length > 12 ||
      report.failure != null && (typeof report.failure !== "string" || !/^[a-z-]{1,64}$/.test(report.failure)) ||
      report.cloudKitCode != null && !Number.isSafeInteger(report.cloudKitCode)) deny("ACL_OWNER_REPORT");
  const targets = aclTargets(plan);
  if (report.records.some((row, i) => !exact(row, ["recordType", "recordNameSHA256", "recordChangeTagSHA256"]) ||
      row.recordType !== targets[i].recordType || row.recordNameSHA256 !== digest(targets[i].existingRecordName) ||
      row.recordChangeTagSHA256 !== digest(receipt.seeds[i].recordChangeTag))) deny("ACL_OWNER_REPORT");
  return Number.isSafeInteger(now) && now >= receipt.window.issuedAt && now < receipt.window.expiresAt &&
    report.completedAt >= receipt.window.issuedAt && report.completedAt <= now &&
    report.completed && report.ownerMatched && report.records.length === 12 && report.failure == null && report.cloudKitCode == null;
}
