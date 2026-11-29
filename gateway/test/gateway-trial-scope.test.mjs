import test from "node:test";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { activeGatewayConfiguration } from "../src/gateway-runtime.mjs";
import { checkpointRecordName } from "../src/public-registry-checkpoint.mjs";
import { gatewayCheckpointName, gatewayAuthorityName, defaultGatewayAuthorityName, isolatedGatewayScope } from "../src/gateway-trial-scope.mjs";
import { maintenanceRuntimeFixture } from "./support/maintenance-runtime-fixture.mjs";
import { profileInput } from "./support/public-record-fixture.mjs";

test("trusted trial scope preserves the default and rejects malformed explicit values", async () => {
  const f = await maintenanceRuntimeFixture();
  try {
    assert.equal(activeGatewayConfiguration(f.env, f.clock()).checkpointName, checkpointRecordName);
    assert.equal(gatewayCheckpointName({ GATEWAY_TRIAL_ID: "" }), checkpointRecordName);
    assert.equal(isolatedGatewayScope({}), false);
    assert.equal(gatewayAuthorityName({}), defaultGatewayAuthorityName);
    assert.equal(gatewayAuthorityName({ GATEWAY_TRIAL_ID: "" }), defaultGatewayAuthorityName);
    const id = randomUUID(), otherID = randomUUID();
    assert.equal(gatewayAuthorityName({ GATEWAY_TRIAL_ID: id }), "echoes-community-trial-v1-" + id);
    assert.notEqual(gatewayAuthorityName({ GATEWAY_TRIAL_ID: id }), gatewayAuthorityName({ GATEWAY_TRIAL_ID: otherID }));
    assert.equal(activeGatewayConfiguration({ ...f.env, GATEWAY_TRIAL_ID: id }, f.clock()).authorityName, gatewayAuthorityName({ GATEWAY_TRIAL_ID: id }));
    assert.equal(activeGatewayConfiguration({ ...f.env, GATEWAY_TRIAL_ID: id }, f.clock()).checkpointName, "community-registry-checkpoint-trial-v1-" + id);
    for (const value of [null, 1, {}, "../global", "*", id.toUpperCase(), id + "/other"]) {
      assert.equal(activeGatewayConfiguration({ ...f.env, GATEWAY_TRIAL_ID: value }, f.clock()), null);
      assert.equal(isolatedGatewayScope({ GATEWAY_TRIAL_ID: value }), false);
      assert.throws(() => gatewayAuthorityName({ GATEWAY_TRIAL_ID: value }));
    }
  } finally { f.close(); }
});
test("real Runtime uses its isolated registry protocol and closes operations after scope mutation", async () => {
  const id = randomUUID(), name = "community-registry-checkpoint-trial-v1-" + id;
  const f = await maintenanceRuntimeFixture({ checkpointName: name });
  try {
    const runtime = f.activate({ GATEWAY_TRIAL_ID: id });
    const result = await runtime.publicRecords.write(profileInput(f.signedIn));
    assert.equal(result.fields.name.value, "Maja");
    assert.ok(f.model.checkpointRequests.length > 1);
    for (const call of f.model.checkpointRequests) {
      const names = call.body.records?.map(r => r.recordName) ?? call.body.operations.map(o => o.record.recordName);
      assert.deepEqual(names, [name]);
    }
    const count = f.model.checkpointRequests.length + f.model.requests.length;
    f.env.GATEWAY_TRIAL_ID = randomUUID();
    await assert.rejects(runtime.publicRecords.write(profileInput(f.signedIn, "Nowy")));
    const denied = await runtime.handle(new Request("https://echoes-authority.internal/v1/auth/challenge", {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ purpose: "login" }) }), "a".repeat(64));
    assert.equal(denied.status, 503);
    assert.equal(f.model.checkpointRequests.length + f.model.requests.length, count);
  } finally { f.close(); }
});
test("changing trial scope during a pending checkpoint response prevents the following record write", async () => {
  const id = randomUUID(), name = "community-registry-checkpoint-trial-v1-" + id;
  const f = await maintenanceRuntimeFixture({ checkpointName: name });
  try {
    const runtime = f.activate({ GATEWAY_TRIAL_ID: id });
    const before = f.model.checkpointRequests.length, recordsBefore = f.model.requests.length;
    f.model.afterCheckpoint = ({ operation }) => {
      assert.equal(operation, "lookup");
      f.env.GATEWAY_TRIAL_ID = randomUUID();
    };
    await assert.rejects(runtime.publicRecords.write(profileInput(f.signedIn)));
    assert.equal(f.model.checkpointRequests.length, before + 1);
    assert.equal(f.model.requests.length, recordsBefore);
    assert.equal(f.model.records.size, 0);
  } finally { f.close(); }
});
