import { randomUUID } from "node:crypto";
import { plain, publicUUID, digest, recordIdentity, normalizePublicInput, inputHash, liveFields } from "../src/public-record-schema.mjs";
import { communityPolicy } from "../src/community-domain.mjs";
import { queryCanonical } from "./community-query-canonical.mjs";

const day = 86400000;
const freeze = value => {
  if (value && typeof value === "object") { Object.values(value).forEach(freeze); Object.freeze(value); }
  return value;
};
export const fullQueryPurpose = "echoes-community-full-query-development-v2";

/** Offline inventory for full production predicates/pages. Custom times are seven days ahead;
 * ordinary service records have at most two hours of content lifetime. Only ownerKey is read.
 * A fresh, separately approved permit remains required; no factory/validator performs IO. */
export function makeCommunityFullQueryPlan(seed = { runID: randomUUID(), startedAt: Date.now() }) {
  if (!plain(seed) || Object.keys(seed).sort().join() !== "runID,startedAt" || !publicUUID.test(seed.runID ?? "") ||
      !Number.isSafeInteger(seed.startedAt) || seed.startedAt < 7200001 || seed.startedAt > Number.MAX_SAFE_INTEGER - 8 * day) {
    throw new Error("Invalid full query seed.");
  }
  const cutoff = seed.startedAt + 7 * day;
  const id = label => {
    const h = digest("echoes/community-full-query/v2\0" + seed.runID + "\0" + label).slice(0, 32);
    return [h.slice(0, 8), h.slice(8, 12), h.slice(12, 16), h.slice(16, 20), h.slice(20)].join("-");
  };
  const records = ["presence", "message"].flatMap(kind => {
    const lifetime = kind === "presence" ? 600000 : 7200000;
    const scenarios = [...Array.from({ length: 29 }, (_, i) => "tie-" + String(i).padStart(2, "0")), "older",
      "far", "expired", "expiry-exact", "expiry-inside", "erased", "near-inside", "near-outside",
      "app-inside", "app-outside", kind === "presence" ? "inactive" : "future"];
    return scenarios.map(scenario => {
      const accountID = id(kind + "/account/" + scenario), requestID = id(kind + "/request/" + scenario);
      const at = cutoff + (scenario === "future" ? 1000 : scenario === "expired" ? -lifetime - 1 :
        scenario === "expiry-exact" ? -lifetime : scenario === "expiry-inside" ? -lifetime + 1 : scenario === "older" ? -2000 : -1000);
      const input = normalizePublicInput(kind, scenario === "inactive" ? { active: false, generation: 0 } : {
        name: "Query " + seed.runID.slice(0, 8), latitude: scenario === "far" ? 1 : 0, longitude: scenario === "far" ? 1 : 0,
        ...(kind === "message" ? { text: "Synthetic full query " + scenario + " " + seed.runID } :
          { song: "", songID: "", generation: 0, measuredAt: at }),
      }, at);
      const context = { ...recordIdentity(accountID, kind, kind === "presence" ? "singleton" : requestID), requestID,
        createdAt: at, startedAt: at, payloadHash: inputHash(input) };
      const initial = liveFields(context, input);
      // These explicit synthetic admin fixtures bracket the broad 3.5 km index radius and
      // the narrower 3 km application policy; they do not represent real GPS measurements.
      const meters = { "near-inside": 3400, "near-outside": 3600, "app-inside": 2900, "app-outside": 3100 }[scenario];
      if (meters) initial.location = { type: "LOCATION", value: { latitude: meters / 111320, longitude: 0 } };
      if (scenario === "erased") initial.erased = { type: "INT64", value: 1 };
      return { kind, scenario, recordType: context.recordType, recordName: context.recordName, initial };
    });
  });
  const excluded = new Set(["far", "expired", "expiry-exact", "erased", "near-outside", "inactive", "future"]);
  const expected = Object.fromEntries(["presence", "message"].map(kind => [kind, records.filter(row => row.kind === kind &&
    !excluded.has(row.scenario)).sort((a, b) => {
    const key = kind === "presence" ? "updatedAt" : "createdAt";
    return b.initial[key].value - a.initial[key].value || (a.recordName < b.recordName ? 1 : -1);
  }).map(row => row.recordName)]));
  const plan = freeze({ schemaVersion: 2, purpose: fullQueryPurpose,
    scope: { team: "22YC9RAP4P", container: "iCloud.mpvEcho.Echo", environment: "development", database: "public",
      reviewedSchemaSHA256: "64a263225972b9b9bd2c1956a9d4b4101e53e3ddd12f4c8dfc587db50aa2ac06" },
    seed: { ...seed }, records, expected, query: { center: { latitude: 0, longitude: 0 }, cutoff,
      radius: communityPolicy.queryRadius, resultsLimit: communityPolicy.queryPage, maximumPagesPerKind: 6 },
    constraints: { maximumRecords: 80, maximumBatchCalls: 32, maximumWindowMilliseconds: 1800000,
      maximumJSONBytes: 262144, maximumCreateBatchRecords: 40, exactInventoryFilter: false, futureFenceMinimumMilliseconds: day,
      createOnce: true, freshTagDeleteOnly: true, assets: false, activation: false } });
  return { plan, sha256: digest(queryCanonical(plan)) };
}

export function verifyCommunityFullQueryPlan(plan, sha256) {
  if (!plain(plan) || !/^[a-f0-9]{64}$/.test(sha256 ?? "")) throw new Error("Invalid full query plan.");
  const prepared = makeCommunityFullQueryPlan(plan.seed);
  if (prepared.sha256 !== sha256 || queryCanonical(plan) !== queryCanonical(prepared.plan)) throw new Error("Full query inventory changed.");
  return prepared;
}

/** Exact production query, including the page size; every continuation repeats all predicates. */
export function communityFullQueryPayload(plan, kind, marker = null) {
  if (plan?.purpose !== fullQueryPurpose || !["presence", "message"].includes(kind) || marker !== null &&
      (typeof marker !== "string" || !marker.length || marker.length > 8192)) throw new Error("Invalid full query cursor.");
  const filterBy = [
    { fieldName: "location", comparator: "NEAR", fieldValue: { type: "LOCATION", value: plan.query.center }, distance: plan.query.radius },
    { fieldName: "erased", comparator: "EQUALS", fieldValue: { type: "INT64", value: 0 } },
    { fieldName: "expiresAt", comparator: "GREATER_THAN", fieldValue: { type: "INT64", value: plan.query.cutoff } },
    kind === "presence" ? { fieldName: "active", comparator: "EQUALS", fieldValue: { type: "INT64", value: 1 } } :
      { fieldName: "createdAt", comparator: "LESS_THAN_OR_EQUALS", fieldValue: { type: "INT64", value: plan.query.cutoff } },
  ];
  return { query: { recordType: plan.records.find(row => row.kind === kind).recordType, filterBy,
    sortBy: [{ fieldName: kind === "presence" ? "updatedAt" : "createdAt", ascending: false }, { fieldName: "recordSortKey", ascending: false }] },
    resultsLimit: plan.query.resultsLimit, desiredKeys: ["ownerKey"], ...(marker === null ? {} : { continuationMarker: marker }) };
}
