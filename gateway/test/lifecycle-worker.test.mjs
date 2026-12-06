import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { maintenanceRuntimeFixture } from "./support/maintenance-runtime-fixture.mjs";
import { avatarWorker } from "./support/workerd-image-harness.mjs";

for (const isolated of [false, true]) test("actual lifecycle wrapper " + (isolated ? "reaches the isolated Runtime and refuses auth while provider access is denied" : "refuses global fallback before creating SQL tables"), { timeout: 30000 }, async () => {
  const f = await maintenanceRuntimeFixture(); let worker;
  try {
    const env = { ...f.env, GATEWAY_EXPIRES_AT: new Date(Date.now() + 3600000).toISOString(),
      ...(isolated ? { GATEWAY_TRIAL_ID: randomUUID() } : {}) };
    worker = await avatarWorker({ lifecycleEntry: true, envBindings: env });
    let previousState;
    if (isolated) {
      const seeded = await fetch(worker.origin + "/__seed_legacy", { method: "POST" });
      assert.deepEqual(await seeded.json(), { seeded: true });
      previousState = await (await fetch(worker.origin + "/__legacy_state")).json();
      assert.deepEqual(previousState, { tables: ["prior_trial_sentinel"], sentinel: "previous-closed-trial" });
    }
    const health = await fetch(worker.origin + "/health"); assert.equal(health.status, isolated ? 200 : 503);
    const challenge = await fetch(worker.origin + "/v1/auth/challenge", { method: "POST", headers: { "Content-Type": "application/json", "X-Echoes-Environment": "development" }, body: JSON.stringify({ purpose: "login" }) });
    const body = await challenge.json();
    assert.equal(challenge.status, 503);
    // The production handler verifies its actual CloudKit checkpoint before issuing a challenge.
    // This harness denies provider outbound; it must not return a fabricated success.
    assert.equal(body.error, isolated ? "PUBLIC_UNAVAILABLE" : "GATEWAY_DISABLED");
    const response = await fetch(worker.origin + "/__tables"); assert.equal(response.status, 200);
    const result = await response.json();
    if (isolated) {
      assert.ok(result.tables.includes("public_registry_checkpoint_v1"));
      assert.equal(result.tables.includes("prior_trial_sentinel"), false);
      assert.deepEqual(await (await fetch(worker.origin + "/__legacy_state")).json(), previousState);
    }
    else assert.deepEqual(result.tables, []);
  } finally { if (worker) await worker.stop(); f.close(); }
});
