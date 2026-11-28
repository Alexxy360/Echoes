import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { maintenanceRuntimeFixture } from "./support/maintenance-runtime-fixture.mjs";
import { runtimeTrialInspectionPlan, runtimeTrialBootstrapBody, runtimeTrialCheckpoint } from "../scripts/runtime-trial-inspection-plan.mjs";

test("runtime trial SELECTs execute on the actual schema and expose only the bounded review metadata", async () => {
  const f = await maintenanceRuntimeFixture();
  try {
    const plan = runtimeTrialInspectionPlan({ accountID: f.signedIn.accountID, namespaceID: "a".repeat(32), objectID: "b".repeat(64) });
    const before = f.db.prepare("SELECT count(*) AS n FROM auth_accounts_v1").get().n;
    for (const sql of Object.values(plan.reads)) {
      assert.match(sql, /^SELECT /);
      const rows = f.db.prepare(sql).all(); assert.ok(rows.length <= 2);
      for (const row of rows) for (const key of Object.keys(row)) {
        assert.doesNotMatch(key, /^(sealed_credential|token_hash|subject_hash|nonce_hash|status_hash|credential_id|grant_id)$/);
      }
    }
    assert.equal(f.db.prepare("SELECT count(*) AS n FROM auth_accounts_v1").get().n, before);
    assert.equal(plan.executed, false); assert.equal(plan.networkRequests, 0); assert.equal(plan.automaticAcceptance, false);
  } finally { f.close(); }
});
test("runtime inspection refuses SQL/namespace injection and bootstrap refuses every nonempty or previously confirmed registry", () => {
  const inventory = { accountID: randomUUID(), namespaceID: "a".repeat(32), objectID: "b".repeat(64) };
  for (const bad of [{ accountID: "' OR 1=1--" }, { namespaceID: "global" }, { objectID: "*" },
    { namespaceID: [inventory.namespaceID] }, { objectID: [inventory.objectID] }, { extra: true }]) {
    assert.throws(() => runtimeTrialInspectionPlan({ ...inventory, ...bad }));
  }
  const row = { registry_id: randomUUID(), initial_anchor: randomUUID(), confirmed: 0, pending: 0, registered_records: 0, accounts: 0 };
  const body = runtimeTrialBootstrapBody(row);
  assert.equal(body.operations.length, 1); assert.equal(body.operations[0].operationType, "create");
  assert.equal(body.operations[0].record.recordName, runtimeTrialCheckpoint);
  assert.equal(body.operations[0].record.recordChangeTag, undefined);
  for (const bad of [{ confirmed: 1 }, { pending: 1 }, { registered_records: 1 }, { accounts: 1 },
    { registry_id: "global" }, { initial_anchor: "*" }, { confirmed: false }, { extra: true }]) {
    assert.throws(() => runtimeTrialBootstrapBody({ ...row, ...bad }));
  }
});
