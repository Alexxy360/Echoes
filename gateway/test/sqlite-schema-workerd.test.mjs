import assert from "node:assert/strict";
import { test } from "node:test";
import { avatarWorker } from "./support/workerd-image-harness.mjs";

test("actual local workerd keeps idle maintenance with retention below100 SQL reads and reads schema without billed scans", { timeout: 30000 }, async () => {
  const worker = await avatarWorker({ metadataEntry: true });
  try {
    const response = await fetch(worker.origin);
    assert.equal(response.status, 200, await response.clone().text());
    const result = await response.json();
    assert.equal(result.count, 2); assert.equal(result.count, result.legacyCount);
    assert.ok(result.legacyRowsRead > 50);
    assert.equal(result.metadataRowsRead, 0); assert.equal(result.metadataRowsWritten, 0);
    assert.ok(result.alarmRowsRead < 100, JSON.stringify(result));
    assert.equal(result.nextAlarm, result.expectedAlarm);
    console.log("Idle SQL reads with retention: " + result.alarmRowsRead);
  } finally { await worker.stop(); }
});

test("actual workerd meters shared-network application admission for two clients over one synthetic hour", { timeout: 30000 }, async () => {
  const worker = await avatarWorker({ metadataEntry: true });
  try {
    const response = await fetch(worker.origin + "/admission");
    assert.equal(response.status, 200);
    const result = await response.json();
    assert.equal(result.accepted, 1200); assert.equal(result.providerRequests, 0);
    assert.ok(result.rowsRead > 0 && result.rowsRead < 15000, JSON.stringify(result));
    assert.ok(result.rowsWritten > 0 && result.rowsWritten < 10000, JSON.stringify(result));
    assert.ok(result.databaseBytes > 0, JSON.stringify(result));
    console.log("Application admission only (not whole HTTP/provider capacity): " + JSON.stringify(result));
  } finally { await worker.stop(); }
});
