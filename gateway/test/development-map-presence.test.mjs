import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { CommunityCoordinator } from "../src/community-coordinator.mjs";
import { createDevelopmentMapPresence, createProductionMapTest, developmentMapPresenceInventory } from "../src/development-map-presence.mjs";

test("the normal nearby action returns approved Development pins only to the single signed-in observer", async () => {
  const viewer = randomUUID(), unrelated = randomUUID();
  const startedAt = 1_800_000_000_000;
  const configuration = { environment: "development", mode: "application" };
  let now = startedAt, observers = [viewer], lookups = 0, blocked = [];
  const manifest = JSON.stringify({ startedAt, profiles: [
    { accountID: randomUUID(), requestID: randomUUID(), name: "Test · Near", latitude: 0.01, longitude: 0, song: "Echoes" },
    { accountID: randomUUID(), requestID: randomUUID(), name: "Test · Outside", latitude: 0.032, longitude: 0, song: "" },
    { accountID: randomUUID(), requestID: randomUUID(), name: "Test · Tampered", latitude: 0, longitude: 0.01, song: "" },
  ] });
  const { records, expiresAt } = developmentMapPresenceInventory(JSON.parse(manifest));
  const [near, far, tampered] = records;
  const storage = { sql: { exec: () => ({ toArray: () => observers.map(account_id => ({ account_id })) }) } };
  const client = {
    async lookup(names) {
      lookups++;
      assert.deepEqual(names, [near.recordName, tampered.recordName]);
      const appleLocation = { ...near.fields.location, value: { ...near.fields.location.value, horizontalAccuracy: 500 } };
      return new Map([[near.recordName, { ...near, fields: { ...near.fields, location: appleLocation } }], [tampered.recordName, {
        ...tampered, fields: { ...tampered.fields, song: { type: "STRING", value: "Unexpected song" } },
      }]]);
    },
  };
  const bindings = { configuration, manifest, client, storage, clock: () => now };
  assert.equal(createDevelopmentMapPresence({ ...bindings, configuration: { ...configuration, environment: "production" } }), undefined);
  assert.equal(createDevelopmentMapPresence({ ...bindings, configuration: { ...configuration, mode: "development" } }), undefined);
  assert.equal(createDevelopmentMapPresence({ ...bindings, manifest: "{}" }), undefined);
  const developmentMap = createDevelopmentMapPresence(bindings);
  const state = { begin() {}, assertActive() {}, blocked: () => blocked, async admitRead() {} };
  const repository = { beginRead: async ({ accessToken }) => ({ accountID: accessToken,
    candidates: async () => ({ marker: null, records: new Map() }),
    lookup: async () => [],
  }) };
  const coordinator = new CommunityCoordinator({ state, repository, developmentMap, clock: () => now,
    authentication: { authorize: token => { if (!token) throw new Error("Missing session"); return { accountID: token }; } },
    cursorSecret: Buffer.alloc(32, 7).toString("base64url") });
  const map = accessToken => coordinator.prepare("nearby", { coordinate: { latitude: 0, longitude: 0 } }, { accessToken });
  await assert.rejects(() => map(), /Missing session/);
  assert.deepEqual((await map(unrelated))().users, []);
  assert.equal(lookups, 0);

  const onMap = (await map(viewer))().users;
  assert.deepEqual(onMap.map(({ name, song }) => ({ name, song })), [{ name: "Test · Near", song: "Echoes" }]);
  assert.equal(onMap[0].expiresAt, expiresAt);
  assert.deepEqual(Object.keys(onMap[0]).sort(),
    ["distanceMeters", "expiresAt", "id", "latitude", "longitude", "name", "song", "songID", "updatedAt"]);
  const prepared = await map(viewer);
  observers = [viewer, unrelated];
  assert.deepEqual(prepared().users, []);
  assert.deepEqual((await map(viewer))().users, []);
  observers = [viewer];
  now = expiresAt;
  assert.deepEqual((await map(viewer))().users, []);
  assert.equal(lookups, 2);

  now = startedAt;
  blocked = [near.fields.accountID.value, tampered.fields.accountID.value];
  assert.deepEqual((await map(viewer))().users, []);
  assert.equal(lookups, 2);
});

