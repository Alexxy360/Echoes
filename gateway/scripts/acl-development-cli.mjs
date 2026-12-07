import { DatabaseSync } from "node:sqlite";
import { createPrivateKey, createPublicKey } from "node:crypto";
import { mkdtemp, open, lstat } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { digest, plain, validTag } from "../src/public-record-schema.mjs";
import { CloudKitDevelopmentSigner } from "../src/cloudkit-request.mjs";
import { retiredDiagnosticKey } from "./community-protocol-cli.mjs";
import { readProtocolPrivateFile, ensureProtocolParent, publishProtocolPrivateJSON, requireProtocolFileAbsent, CommunityProtocolCLIError } from "./community-protocol-files.mjs";
import { makeACLPlan, verifyACLPlan, aclScope, aclTargets, exact, isHash, isACLWindow, aclDevicePlan, verifyACLSeedReceipt,
  aclNativeReportAccepted, aclSeedReceiptHash, aclSchemaMarker, ACLDevelopmentError, deny } from "./acl-development-plan.mjs";
import { ACLDevelopmentTransport } from "./acl-development-transport.mjs";
import { aclNativeObservationsComplete, aclObservationReceipt } from "./acl-observation-plan.mjs";

const parse = file => { try { return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(file.bytes)); } catch { deny("ACL_FILE"); } };
async function exists(path) { try { await lstat(path); return true; } catch (e) { if (e.code === "ENOENT") return false; throw e; } }
async function readOptional(directory, name) { return await exists(join(directory, name)) ? parse(readProtocolPrivateFile(join(directory, name), 65536)) : null; }
async function writeRaw(path, bytes) { const handle = await open(path, "wx", 0o600); try { await handle.writeFile(bytes); await handle.sync(); } finally { await handle.close(); } }
function permitFor(value, prepared, command, now) {
  const mode = value?.window?.mode;
  if (!exact(value, ["schemaVersion", "purpose", "scope", "planSHA256", "window", "keyID", "publicKeySHA256", "serviceIdentitySHA256", "identityModel"]) ||
      value.schemaVersion !== 1 || value.purpose !== prepared.plan.purpose || !exact(value.scope, Object.keys(aclScope)) ||
      Object.entries(aclScope).some(([k,v]) => value.scope[k] !== v) || value.planSHA256 !== prepared.sha256 ||
      value.identityModel !== "individual-owner-administrator-v1" || !["full", "cleanup"].includes(mode) || !isACLWindow(value.window, mode) ||
      command !== "cleanup" && mode !== "full" || !Number.isSafeInteger(now) || now < value.window.issuedAt || now >= value.window.expiresAt ||
      !isHash(value.serviceIdentitySHA256) || !isHash(value.publicKeySHA256) || value.publicKeySHA256 === retiredDiagnosticKey.publicKeySHA256 ||
      typeof value.keyID !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(value.keyID) || value.keyID === retiredDiagnosticKey.keyID) deny("ACL_PERMIT");
  return value;
}
function recordsFor(body, names) {
  if (!plain(body) || body.serverErrorCode || !Array.isArray(body.records) || body.records.length !== names.length) deny("ACL_RESPONSE");
  const map = new Map();
  for (const record of body.records) {
    if (!plain(record) || !names.includes(record.recordName) || map.has(record.recordName)) deny("ACL_RESPONSE");
    map.set(record.recordName, record);
  }
  return names.map(name => map.get(name));
}
const absent = r => r.serverErrorCode === "NOT_FOUND";
function ownRecord(record, target, versions = [target.marker]) {
  const fields = record.fields;
  return !record.serverErrorCode && record.deleted !== true && record.recordType === target.recordType && validTag(record.recordChangeTag) &&
    exact(fields, ["schemaVersion"]) && plain(fields.schemaVersion) && Object.keys(fields.schemaVersion).every(k => ["value", "type"].includes(k)) &&
    [undefined, "INT64"].includes(fields.schemaVersion.type) && versions.includes(fields.schemaVersion.value);
}
/** Local-only command with private durable phase/budget markers and an exclusive SQLite process lease. */
export async function aclDevelopmentCommand(args, { env = process.env, clock = Date.now, monotonic = () => performance.now(), fetchImplementation = fetch,
  signal, onActivation = () => {} } = {}) {
  let lease, transport, watcher, removeAbort, started = false;
  try {
    if (!Array.isArray(args) || args.some(v => typeof v !== "string")) deny("ACL_USAGE");
    const [command, directory, expectedSHA, permitPath, keyPath, sdkPath] = args;
    if (command === "prepare" && args.length === 3) {
      await ensureProtocolParent(directory);
      const schema = readProtocolPrivateFile(expectedSHA, 65536), prepared = makeACLPlan(new TextDecoder("utf-8", { fatal: true }).decode(schema.bytes));
      const root = await mkdtemp(join(directory, "echoes-ordinary-acl-"));
      await writeRaw(join(root, "schema.ckdb"), schema.bytes); await writeRaw(join(root, "lease.sqlite"), Buffer.alloc(0));
      lease = new DatabaseSync(join(root, "lease.sqlite")); lease.exec("CREATE TABLE gate(id INTEGER PRIMARY KEY CHECK(id=1)); INSERT INTO gate VALUES(1)"); lease.close(); lease = undefined;
      await publishProtocolPrivateJSON(join(root, "inventory.json"), prepared);
      return { status: "prepared", directory: root, planSHA256: prepared.sha256, scope: prepared.plan.scope, targets: aclTargets(prepared.plan), networkRequests: 0, windowActivated: false };
    }
    if (!(command === "inspect" && args.length === 3 || command === "seed" && args.length === 5 || ["finish", "observe"].includes(command) && args.length === 6 || command === "cleanup" && args.length === 5) || !isHash(expectedSHA)) deny("ACL_USAGE");
    if (command !== "inspect" && env.ECHOES_ALLOW_ORDINARY_ACL_DEVELOPMENT !== "1") deny("ACL_DISABLED");
    await ensureProtocolParent(directory);
    readProtocolPrivateFile(join(directory, "lease.sqlite"), 65536);
    lease = new DatabaseSync(join(directory, "lease.sqlite")); lease.exec("PRAGMA busy_timeout=0; PRAGMA trusted_schema=OFF;");
    try { lease.exec("BEGIN IMMEDIATE"); } catch { deny("ACL_BUSY"); }
    const prepared = verifyACLPlan(parse(readProtocolPrivateFile(join(directory, "inventory.json"), 16384)));
    if (prepared.sha256 !== expectedSHA || readProtocolPrivateFile(join(directory, "schema.ckdb"), 65536).sha256 !== prepared.plan.schemaSHA256) deny("ACL_PLAN");
    const targets = aclTargets(prepared.plan), all = targets.flatMap(t => [{ ...t, recordName: t.existingRecordName, seed: true, marker: aclSchemaMarker(prepared.plan) }, { ...t, recordName: t.newRecordName, seed: false, marker: aclSchemaMarker(prepared.plan) }]);
    if (command === "inspect") return { status: "inspected", planSHA256: expectedSHA, scope: prepared.plan.scope, seedAttempted: await exists(join(directory, "seed-attempt.json")), seedConfirmed: await exists(join(directory, "seed-receipt.json")), networkRequests: 0, windowActivated: false };
    const permitFile = readProtocolPrivateFile(permitPath, 8192), permit = permitFor(parse(permitFile), prepared, command, clock());
    if (command !== "seed" && !await exists(join(directory, "seed-attempt.json"))) deny("ACL_STATE");
    const seedReceipt = ["finish", "observe"].includes(command) ? verifyACLSeedReceipt(parse(readProtocolPrivateFile(join(directory, "seed-receipt.json"), 16384)), prepared) : null;
    if (seedReceipt && (JSON.stringify(seedReceipt.window) !== JSON.stringify(permit.window) || seedReceipt.permitSHA256 !== permitFile.sha256 || seedReceipt.keyID !== permit.keyID || seedReceipt.publicKeySHA256 !== permit.publicKeySHA256)) deny("ACL_PERMIT");
    const observation = command === "observe" ? parse(readProtocolPrivateFile(sdkPath, 65536)) : null;
    const nativeAccepted = command === "finish" ? aclNativeReportAccepted(parse(readProtocolPrivateFile(sdkPath, 65536)), prepared, seedReceipt) :
      command === "observe" ? aclNativeObservationsComplete(observation, prepared, seedReceipt, permit.serviceIdentitySHA256) : false;
    const participant = observation?.devicePlan.participant;
    if (participant === "B") {
      const a = await readOptional(directory, "observation-A.json");
      if (!a || a.observationAccepted !== true || a.planSHA256 !== expectedSHA || a.seedReceiptSHA256 !== aclSeedReceiptHash(seedReceipt) || a.accountIdentitySHA256 === observation.devicePlan.expectedAccountSHA256) deny("ACL_OBSERVATION_PAIR");
    }
    const actionName = command === "cleanup" ? "cleanup-attempt-" + permit.window.id + ".json" : command === "observe" ? "observe-" + participant + "-attempt.json" : command + "-attempt.json";
    requireProtocolFileAbsent(join(directory, actionName));
    const keyFile = readProtocolPrivateFile(keyPath, 8192); let signer;
    try {
      const pem = new TextDecoder("utf-8", { fatal: true }).decode(keyFile.bytes), key = createPrivateKey(pem);
      if (digest(createPublicKey(key).export({ type: "spki", format: "der" })) !== permit.publicKeySHA256) deny("ACL_KEY");
      signer = new CloudKitDevelopmentSigner({ container: aclScope.container, environment: "development", keyID: permit.keyID, privateKeyPEM: pem });
    } catch { deny("ACL_KEY"); } finally { keyFile.bytes.fill(0); }
    const controller = new AbortController(), first = clock(), tick = monotonic(); let last = first, calls = 0;
    const authorized = () => { try {
      const now = clock(), elapsed = monotonic() - tick, current = readProtocolPrivateFile(permitPath, 8192);
      const valid = !signal?.aborted && !controller.signal.aborted && env.ECHOES_ALLOW_ORDINARY_ACL_DEVELOPMENT === "1" &&
        current.sha256 === permitFile.sha256 && current.identity === permitFile.identity && Number.isSafeInteger(now) && now >= first && now >= last &&
        now >= permit.window.issuedAt && now < permit.window.expiresAt && Number.isFinite(elapsed) && elapsed >= 0 && elapsed < permit.window.expiresAt - first;
      last = Math.max(last, now); return valid;
    } catch { return false; } };
    const check = () => { if (!authorized()) deny("ACL_INACTIVE"); };
    check(); const abort = () => controller.abort(); signal?.addEventListener("abort", abort, { once: true }); removeAbort = () => signal?.removeEventListener("abort", abort);
    watcher = setInterval(() => { if (!authorized()) controller.abort(); }, 250); watcher.unref();
    await publishProtocolPrivateJSON(join(directory, actionName), { planSHA256: expectedSHA, window: permit.window, permitSHA256: permitFile.sha256 });
    onActivation(permit.window);
    transport = new ACLDevelopmentTransport({ prepared, signer, fetchImplementation, clock, isEnabled: authorized });
    const request = async (operation, payload) => {
      check(); if (calls >= 3) deny("ACL_LIMIT");
      const limit = permit.window.mode === "full" ? 9 : 3; let next = 1;
      while (next <= limit && await exists(join(directory, "request-" + permit.window.id + "-" + next + ".json"))) next++;
      if (next > limit) deny("ACL_LIMIT");
      await publishProtocolPrivateJSON(join(directory, "request-" + permit.window.id + "-" + next + ".json"), { planSHA256: expectedSHA, operation, payloadSHA256: digest(JSON.stringify(payload)) });
      check(); calls++; started = true;
      const body = await transport.request(operation, payload, { signal: controller.signal }); check(); return body;
    };
    const lookup = async (items, metadata = false) => recordsFor(await request("records/lookup", { records: items.map(r => ({ recordName: r.recordName })), ...(metadata ? { desiredKeys: [] } : {}) }), items.map(r => r.recordName));
    if (command === "seed") {
      const initial = await lookup(all, true);
      if (initial.some(r => !absent(r))) deny("ACL_COLLISION");
      await publishProtocolPrivateJSON(join(directory, "preflight-absent.json"), { planSHA256: expectedSHA, names: all.map(r => r.recordName) });
      const seeds = all.filter(t => t.seed);
      await publishProtocolPrivateJSON(join(directory, "create-issued.json"), { planSHA256: expectedSHA, names: seeds.map(r => r.recordName) });
      const created = recordsFor(await request("records/modify", { atomic: false, operations: seeds.map(t => ({ operationType: "create", record: { recordName: t.recordName, recordType: t.recordType, fields: { schemaVersion: { type: "INT64", value: aclSchemaMarker(prepared.plan) } } } })) }), seeds.map(r => r.recordName));
      await publishProtocolPrivateJSON(join(directory, "create-results.json"), { planSHA256: expectedSHA, blockedNames: created.filter(r => r.serverErrorCode === "EXISTS").map(r => r.recordName) });
      if (created.some((r,i) => !ownRecord(r, seeds[i]))) deny("ACL_SEED");
      const read = await lookup(seeds);
      if (read.some((r,i) => !ownRecord(r, seeds[i]) || r.recordChangeTag !== created[i].recordChangeTag)) deny("ACL_SEED");
      const receipt = { schemaVersion: 1, planSHA256: expectedSHA, runID: prepared.plan.runID, schemaSHA256: prepared.plan.schemaSHA256, window: permit.window,
        permitSHA256: permitFile.sha256, keyID: permit.keyID, publicKeySHA256: permit.publicKeySHA256,
        seeds: read.map(r => ({ recordName: r.recordName, recordType: r.recordType, recordChangeTag: r.recordChangeTag })) };
      verifyACLSeedReceipt(receipt, prepared); check();
      await publishProtocolPrivateJSON(join(directory, "seed-receipt.json"), receipt);
      const device = aclDevicePlan(prepared, receipt, permit.serviceIdentitySHA256);
      await publishProtocolPrivateJSON(join(directory, "sdk-enabled.json"), { planSHA256: expectedSHA, seedReceiptSHA256: aclSeedReceiptHash(receipt) });
      await publishProtocolPrivateJSON(join(directory, "EchoesCloudKitACLProbe.json"), device); check();
      await transport.waitForPendingOperations();
      return { status: "seed_verified", planSHA256: expectedSHA, seedReceiptSHA256: aclSeedReceiptHash(receipt), seedCount: 12, networkRequests: calls, devicePlanFile: join(directory, "EchoesCloudKitACLProbe.json") };
    }
    const preflight = await readOptional(directory, "preflight-absent.json"), issued = await readOptional(directory, "create-issued.json"), outcome = await readOptional(directory, "create-results.json"), sdk = await readOptional(directory, "sdk-enabled.json");
    if (!preflight || !issued) {
      if (preflight || issued || sdk || ["finish", "observe"].includes(command)) deny("ACL_STATE");
      return { status: "no_create_issued", networkRequests: 0, aclAccepted: false, cleanupVerified: true };
    }
    if (!exact(preflight, ["planSHA256", "names"]) || preflight.planSHA256 !== expectedSHA || JSON.stringify(preflight.names) !== JSON.stringify(all.map(t => t.recordName)) ||
        !exact(issued, ["planSHA256", "names"]) || issued.planSHA256 !== expectedSHA || JSON.stringify(issued.names) !== JSON.stringify(all.filter(t => t.seed).map(t => t.recordName)) ||
        outcome && (!exact(outcome, ["planSHA256", "blockedNames"]) || outcome.planSHA256 !== expectedSHA || !Array.isArray(outcome.blockedNames) || new Set(outcome.blockedNames).size !== outcome.blockedNames.length || outcome.blockedNames.some(n => !issued.names.includes(n))) ||
        sdk && (!exact(sdk, ["planSHA256", "seedReceiptSHA256"]) || sdk.planSHA256 !== expectedSHA || !isHash(sdk.seedReceiptSHA256))) deny("ACL_STATE");
    if (sdk) { const saved = verifyACLSeedReceipt(parse(readProtocolPrivateFile(join(directory, "seed-receipt.json"), 16384)), prepared); if (sdk.seedReceiptSHA256 !== aclSeedReceiptHash(saved)) deny("ACL_STATE"); }
    const blocked = outcome?.blockedNames ?? [], eligible = all.filter(t => (t.seed || sdk !== null) && !blocked.includes(t.recordName));
    if (command === "observe" && (!sdk || eligible.length !== 24 || blocked.length !== 0)) deny("ACL_STATE");
    if (!eligible.length) return { status: "cleanup_verified", planSHA256: expectedSHA, networkRequests: 0, aclAccepted: false, cleanupVerified: true, checkedAbsentNames: [], skippedExistingNames: blocked };
    const current = await lookup(eligible);
    if (command === "observe") {
      const result = aclObservationReceipt(observation, current, prepared, seedReceipt, permit.serviceIdentitySHA256);
      await transport.waitForPendingOperations(); check();
      await publishProtocolPrivateJSON(join(directory, "observation-" + participant + ".json"), result);
      return { status: "observed", ...result, networkRequests: calls };
    }
    const unchanged = command === "finish" && current.every((r,i) => eligible[i].seed ? ownRecord(r, eligible[i]) && r.recordChangeTag === seedReceipt.seeds.find(s => s.recordName === r.recordName)?.recordChangeTag : absent(r));
    if (current.some((r,i) => !absent(r) && !ownRecord(r, eligible[i], [eligible[i].marker, eligible[i].marker + 1]))) deny("ACL_FOREIGN_RECORD");
    await publishProtocolPrivateJSON(join(directory, "post-" + command + "-" + permit.window.id + ".json"), { planSHA256: expectedSHA, nativeAccepted, unchanged, presentNames: current.filter(r => !absent(r)).map(r => r.recordName), skippedExistingNames: blocked });
    const present = current.filter(r => !absent(r));
    if (present.length) {
      const deleted = recordsFor(await request("records/modify", { atomic: false, operations: present.map(r => ({ operationType: "delete", record: { recordName: r.recordName, recordType: r.recordType, recordChangeTag: r.recordChangeTag } })) }), present.map(r => r.recordName));
      if (deleted.some(r => r.deleted !== true && !absent(r))) deny("ACL_CLEANUP");
    }
    const after = await lookup(eligible);
    if (after.some(r => !absent(r))) deny("ACL_CLEANUP");
    await transport.waitForPendingOperations(); check();
    const result = { status: "cleanup_verified", planSHA256: expectedSHA, window: permit.window, networkRequests: calls,
      aclAccepted: nativeAccepted && unchanged && blocked.length === 0, cleanupVerified: true, checkedAbsentNames: eligible.map(r => r.recordName), skippedExistingNames: blocked };
    await publishProtocolPrivateJSON(join(directory, "result-" + command + "-" + permit.window.id + ".json"), result); return result;
  } catch (error) {
    const safe = error instanceof ACLDevelopmentError || error instanceof CommunityProtocolCLIError ? error : new ACLDevelopmentError();
    safe.networkMayHaveStarted = started; throw safe;
  } finally {
    clearInterval(watcher); removeAbort?.();
    if (lease) { try { lease.exec("ROLLBACK"); } catch {} lease.close(); }
  }
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const controller = new AbortController(), abort = () => controller.abort(); let watchdog;
  process.on("SIGINT", abort); process.on("SIGTERM", abort);
  try {
    const result = await aclDevelopmentCommand(process.argv.slice(2), { signal: controller.signal, onActivation(window) {
      watchdog = setTimeout(() => { process.stderr.write('{"status":"incomplete","errorCode":"ACL_DRAIN_DEADLINE"}\n'); process.exit(3); }, Math.max(0, window.expiresAt - Date.now()) + 8000);
    } });
    process.stdout.write(JSON.stringify(result) + "\n"); process.exit(process.argv[2] === "finish" && !result.aclAccepted || process.argv[2] === "observe" && !result.observationAccepted ? 3 : 0);
  } catch (error) {
    process.stderr.write(JSON.stringify({ status: error.networkMayHaveStarted ? "incomplete" : "refused", errorCode: error.code ?? "ACL_CONFIGURATION" }) + "\n"); process.exit(error.networkMayHaveStarted ? 3 : 2);
  } finally { clearTimeout(watchdog); process.off("SIGINT", abort); process.off("SIGTERM", abort); }
}
