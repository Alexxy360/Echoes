import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { setImmediate as tick } from "node:timers/promises";
import { test } from "node:test";
import { CommunityState } from "../src/community-state.mjs";
import { CommunityCoordinator } from "../src/community-coordinator.mjs";
import { AvatarPolicyState } from "../src/avatar-policy-state.mjs";
import { CloudKitPublicRetentionProcessor } from "../src/public-retention-processor.mjs";
import { createGatewayHTTPHandler } from "../src/gateway-http.mjs";
import { GatewayLimits } from "../src/gateway-limits.mjs";
import { PublicRecordRegistry } from "../src/public-record-registry.mjs";
import { PublicRegistryCheckpoint } from "../src/public-registry-checkpoint.mjs";
import { CloudKitPublicRepository } from "../src/public-record-repository.mjs";
import { publicRetentionIntentKey } from "../src/public-retention-policy.mjs";
import { publicFixture, publicCode } from "./support/public-record-fixture.mjs";
import { hash } from "./support/authentication-fixture.mjs";

async function setup() {
  const f = await publicFixture();
  const state = new CommunityState(f.storage, { clock: f.clock });
  // Match runtime initialization with photo policy enabled, including its schema migration.
  new AvatarPolicyState(f.storage, { registry: f.registry, clock: f.clock });
  const community = new CommunityCoordinator({ state, authentication: f.state, repository: f.repository,
    cursorSecret: randomBytes(32).toString("base64url"), clock: f.clock });
  const call = async (session, action, body = {}) => {
    const finalize = await community.prepare(action, body, { accessToken: session.sessionToken });
    await f.checkpoint.advance();
    return finalize();
  };
  return { ...f, community, call };
}

test("startup config and blocked reads can overlap without a checkpoint fork or stale result", async () => {
  const f = await setup();
  try {
    const session = await f.session();
    const handler = createGatewayHTTPHandler({ authentication: f.state, login: { login() {} }, renewal: { renew() {} },
      sessionReset: { reset() {} }, community: f.community, isCommunityEnabled: () => true,
      limits: new GatewayLimits(f.storage, { clock: f.clock }), scheduleMaintenance: async () => {},
      isEnabled: () => true, checkpoint: f.checkpoint });
    const request = action => handler(new Request("https://echoes-authority.internal/v1/community/" + action, {
      method: "POST", headers: { "Content-Type": "application/json", Authorization: "Bearer " + session.sessionToken },
      body: "{}",
    }), hash("synthetic-concurrent-startup"));
    let resume, enter;
    const held = new Promise(resolve => { resume = resolve; });
    const entered = new Promise(resolve => { enter = resolve; });
    let once = false;
    f.model.beforeCheckpoint = async call => {
      if (!once && call.operation === "lookup") { once = true; enter(); await held; }
    };
    const config = request("config");
    await entered;
    const blocked = request("blocked");
    await tick();
    resume();
    const responses = await Promise.all([config, blocked]);
    assert.deepEqual(responses.map(response => response.status), [200, 200]);
    const [configuration, blocks] = await Promise.all(responses.map(response => response.json()));
    assert.equal(configuration.radiusMeters, 3000);
    assert.deepEqual(blocks.accountIDs, []);
    await f.checkpoint.verify();
    assert.equal((await f.call(session, "visibility")).generation, 0);
  } finally { f.close(); }
});

test("an unconfirmed retention fence rejects repeated fresh startup stops until exact retention recovery", async () => {
  const f = await setup();
  try {
    let session = await f.session();
    const processor = new CloudKitPublicRetentionProcessor({ registry: f.registry, client: f.client,
      checkpoint: f.checkpoint, clock: f.clock, isEnabled: () => true });
    const presence = await f.call(session, "publish", { requestID: randomUUID(), name: "Maja",
      coordinate: { latitude: 51, longitude: 17 }, song: "", songID: "", generation: 0, measuredAt: f.clock() });
    f.advance(600000);
    f.model.after = call => { if (call.operation === "modify") throw new Error("synthetic lost retention ACK"); };
    await assert.rejects(() => processor.step(), publicCode("PUBLIC_UNAVAILABLE"));
    await tick();
    f.model.after = undefined;
    session = await f.session();
    const providerWrites = f.model.requests.filter(call => call.operation === "modify").length;
    for (let attempt = 0; attempt < 2; attempt++) {
      const { generation } = await f.call(session, "visibility");
      await assert.rejects(() => f.call(session, "stop", { requestID: randomUUID(), generation }), publicCode("PUBLIC_ERASED"));
      assert.equal((await f.call(session, "visibility")).generation, attempt + 1);
    }
    // Neither a new request ID nor a freshly read generation bypasses an unconfirmed remote fence.
    assert.equal(f.model.requests.filter(call => call.operation === "modify").length, providerWrites);
    assert.equal(f.db.prepare("SELECT state FROM public_retention_v1").get().state, "fencing");
    assert.deepEqual(Object.keys(f.model.records.get(presence.id).fields).sort(), ["erased", "ownerKey", "retentionKey", "schemaVersion"]);
    f.advance(60000);
    assert.deepEqual(await processor.step(), { processed: 1 });
    await tick();
    const { generation } = await f.call(session, "visibility");
    const stopped = await f.call(session, "stop", { requestID: randomUUID(), generation });
    assert.equal(stopped.generation, 3);
    assert.equal(stopped.visible, false);
  } finally { f.close(); }
});