test("persistent Development pins use real record values after the ordinary presence deadline", async () => {
  const viewer = randomUUID(), startedAt = 1_800_000_000_000;
  const manifest = { persistent: true, startedAt, profiles: [{
    accountID: randomUUID(), latitude: 50.466, longitude: 17.3435, name: "Test · Nysa", requestID: randomUUID(), song: "",
  }] };
  const { records: [stored], expiresAt } = developmentMapPresenceInventory(manifest);
  assert.equal(expiresAt, null);
  assert.equal(stored.fields.expiresAt.value, startedAt);
  let now = startedAt + 86_400_000, lookupCalls = 0, missing = false, lookupFails = false;
  const developmentMap = createDevelopmentMapPresence({ configuration: { environment: "development", mode: "application" },
    manifest: JSON.stringify(manifest), storage: { sql: { exec: () => ({ toArray: () => [{ account_id: viewer }] }) } },
    client: { async lookup(names) {
      assert.deepEqual(names, [stored.recordName]);
      lookupCalls++;
      if (lookupFails) throw new Error("Unavailable provider");
      return missing ? new Map() : new Map([[stored.recordName, stored]]);
    } }, clock: () => now });
  const coordinate = { latitude: 50.466, longitude: 17.3435 };
  assert.deepEqual(await developmentMap.nearby(viewer, { ...coordinate, latitude: 51 }, []), []);
  assert.equal(lookupCalls, 0);
  const [pin] = await developmentMap.nearby(viewer, coordinate, []);
  assert.equal(pin.name, "Test · Nysa");
  assert.equal(pin.updatedAt, now);
  assert.equal(pin.expiresAt, now + 600_000);
  now += 86_400_000;
  const [samePin] = await developmentMap.nearby(viewer, coordinate, []);
  assert.equal(samePin.id, pin.id);
  assert.equal(samePin.expiresAt, now + 600_000);
  missing = true;
  assert.deepEqual(await developmentMap.nearby(viewer, coordinate, []), []);
  lookupFails = true;
  assert.deepEqual(await developmentMap.nearby(viewer, coordinate, []), []);
});

test("Production test pins serve each authorized nearby beta viewer and expire at the configured deadline", async () => {
  const first = randomUUID(), second = randomUUID();
  const startedAt = 1_800_000_000_000, expiresAt = startedAt + 1_800_000;
  const checkpointName = "community-registry-checkpoint-production-v1-" + randomUUID();
  const configuration = { environment: "production", mode: "application", checkpointName };
  const manifest = { checkpointName, expiresAt, inventory: {
    persistent: true, startedAt, profiles: [0.005, 0.032, 0.007].map((latitude, index) => ({
      accountID: randomUUID(), requestID: randomUUID(), name: "Test · " + index, latitude, longitude: 0, song: "",
    })),
  } };
  const { records } = developmentMapPresenceInventory(manifest.inventory);
  const [near, far, altered] = records;
  let now = startedAt, calls = 0;
  const client = {
    async lookup(names) {
      calls++;
      assert.ok(!names.includes(far.recordName));
      return new Map([[near.recordName, near], [altered.recordName, {
        ...altered, fields: { ...altered.fields, song: { type: "STRING", value: "Unexpected song" } },
      }]]);
    },
  };
  const options = { configuration, client, clock: () => now, manifest: JSON.stringify(manifest) };
  assert.equal(createProductionMapTest({ ...options, manifest: undefined }), undefined);
  assert.equal(createProductionMapTest({ ...options, configuration: { ...configuration, environment: "development" } }), undefined);
  assert.equal(createProductionMapTest({ ...options, configuration: { ...configuration, checkpointName: "other" } }), undefined);
  for (const change of [{ expiresAt: startedAt + 7_200_001 }, { expiresAt: startedAt },
    { inventory: { ...manifest.inventory, persistent: false } }]) {
    assert.equal(createProductionMapTest({ ...options, manifest: JSON.stringify({ ...manifest, ...change }) }), undefined);
  }

  const productionMap = createProductionMapTest(options);
  const state = { begin() {}, assertActive() {}, blocked: () => [], async admitRead() {} };
  const repository = { beginRead: async ({ accessToken }) => ({ accountID: accessToken,
    candidates: async () => ({ marker: null, records: new Map() }), lookup: async () => [],
  }) };
  const coordinator = new CommunityCoordinator({ state, repository, developmentMap: productionMap, clock: () => now,
    authentication: { authorize: token => { if (![first, second].includes(token)) throw new Error("Missing session"); return { accountID: token }; } },
    cursorSecret: Buffer.alloc(32, 7).toString("base64url") });
  const coordinate = { latitude: 0, longitude: 0 };
  const map = (accessToken, from = coordinate) => coordinator.prepare("nearby", { coordinate: from }, { accessToken });
  assert.ok(records.every(record => record.fields.expiresAt.value === startedAt));
  await assert.rejects(() => map(), /Missing session/);
  assert.deepEqual((await map(first, { latitude: 1, longitude: 0 }))().users, []);
  assert.equal(calls, 0);

  now = expiresAt - 1000;
  for (const viewer of [first, second]) {
    const pins = (await map(viewer))().users;
    assert.deepEqual(pins.map(pin => [pin.name, pin.expiresAt]), [["Test · 0", expiresAt]]);
  }
  const inFlight = await map(first);
  now = expiresAt;
  assert.deepEqual(inFlight().users, []);
  assert.deepEqual((await map(second))().users, []);
  assert.equal(createProductionMapTest(options), undefined);
  assert.equal(calls, 3);
});
