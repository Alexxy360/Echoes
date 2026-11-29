import assert from "node:assert/strict";
import { test } from "node:test";
import { avatarWorker } from "./support/workerd-image-harness.mjs";

test("actual local workerd keeps idle maintenance SQL reads below100 and reads schema without billed scans", { timeout: 30000 }, async () => {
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
  } finally { await worker.stop(); }
});
