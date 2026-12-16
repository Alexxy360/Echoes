import { communityPolicy, distanceMeters } from "./community-domain.mjs";
import { inputHash, liveFields, matchesFields, normalizePublicInput, plain, publicUUID, recordIdentity } from "./public-record-schema.mjs";

const lifetime = 600_000;
const allowedProfileKeys = ["accountID", "latitude", "longitude", "name", "requestID", "song"];
const exactKeys = (value, names) => plain(value) && Object.keys(value).sort().join() === names.join();

export function developmentMapPresenceInventory(value) {
  const persistent = value?.persistent === true;
  if (!exactKeys(value, persistent ? ["persistent", "profiles", "startedAt"] : ["profiles", "startedAt"]) ||
      !Number.isSafeInteger(value.startedAt) ||
      value.startedAt < 0 || !Number.isSafeInteger(value.startedAt + lifetime) ||
      !Array.isArray(value.profiles) || value.profiles.length < 1 || value.profiles.length > 4) {
    throw new Error("Invalid Development map inventory.");
  }
  const { startedAt } = value;
  const accounts = new Set(), requests = new Set();
  const records = value.profiles.map(profile => {
    if (!exactKeys(profile, allowedProfileKeys) || !publicUUID.test(profile.accountID ?? "") ||
        !publicUUID.test(profile.requestID ?? "") || accounts.has(profile.accountID) || requests.has(profile.requestID) ||
        typeof profile.name !== "string" || !profile.name.startsWith("Test · ")) {
      throw new Error("Invalid Development map profile.");
    }
    accounts.add(profile.accountID); requests.add(profile.requestID);
    const identity = recordIdentity(profile.accountID, "presence", "singleton");
    const input = normalizePublicInput("presence", {
      name: profile.name, latitude: profile.latitude, longitude: profile.longitude, song: profile.song,
      songID: "", generation: 0, measuredAt: startedAt,
    }, startedAt);
    const fields = liveFields({ ...identity, requestID: profile.requestID, createdAt: startedAt,
      startedAt, payloadHash: inputHash(input) }, input);
    // A persistent fixture is explicitly selected by the operator inventory, outside the live presence index.
    if (persistent) fields.expiresAt.value = startedAt;
    return { recordName: identity.recordName, recordType: identity.recordType, fields };
  });
  return { startedAt, expiresAt: persistent ? null : startedAt + lifetime, records };
}

/** An exact, read-only inventory of synthetic records. Ordinary presence keeps its registry checks. */
export function createDevelopmentMapPresence({ configuration, manifest, client, storage, clock }) {
  if (configuration.environment !== "development" || configuration.mode !== "application" ||
      typeof manifest !== "string" || manifest.length > 4096) return undefined;
  let inventory;
  try { inventory = developmentMapPresenceInventory(JSON.parse(manifest)); }
  catch { return undefined; }
  const soleObserver = viewerID => {
    try {
      const observers = storage.sql.exec("SELECT account_id FROM auth_accounts_v1 WHERE disabled=0 LIMIT 2").toArray();
      return observers.length === 1 && observers[0].account_id === viewerID;
    } catch { return false; }
  };
  return createMapPresence({ inventory, client, clock, isViewerAllowed: soleObserver });
}

const productionTestMaximum = 2 * 60 * 60 * 1000;

/** During the internal beta, sessions admitted by the Production gateway use the same test inventory. */
export function createProductionMapTest({ configuration, manifest, client, clock }) {
  if (configuration.environment !== "production" || configuration.mode !== "application" ||
      typeof manifest !== "string" || manifest.length > 4096) return undefined;
  try {
    const plan = JSON.parse(manifest);
    if (!exactKeys(plan, ["checkpointName", "expiresAt", "inventory"]) ||
        plan.checkpointName !== configuration.checkpointName || plan.inventory?.persistent !== true ||
        plan.inventory.profiles?.length !== 3 || !Number.isSafeInteger(plan.expiresAt)) return undefined;
    const inventory = developmentMapPresenceInventory(plan.inventory);
    if (plan.expiresAt <= inventory.startedAt || plan.expiresAt - inventory.startedAt > productionTestMaximum ||
        plan.expiresAt <= clock()) return undefined;
    return createMapPresence({ inventory, client, clock, deadline: plan.expiresAt,
      isViewerAllowed: viewerID => typeof viewerID === "string" && publicUUID.test(viewerID) });
  } catch { return undefined; }
}

function createMapPresence({ inventory, client, clock, isViewerAllowed, deadline = inventory.expiresAt }) {
  const planned = new Map(inventory.records.map(record => [record.recordName, record]));
  const active = viewerID => {
    const now = clock();
    return now >= inventory.startedAt && (deadline === null || now < deadline) && isViewerAllowed(viewerID);
  };
  return Object.freeze({
    active,
    contains: id => inventory.records.some(record => record.fields.accountID.value === id),
    async nearby(viewerID, coordinate, blocked, signal) {
      const names = inventory.records.filter(record => {
        const fields = record.fields;
        return !blocked.includes(fields.accountID.value) &&
          distanceMeters(coordinate, fields.location.value) <= communityPolicy.radius;
      }).map(record => record.recordName);
      if (!names.length || !active(viewerID) || signal?.aborted) return [];
      let found;
      try { found = await client.lookup(names, { signal }); }
      catch { return []; }
      if (!active(viewerID) || signal?.aborted) return [];
      const updatedAt = inventory.expiresAt === null ? clock() : inventory.startedAt;
      return names.flatMap(name => {
        const record = found.get(name), expected = planned.get(name);
        if (record?.recordType !== expected.recordType || record.serverErrorCode || record.deleted ||
            !matchesFields(record.fields, expected.fields)) return [];
        const fields = record.fields;
        const { latitude, longitude } = fields.location.value;
        return [{ id: fields.accountID.value, name: fields.name.value, latitude, longitude,
          song: fields.song.value, songID: fields.songID.value, updatedAt,
          expiresAt: deadline === null ? updatedAt + lifetime : Math.min(updatedAt + lifetime, deadline), distanceMeters: Math.round(distanceMeters(coordinate, { latitude, longitude })) }];
      });
    },
  });
}