async function failedReplacementOfConfirmedFence() {
  const f = await setup();
  try {
    let session = await f.session();
    const processor = new CloudKitPublicRetentionProcessor({ registry: f.registry, client: f.client,
      checkpoint: f.checkpoint, clock: f.clock, isEnabled: () => true });
    const presence = await f.call(session, "publish", { requestID: randomUUID(), name: "Maja",
      coordinate: { latitude: 51, longitude: 17 }, song: "", songID: "", generation: 0, measuredAt: f.clock() });
    f.advance(600000);
    assert.deepEqual(await processor.step(), { processed: 1 });
    await tick();
    session = await f.session();
    const fence = structuredClone(f.model.records.get(presence.id));
    const stop = { requestID: randomUUID(), generation: 0 };
    f.model.before = call => { if (call.operation === "modify") throw new Error("synthetic failure before replacement"); };
    await assert.rejects(() => f.call(session, "stop", stop), publicCode("PUBLIC_UNAVAILABLE"));
    f.model.before = undefined;
    const pending = f.registry.owned(session.accountID, "presence", "singleton");
    assert.equal(pending.phase, "pending");
    assert.equal(pending.recordTag, fence.recordChangeTag);
    assert.equal(pending.expectedTag, fence.recordChangeTag);
    assert.notEqual(publicRetentionIntentKey(pending), fence.fields.retentionKey.value);
    return { ...f, owner: session, processor, presence, fence, stop, pending };
  } catch (error) { f.close(); throw error; }
}

function restartCommunity(f) {
  const registry = new PublicRecordRegistry(f.storage, { clock: f.clock });
  const checkpoint = new PublicRegistryCheckpoint({ registry, client: f.client });
  const repository = new CloudKitPublicRepository({ registry, client: f.client, checkpoint, authentication: f.state, clock: f.clock });
  const community = new CommunityCoordinator({ state: new CommunityState(f.storage, { clock: f.clock }),
    authentication: f.state, repository, cursorSecret: randomBytes(32).toString("base64url"), clock: f.clock });
  return async (session, action, body = {}) => {
    const finalize = await community.prepare(action, body, { accessToken: session.sessionToken });
    await checkpoint.advance();
    return finalize();
  };
}

test("startup after a failed replacement can CAS its exact durable predecessor fence after restart", async () => {
  const f = await failedReplacementOfConfirmedFence();
  try {
    const call = restartCommunity(f);
    const { generation } = await call(f.owner, "visibility");
    const stopped = await call(f.owner, "stop", { requestID: randomUUID(), generation });
    assert.equal(stopped.generation, 2);
    assert.equal(stopped.visible, false);
    const record = f.model.records.get(f.presence.id);
    assert.notEqual(record.recordChangeTag, f.fence.recordChangeTag);
    assert.equal(record.fields.active.value, 0);
    for (const key of ["name", "latitude", "longitude", "location", "song", "songID"]) assert.equal(Object.hasOwn(record.fields, key), false);
    const replacement = f.model.requests.filter(call => call.operation === "modify").at(-1).body.operations[0];
    assert.equal(replacement.operationType, "replace");
    assert.equal(replacement.record.recordChangeTag, f.fence.recordChangeTag);
  } finally { f.close(); }
});

test("retrying the same interrupted stop keeps its request identity, generation and original deadline", async () => {
  const f = await failedReplacementOfConfirmedFence();
  try {
    f.advance(5000);
    const call = restartCommunity(f);
    const stopped = await call(f.owner, "stop", f.stop);
    assert.equal(stopped.generation, 1);
    const settled = f.registry.owned(f.owner.accountID, "presence", "singleton");
    assert.equal(settled.requestID, f.stop.requestID);
    assert.equal(settled.startedAt, f.pending.startedAt);
    assert.equal((await call(f.owner, "visibility")).generation, 1);
  } finally { f.close(); }
});

test("maintenance can finish an expired pending replacement while the earlier exact fence is still remote", async () => {
  const f = await failedReplacementOfConfirmedFence();
  try {
    f.advance(600000);
    assert.deepEqual(await f.processor.step(), { processed: 1 });
    await tick();
    const record = f.model.records.get(f.presence.id);
    assert.equal(record.fields.retentionKey.value, publicRetentionIntentKey(f.pending));
    assert.deepEqual(Object.keys(record.fields).sort(), ["erased", "ownerKey", "retentionKey", "schemaVersion"]);
    assert.equal(f.registry.isConfirmedRetentionFence(f.pending, record.recordChangeTag), true);
    const session = await f.session();
    const call = restartCommunity(f);
    const stopped = await call(session, "stop", { requestID: randomUUID(), generation: 1 });
    assert.equal(stopped.generation, 2);
    assert.equal(stopped.visible, false);
  } finally { f.close(); }
});

