import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { aclOwnerControlInput, aclOwnerControlReportAccepted } from "../scripts/acl-owner-control-input.mjs";
import { aclNativeReportAccepted, aclSeedReceiptHash } from "../scripts/acl-development-plan.mjs";
import { digest } from "../src/public-record-schema.mjs";

const fixture = JSON.parse(await readFile(new URL("../../EchoesCloudKit/Tests/EchoesCloudKitTests/Fixtures/acl-owner-control-synthetic-input.json", import.meta.url), "utf8"));
const { prepared, receipt, input } = fixture, now = receipt.window.issuedAt;
function report() {
  return { purpose: input.purpose, runID: prepared.plan.runID, seedReceiptSHA256: aclSeedReceiptHash(receipt),
    schemaSHA256: prepared.plan.schemaSHA256, ownerMatched: true, completed: true, completedAt: now,
    records: receipt.seeds.map(s => ({ recordType: s.recordType, recordNameSHA256: digest(s.recordName), recordChangeTagSHA256: digest(s.recordChangeTag) })) };
}
test("owner control input matches the native synthetic fixture without any I/O capability", () => {
  assert.equal(fixture.synthetic, true);
  assert.deepEqual(aclOwnerControlInput(prepared, receipt, "a".repeat(64), now), input);
  assert.equal(digest(input.canonicalSeedReceipt), fixture.expectedSeedReceiptSHA256);
  assert.equal(JSON.parse(input.canonicalSeedReceipt).seeds.length, 12);
  assert.ok(Buffer.byteLength(JSON.stringify(input)) <= 16384);
});
test("owner input rejects early expired or invalid clocks and invalid identity hashes", () => {
  for (const value of [now - 1, receipt.window.expiresAt, NaN, now + 0.5]) {
    assert.throws(() => aclOwnerControlInput(prepared, receipt, "a".repeat(64), value));
  }
  for (const hash of ["", "A".repeat(64), "a".repeat(63), "g".repeat(64)]) {
    assert.throws(() => aclOwnerControlInput(prepared, receipt, hash, now));
  }
});
test("owner input cannot widen the existing fixed public Development inventory", () => {
  for (const mutate of [r => r.seeds[0].recordName += "-foreign", r => r.seeds[0].recordType = "Users",
    r => r.seeds.reverse(), r => r.extra = true, r => r.window.mode = "cleanup", r => r.runID = "other"]) {
    const changed = structuredClone(receipt); mutate(changed);
    assert.throws(() => aclOwnerControlInput(prepared, changed, "a".repeat(64), now));
  }
  const changed = structuredClone(prepared); changed.plan.scope.environment = "production";
  assert.throws(() => aclOwnerControlInput(changed, receipt, "a".repeat(64), now));
});
test("oversized but otherwise valid receipt content does not expand the native input limit", () => {
  const changed = structuredClone(receipt);
  changed.seeds.forEach(s => s.recordChangeTag = '"'.repeat(512));
  assert.throws(() => aclOwnerControlInput(prepared, changed, "a".repeat(64), now), { code: "ACL_OWNER_INPUT_SIZE" });
});
test("owner report needs all exact hashes and a current completion time", () => {
  const value = report();
  assert.equal(aclOwnerControlReportAccepted(value, prepared, receipt, now), true);
  for (const time of [now - 1, receipt.window.expiresAt, NaN]) {
    assert.equal(aclOwnerControlReportAccepted(value, prepared, receipt, time), false);
  }
  value.completedAt = now + 1;
  assert.equal(aclOwnerControlReportAccepted(value, prepared, receipt, now), false);
});
test("partial failure or an unmatched owner is never a successful public control", () => {
  for (const change of [{ completed: false }, { ownerMatched: false }, { failure: "read" }, { cloudKitCode: 11 }, { records: report().records.slice(0, 1) }]) {
    assert.equal(aclOwnerControlReportAccepted({ ...report(), ...change }, prepared, receipt, now), false);
  }
});
test("mixed inventories reordered rows raw identifiers and changed tags are rejected", () => {
  for (const mutate of [r => r.seedReceiptSHA256 = "f".repeat(64), r => r.records.reverse(),
    r => r.records[0].recordNameSHA256 = "f".repeat(64), r => r.records[0].recordChangeTagSHA256 = "f".repeat(64),
    r => r.records[0].recordName = receipt.seeds[0].recordName, r => r.purpose = "ordinary-acl", r => r.extra = true]) {
    const value = report(); mutate(value);
    assert.throws(() => aclOwnerControlReportAccepted(value, prepared, receipt, now));
  }
});
test("an owner control report can never substitute for ordinary-account ACL", () => {
  const value = report();
  assert.equal(aclOwnerControlReportAccepted(value, prepared, receipt, now), true);
  assert.throws(() => aclNativeReportAccepted(value, prepared, receipt));
});
