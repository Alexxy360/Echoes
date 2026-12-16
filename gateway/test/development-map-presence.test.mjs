import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { CommunityCoordinator } from "../src/community-coordinator.mjs";
import { createDevelopmentMapPresence, developmentMapPresenceInventory } from "../src/development-map-presence.mjs";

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