for (const [label, change, errorCode] of [
  ["a different provider tag", (f, record) => { record.recordChangeTag = "foreign-provider-tag"; }, "PUBLIC_ERASED"],
  ["an unproven predecessor tag", f => { f.db.prepare("UPDATE public_records_v1 SET expected_tag=? WHERE record_name=?").run("unproven-tag", f.presence.id); }, "PUBLIC_ERASED"],
  ["a missing settled tag", f => { f.db.prepare("UPDATE public_records_v1 SET record_tag=NULL WHERE record_name=?").run(f.presence.id); }, "PUBLIC_ERASED"],
  ["a deletion fence", (f, record) => { delete record.fields.retentionKey; record.fields.deletionKey = { type: "STRING", value: "d".repeat(64) }; }, "PUBLIC_ERASED"],
  ["retained public content", (f, record) => { record.fields.name = { type: "STRING", value: "PRIVATE-unexpected-content" }; }, "PUBLIC_ERASED"],
  ["a foreign owner", (f, record) => { record.fields.ownerKey.value = "f".repeat(64); }, "PUBLIC_SCOPE"],
]) test(`pending predecessor recovery refuses ${label} without a provider mutation`, async () => {
  const f = await failedReplacementOfConfirmedFence();
  try {
    change(f, f.model.records.get(f.presence.id));
    const writes = f.model.requests.filter(call => call.operation === "modify").length;
    const call = restartCommunity(f);
    await assert.rejects(() => call(f.owner, "stop", f.stop), publicCode(errorCode));
    assert.equal(f.model.requests.filter(call => call.operation === "modify").length, writes);
  } finally { f.close(); }
});

test("account deletion prevents pending predecessor recovery before provider mutation", async () => {
  const f = await failedReplacementOfConfirmedFence();
  try {
    await f.beginDeletion(f.owner);
    const writes = f.model.requests.filter(call => call.operation === "modify").length;
    const call = restartCommunity(f);
    await assert.rejects(() => call(f.owner, "stop", f.stop), error => error.code === "INVALID_SESSION");
    assert.equal(f.model.requests.filter(call => call.operation === "modify").length, writes);
  } finally { f.close(); }
});

test("predecessor recovery cannot bypass an active retention lease", async () => {
  const f = await failedReplacementOfConfirmedFence();
  let release;
  try {
    f.advance(600000);
    let enter;
    const entered = new Promise(resolve => { enter = resolve; });
    const held = new Promise(resolve => { release = resolve; });
    let once = false;
    f.model.before = async call => {
      if (!once && call.operation === "lookup" && call.body.records[0]?.recordName === f.presence.id) {
        once = true; enter(); await held;
      }
    };
    const retention = f.processor.step();
    await entered;
    const session = await f.session();
    const stop = { requestID: randomUUID(), generation: 1 };
    const writes = f.model.requests.filter(call => call.operation === "modify").length;
    await assert.rejects(() => f.call(session, "stop", stop), publicCode("PUBLIC_PENDING"));
    assert.equal(f.model.requests.filter(call => call.operation === "modify").length, writes);
    release();
    assert.deepEqual(await retention, { processed: 1 });
    await tick();
    const stopped = await f.call(session, "stop", stop);
    assert.equal(stopped.generation, 2);
    assert.equal(stopped.visible, false);
  } finally { release?.(); f.close(); }
});

test("a delayed predecessor recovery stop cannot overwrite a newer authorized publication", async () => {
  const f = await failedReplacementOfConfirmedFence();
  let release;
  try {
    let enter;
    const entered = new Promise(resolve => { enter = resolve; });
    const held = new Promise(resolve => { release = resolve; });
    let once = false;
    f.model.before = async call => {
      if (!once && call.operation === "modify" && call.body.operations[0]?.record.fields.active?.value === 0) {
        once = true; enter(); await held;
      }
    };
    const stopping = f.call(f.owner, "stop", f.stop).catch(error => error);
    await entered;
    await f.call(f.owner, "publish", { requestID: randomUUID(), name: "Maja",
      coordinate: { latitude: 51, longitude: 17 }, song: "", songID: "", generation: 1, measuredAt: f.clock() });
    release();
    assert.equal((await stopping).code, "COMMUNITY_STALE");
    assert.equal(f.model.records.get(f.presence.id).fields.active.value, 1);
    assert.equal(f.model.records.get(f.presence.id).fields.generation.value, 1);
  } finally { release?.(); f.close(); }
});
