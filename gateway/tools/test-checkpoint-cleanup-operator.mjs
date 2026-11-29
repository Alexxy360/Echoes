/** Manual acceptance check for the private, hash-pinned cleanup operator.
 * Runs its unchanged source and the real client/signer in vm modules. Only source files are read;
 * observation/key/filesystem/network are synthetic. Never imports the operator as a real process.
 */
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createHash, generateKeyPairSync } from "node:crypto";
import * as crypto from "node:crypto";
import { Buffer } from "node:buffer";
import { dirname, resolve, relative, isAbsolute } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { SourceTextModule, SyntheticModule, createContext } from "node:vm";
import { checkpointFields } from "../src/public-registry-checkpoint.mjs";

const args = process.argv.slice(2);
if (args.length !== 4 || args[0] !== "--operator" || args[2] !== "--expected-sha256" || !/^[a-f0-9]{64}$/.test(args[3])) {
  throw new Error("Use Node --experimental-vm-modules, --operator PATH --expected-sha256 SHA. No provider execution is supported.");
}
const operatorPath = resolve(args[1]);
const source = await readFile(operatorPath, "utf8");
const operatorSHA256 = createHash("sha256").update(source).digest("hex");
assert.equal(operatorSHA256, args[3], "Operator changed: review its source before testing it.");
const sourceRoot = resolve(dirname(fileURLToPath(import.meta.url)), "../src");
const operatorRoot = "/Users/alex/Library/Application Support/Echoes/CloudKitAcceptance/runtime-lifecycle-20261128";
const keyPath = "/Users/alex/Library/Application Support/Echoes/CloudKitCommunityDevelopment/private-key.pem";
const recordName = "community-registry-checkpoint-trial-v1-373e6e88-9751-4cdd-aa50-80d0da85f4a2";
const fingerprint = "dff346013b6931700abe67b7b2358fcd2f36c8c9dd22481dbadbae9f5b9aee60";
const value = { schemaVersion: 1, registryID: "ea8ed88a-2adb-4f79-9475-b7dcfe2fc0d9", anchorID: "6b000000-0000-4000-8000-000000000001", parentAnchorID: "", registeredCount: 0 };
const record = { recordName, recordType: "EchoesRegistryCheckpointV1", recordChangeTag: "synthetic-current-tag", fields: checkpointFields(value) };
// An unregistered ephemeral key exists only in memory. Its fingerprint match is simulated in the
// operator VM; this suite tests IO/control flow, not the genuine private key or its fingerprint.
const { privateKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const pem = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
const fakeSPKI = crypto.createPublicKey(pem).export({ type: "spki", format: "der" });
const sourceSHAs = new Map();
const results = [];
const nameOf = path => path.slice(operatorRoot.length + 1);
const ioError = code => Object.assign(new Error("Synthetic IO failure"), { code });
const json = fields => new Response(JSON.stringify(fields), { headers: { "Content-Type": "application/json" } });

function fixture(options = {}) {
  const start = Date.now();
  const metadata = { version: 1, service: "echoes-lifecycle-development", namespaceID: "bd06dae982424319823d1a2cad3f56b2", objectName: "echoes-auth-authority-development-v1", observedAtUTC: new Date(start).toISOString(), routeEnabled: false, previewEnabled: false, secretCount: 0, allFeatureFlagsDisabled: true, accounts: 0, registeredRecords: 0, pendingCheckpoint: false, pendingExpectedTag: false, confirmed: value, confirmedTag: record.recordChangeTag };
  const files = new Map([
    [operatorRoot + "/checkpoint-cleanup-observation.json", { bytes: Buffer.from(JSON.stringify(metadata)), mode: 0o600 }],
    [operatorRoot + "/bootstrap-receipt.json", { bytes: Buffer.from(JSON.stringify({ verified: true, record })), mode: 0o600 }],
    [keyPath, { bytes: Buffer.from(pem), mode: 0o600 }],
  ]);
  if (options.missingObservation) files.delete(operatorRoot + "/checkpoint-cleanup-observation.json");
  if (options.publicObservation) files.get(operatorRoot + "/checkpoint-cleanup-observation.json").mode = 0o644;
  if (options.symlinkObservation) files.get(operatorRoot + "/checkpoint-cleanup-observation.json").symlink = true;
  if (options.wrongBootstrap) files.get(operatorRoot + "/bootstrap-receipt.json").bytes = Buffer.from(JSON.stringify({ verified: true, record: { ...record, recordName: "unrelated" } }));
  const state = { options, files, start, clockOffset: 0, reads: [], writes: [], requests: [], logs: [], exits: [], lookupCount: 0 };
  return state;
}

async function run(state, { execute = true } = {}) {
  const { options, files } = state;
  const logs = [];
  let keyReads = 0;
  const processState = { argv: ["node", operatorPath, execute ? "execute" : "dry-run"], exitCode: 0 };
  class TestDate extends Date { constructor(...args) { super(...(args.length ? args : [state.start + state.clockOffset])); } static now() { return state.start + state.clockOffset; } }
  const fakeFS = {
    async lstat(path) {
      state.reads.push(["stat", path]); const f = files.get(path); if (!f) throw ioError("ENOENT");
      return { mode: f.mode, size: f.bytes.length, isFile: () => !f.symlink, isSymbolicLink: () => !!f.symlink };
    },
    async readFile(path, encoding) {
      state.reads.push(["read", path]); const f = files.get(path); if (!f) throw ioError("ENOENT");
      if (path === keyPath) keyReads++;
      return encoding ? f.bytes.toString(encoding) : Buffer.from(f.bytes);
    },
    async open(path, flags, mode) {
      assert.equal(flags, "wx"); assert.equal(mode, 0o600);
      assert.ok(path.startsWith(operatorRoot + "/checkpoint-cleanup-"));
      if (files.has(path)) throw ioError("EEXIST");
      const f = { bytes: Buffer.alloc(0), mode, synced: false }; files.set(path, f); state.writes.push(nameOf(path));
      return {
        async writeFile(data) { if (options.failWrite === nameOf(path)) throw ioError("EIO"); f.bytes = Buffer.from(data); },
        async sync() { if (options.failSync === nameOf(path)) throw ioError("EIO"); f.synced = true; },
        async close() {},
      };
    },
  };
  const fetchStub = async request => {
    assert.ok(files.get(operatorRoot + "/checkpoint-cleanup-attempt.json")?.synced, "Attempt must be durable before network.");
    assert.equal(request.method, "POST"); assert.equal(request.redirect, "manual");
    const lookup = request.url.endsWith("/records/lookup");
    assert.equal(request.url, "https://api.apple-cloudkit.com/database/1/iCloud.mpvEcho.Echo/development/public/records/" + (lookup ? "lookup" : "modify"));
    const payload = JSON.parse(await request.clone().text());
    assert.deepEqual(payload, lookup ? { records: [{ recordName }] } : { atomic: false, operations: [{ operationType: "delete", record: { recordName, recordType: "EchoesRegistryCheckpointV1", recordChangeTag: record.recordChangeTag } }] });
    state.requests.push(lookup ? "lookup" : "delete");
    assert.ok(state.requests.length <= 3);
    if (options.networkFailureAt === state.requests.length) throw ioError("ECONNRESET");
    if (lookup) {
      state.lookupCount++;
      if (options.staleAfterLookup && state.lookupCount === 1) state.clockOffset = 301000;
      if (options.badLookup && state.lookupCount === 1) return json({ records: [{ ...record, recordName: "foreign" }] });
      if (options.changedTag && state.lookupCount === 1) return json({ records: [{ ...record, recordChangeTag: "synthetic-new-tag" }] });
      if (options.changedValue && state.lookupCount === 1) return json({ records: [{ ...record, fields: checkpointFields({ ...value, anchorID: "6b000000-0000-4000-8000-000000000002" }) }] });
      if (options.initiallyMissing || state.lookupCount > 1 && !options.finalStillPresent) return json({ records: [{ recordName, serverErrorCode: "NOT_FOUND" }] });
      return json({ records: [record] });
    }
    if (options.badDelete === "http") return new Response("failure", { status: 500 });
    if (options.badDelete === "type") return new Response("not JSON", { headers: { "Content-Type": "text/plain" } });
    if (options.badDelete === "json") return new Response("{", { headers: { "Content-Type": "application/json" } });
    if (options.badDelete === "oversize") return new Response("x".repeat(16385), { headers: { "Content-Type": "application/json" } });
    if (options.badDelete === "brokenBody") return new Response(new ReadableStream({ start(controller) { controller.error(ioError("ECONNRESET")); } }), { headers: { "Content-Type": "application/json" } });
    if (options.badDelete === "topError") return json({ serverErrorCode: "ACCESS_DENIED", records: [{ recordName, deleted: true }] });
    if (options.badDelete === "foreign") return json({ records: [{ recordName: "foreign", deleted: true }] });
    if (options.badDelete === "conflict") return json({ records: [{ recordName, serverErrorCode: "CONFLICT" }] });
    if (options.badDelete === "missingAck") return json({ records: [{ recordName }] });
    return json({ records: [{ recordName, deleted: true }] });
  };
  const context = createContext({ Date: TestDate, Request, Response, Headers, AbortController, AbortSignal, TextEncoder, TextDecoder, Uint8Array, Buffer, setTimeout, clearTimeout, fetch: fetchStub, process: processState, console: { log: value => logs.push(JSON.parse(value)), error: value => logs.push(JSON.parse(value)) } });
  const modules = new Map();
  const cryptoExports = { ...crypto, createHash(algorithm, ...rest) {
    const real = crypto.createHash(algorithm, ...rest); let only = [];
    return { update(data, encoding) { real.update(data, encoding); only.push(Buffer.isBuffer(data) ? data : null); return this; }, digest(encoding) {
      if (!options.wrongFingerprint && algorithm === "sha256" && only.length === 1 && only[0]?.equals(fakeSPKI) && encoding === "hex") return fingerprint;
      return real.digest(encoding);
    } };
  } };
  async function moduleFor(specifier, parent) {
    if (modules.has(specifier)) return modules.get(specifier);
    let module;
    if (specifier.startsWith("node:")) {
      const exports = specifier === "node:fs/promises" ? fakeFS : specifier === "node:crypto" ? cryptoExports : specifier === "node:buffer" ? { Buffer } : specifier === "node:url" ? { fileURLToPath } : null;
      assert.ok(exports, "No other Node builtin or network capability is admitted.");
      module = new SyntheticModule(Object.keys(exports), function () { for (const [key, value] of Object.entries(exports)) this.setExport(key, value); }, { context, identifier: specifier });
    } else {
      let path;
      if (specifier.startsWith("/Users/alex/Documents/Echoes/gateway/src/")) path = resolve(sourceRoot, specifier.slice("/Users/alex/Documents/Echoes/gateway/src/".length));
      else path = resolve(dirname(parent), specifier);
      const child = relative(sourceRoot, path);
      assert.ok(!isAbsolute(child) && child !== ".." && !child.startsWith("../") && path.endsWith(".mjs"), "Only reviewed source modules are read.");
      if (modules.has(path)) return modules.get(path);
      const text = await readFile(path, "utf8"); sourceSHAs.set(path, createHash("sha256").update(text).digest("hex"));
      module = new SourceTextModule(text, { context, identifier: path }); modules.set(path, module);
    }
    modules.set(specifier, module); return module;
  }
  const main = new SourceTextModule(source, { context, identifier: operatorPath, initializeImportMeta(meta) { meta.url = pathToFileURL(operatorPath).href; } });
  await main.link((specifier, parent) => moduleFor(specifier, parent.identifier));
  await main.evaluate();
  const result = { exitCode: processState.exitCode, logs, simulatedKeyReads: keyReads };
  state.logs.push(...logs); state.exits.push(processState.exitCode);
  return result;
}

async function scenario(name, options, expectedRequests, success = false) {
  const state = fixture(options), outcome = await run(state);
  assert.equal(state.requests.length, expectedRequests, name);
  assert.equal(outcome.exitCode, success ? 0 : 1, name + ": " + JSON.stringify(outcome.logs));
  const receipt = state.files.get(operatorRoot + "/checkpoint-cleanup-receipt.json");
  assert.equal(outcome.logs.at(-1).status, success ? "own_checkpoint_absent" : "cleanup_refused_or_incomplete", name);
  if (success) { assert.ok(receipt?.synced); assert.equal(JSON.parse(receipt.bytes).notFoundVerified, true); }
  else assert.ok(!receipt?.synced);
  results.push({ name, simulatedRequests: [...state.requests], exitCode: outcome.exitCode, reportedCode: outcome.logs.at(-1).code ?? null, actualNetworkRequests: 0, actualPrivateKeyReads: 0 });
  return state;
}

await scenario("exact conditional delete and verified absence", {}, 3, true);
await scenario("already absent never deletes", { initiallyMissing: true }, 1, true);
for (const [name, options] of Object.entries({ "missing observation": { missingObservation: true }, "public observation": { publicObservation: true }, "symlink observation": { symlinkObservation: true }, "wrong original inventory": { wrongBootstrap: true }, "wrong simulated fingerprint": { wrongFingerprint: true } })) await scenario(name, options, 0);
for (const [name, options] of Object.entries({ "foreign lookup": { badLookup: true }, "changed record tag": { changedTag: true }, "changed checkpoint value": { changedValue: true }, "observation expires after lookup": { staleAfterLookup: true }, "lost initial lookup": { networkFailureAt: 1 } })) await scenario(name, options, 1);
for (const badDelete of ["http", "type", "json", "oversize", "brokenBody", "topError", "foreign", "conflict", "missingAck"]) await scenario("delete " + badDelete, { badDelete }, 2);
await scenario("lost delete response", { networkFailureAt: 2 }, 2);
await scenario("final lookup still present", { finalStillPresent: true }, 3);
await scenario("lost final lookup", { networkFailureAt: 3 }, 3);
for (const failSync of ["checkpoint-cleanup-attempt.json", "checkpoint-cleanup-request-1.json", "checkpoint-cleanup-request-2.json", "checkpoint-cleanup-receipt.json"]) {
  const state = await scenario("failed sync " + failSync, { failSync }, failSync.endsWith("attempt.json") || failSync.endsWith("request-1.json") ? 0 : failSync.endsWith("request-2.json") ? 1 : 3);
  const before = state.requests.length; const retry = await run(state);
  assert.equal(retry.exitCode, 1); assert.equal(retry.logs.at(-1).code, "EEXIST"); assert.equal(state.requests.length, before);
}
{
  const state = fixture(); const outcome = await run(state, { execute: false });
  assert.equal(outcome.exitCode, 0); assert.equal(state.reads.length, 0); assert.equal(state.writes.length, 0); assert.equal(state.requests.length, 0);
  results.push({ name: "default remains inactive", actualNetworkRequests: 0, actualPrivateKeyReads: 0 });
}
{
  const state = fixture(); const outcomes = await Promise.all([run(state), run(state)]);
  assert.deepEqual(outcomes.map(x => x.exitCode).sort(), [0, 1]); assert.equal(state.requests.length, 3);
  assert.equal(outcomes.filter(x => x.logs.at(-1).code === "EEXIST").length, 1);
  results.push({ name: "two executions share one exclusive attempt", simulatedRequests: [...state.requests], actualNetworkRequests: 0, actualPrivateKeyReads: 0 });
}
const expectedCodes = {
  "missing observation": "ENOENT", "public observation": "PRIVATE_OBSERVATION", "symlink observation": "PRIVATE_OBSERVATION",
  "wrong original inventory": "ORIGINAL_INVENTORY", "wrong simulated fingerprint": "EXISTING_KEY",
  "foreign lookup": "PUBLIC_RESPONSE", "changed record tag": "LIVE_CHECKPOINT_CHANGED", "changed checkpoint value": "LIVE_CHECKPOINT_CHANGED",
  "observation expires after lookup": "PUBLIC_UNAVAILABLE", "lost initial lookup": "PUBLIC_UNAVAILABLE",
  "delete http": "DELETE_RESPONSE", "delete type": "DELETE_RESPONSE", "delete json": "STEP_FAILED", "delete oversize": "DELETE_RESPONSE_LIMIT",
  "delete brokenBody": "ECONNRESET", "delete topError": "DELETE_UNCONFIRMED", "delete foreign": "DELETE_UNCONFIRMED",
  "delete conflict": "DELETE_UNCONFIRMED", "delete missingAck": "DELETE_UNCONFIRMED", "lost delete response": "ECONNRESET",
  "final lookup still present": "FINAL_NOT_FOUND_REQUIRED", "lost final lookup": "PUBLIC_UNAVAILABLE",
  "failed sync checkpoint-cleanup-attempt.json": "EIO", "failed sync checkpoint-cleanup-request-1.json": "PUBLIC_UNAVAILABLE",
  "failed sync checkpoint-cleanup-request-2.json": "EIO", "failed sync checkpoint-cleanup-receipt.json": "EIO",
};
for (const result of results) if (result.exitCode === 1) assert.equal(result.reportedCode, expectedCodes[result.name], result.name);
assert.equal(results.length, 30);
console.log(JSON.stringify({ schemaVersion: 1, operatorSHA256, testedScenarios: results.length, results, sourceSHA256: Object.fromEntries([...sourceSHAs].map(([path, sha]) => [relative(sourceRoot, path), sha])), limitations: ["In-memory filesystem and stubbed provider, not a durability or real CloudKit acceptance test.", "Fingerprint match is simulated for an unregistered ephemeral key; no real private key is read.", "The unchanged operator is evaluated in a VM with its real local client, signer and record validators; no dynamic imports or real fetch are provided."] }, null, 2));
