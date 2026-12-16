import assert from "node:assert/strict";
import { createPublicKey, randomUUID } from "node:crypto";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { CloudKitDevelopmentSigner } from "../src/cloudkit-request.mjs";
import { developmentMapPresenceInventory } from "../src/development-map-presence.mjs";
import { digest, matchesFields, validTag } from "../src/public-record-schema.mjs";
import { distanceMeters } from "../src/community-domain.mjs";
import { ensureProtocolParent, publishProtocolPrivateJSON, readProtocolPrivateFile, requireProtocolFileAbsent } from "./community-protocol-files.mjs";

const scope = Object.freeze({ container: "iCloud.mpvEcho.Echo", environment: "development",
  keyID: "e601721628f60c732d866bf669dcea4c2dfc7e99cb7dc9f68643a5a778330b10" });
const cleanupWindow = 30 * 60_000;
const initialWriteWindow = 10 * 60_000;

export async function prepareMapPresence(directory, latitude, longitude, now = Date.now()) {
  assert.ok(Number.isFinite(latitude) && Math.abs(latitude) <= 80 && Number.isFinite(longitude) && Math.abs(longitude) <= 179.8);
  const longitudeScale = Math.cos(latitude * Math.PI / 180);
  const profiles = [
    ["Maja", "Echoes — Pink Floyd", 0.006, -0.004],
    ["Olek", "Midnight City — M83", 0.004, 0.006],
    ["Iga", "", -0.007, -0.004],
    ["Poza okolicą", "", 0.050, 0],
  ].map(([name, song, north, east]) => ({
    accountID: randomUUID(), requestID: randomUUID(), name: "Test · " + name,
    latitude: latitude + north, longitude: longitude + east / longitudeScale, song,
  }));
  const manifest = { persistent: true, startedAt: now, profiles };
  const { records, expiresAt } = developmentMapPresenceInventory(manifest);
  const distances = records.map(record => Math.round(distanceMeters({ latitude, longitude }, record.fields.location.value)));
  const locations = new Set(records.map(record => JSON.stringify(record.fields.location.value)));
  assert.ok(locations.size === 4 && distances.slice(0, 3).every(distance => distance <= 1300) && distances[3] > 4500);
  await ensureProtocolParent(directory);
  await publishProtocolPrivateJSON(join(directory, "manifest.json"), manifest);
  return { expiresAt, distances };
}

export async function publishOrCleanMapPresence(action, directory, signer,
  { fetchImplementation = fetch, clock = Date.now } = {}) {
  assert.ok(signer instanceof CloudKitDevelopmentSigner);
  assert.ok(["seed", "clean"].includes(action));
  const manifest = JSON.parse(readProtocolPrivateFile(join(directory, "manifest.json"), 4096).bytes.toString("utf8"));
  const { records, startedAt, expiresAt } = developmentMapPresenceInventory(manifest);
  const expected = new Map(records.map(record => [record.recordName, record]));
  const deadline = action === "seed" ? expiresAt ?? startedAt + initialWriteWindow
    : expiresAt === null ? Infinity : expiresAt + cleanupWindow;
  const lookup = { records: records.map(({ recordName }) => ({ recordName })) };
  const isExact = row => row.recordType === expected.get(row.recordName).recordType &&
    validTag(row.recordChangeTag) && matchesFields(row.fields, expected.get(row.recordName).fields);
  const request = async (operation, body) => {
    const now = clock();
    assert.ok(now >= startedAt && now < deadline);
    const response = await fetchImplementation(signer.request(operation, body, new Date(now)), { signal: AbortSignal.timeout(12_000) });
    assert.equal(response.status, 200, "CloudKit request failed");
    const result = await response.json();
    assert.ok(Array.isArray(result.records) && result.records.length === records.length &&
      result.records.every(row => expected.has(row.recordName)) &&
      new Set(result.records.map(row => row.recordName)).size === records.length, "Unexpected CloudKit response");
    return result.records;
  };
  const modify = operations => request("records/modify", { atomic: false, operations });
  const issued = join(directory, "create-issued.json");
  if (action === "seed") {
    requireProtocolFileAbsent(issued);
    assert.ok((await request("records/lookup", lookup)).every(row => row.serverErrorCode === "NOT_FOUND"), "Inventory must start empty");
    await publishProtocolPrivateJSON(issued, { issuedAt: clock() });
    assert.ok((await modify(records.map(record => ({ operationType: "create", record })))).every(isExact), "CloudKit create differs");
    const readback = await request("records/lookup", lookup);
    assert.ok(readback.every(isExact), "CloudKit readback differs");
    const locationFields = [...new Set(readback.flatMap(row => Object.keys(row.fields.location.value)))].sort();
    return { confirmed: records.length, expiresAt, locationFields, calls: 3 };
  }
  readProtocolPrivateFile(issued, 4096);
  const found = (await request("records/lookup", lookup)).filter(row => row.serverErrorCode !== "NOT_FOUND");
  assert.ok(found.every(isExact), "Cleanup refuses non-matching records");
  if (found.length) {
    // Include already absent names as lookup-only evidence. Modify carries only fresh tags.
    const operations = found.map(({ recordName, recordType, recordChangeTag }) =>
      ({ operationType: "delete", record: { recordName, recordType, recordChangeTag } }));
    const now = clock();
    assert.ok(now < deadline);
    const response = await fetchImplementation(signer.request("records/modify", { atomic: false, operations }, new Date(now)),
      { signal: AbortSignal.timeout(12_000) });
    assert.equal(response.status, 200, "CloudKit cleanup request failed");
    const result = await response.json();
    assert.ok(Array.isArray(result.records) && result.records.length === found.length &&
      new Set(result.records.map(row => row.recordName)).size === found.length &&
      result.records.every(row => found.some(item => item.recordName === row.recordName) &&
        (row.deleted === true || row.serverErrorCode === "NOT_FOUND")), "Unexpected CloudKit cleanup response");
  }
  assert.ok((await request("records/lookup", lookup)).every(row => row.serverErrorCode === "NOT_FOUND"), "Cleanup could not verify absence");
  await publishProtocolPrivateJSON(join(directory, "cleaned.json"), { absent: records.length, checkedAt: clock() });
  return { absent: records.length, calls: found.length ? 3 : 2 };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [action, root, ...args] = process.argv.slice(2);
  let result;
  if (action === "prepare" && args.length === 2) {
    result = await prepareMapPresence(root, Number(args[0]), Number(args[1]));
  } else {
    assert.ok(["seed", "clean"].includes(action) && args.length === 3 && args[2] === "--approved-development");
    const privateKey = readProtocolPrivateFile(args[0], 8192);
    const metadata = JSON.parse(readProtocolPrivateFile(args[1], 8192).bytes.toString("utf8"));
    let signer;
    try {
      assert.equal(metadata.keyID, scope.keyID);
      assert.equal(metadata.environment, "Development");
      assert.equal(metadata.container, scope.container);
      assert.equal(digest(createPublicKey(privateKey.bytes).export({ type: "spki", format: "der" })), metadata.publicKeySHA256);
      signer = new CloudKitDevelopmentSigner({ ...scope, privateKeyPEM: privateKey.bytes.toString("utf8") });
    } finally { privateKey.bytes.fill(0); }
    result = await publishOrCleanMapPresence(action, root, signer);
  }
  console.log(JSON.stringify(result));
}
