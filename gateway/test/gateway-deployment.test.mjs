import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { generateKeyPairSync, randomUUID, verify, createHash } from "node:crypto";
import { gatewayDeployment, gatewayEnvironmentHeader } from "../src/gateway-deployment.mjs";
import { bindGatewayDeployment } from "../src/gateway-deployment-storage.mjs";
import { gatewayAuthorityName, gatewayCheckpointName, isolatedGatewayScope } from "../src/gateway-trial-scope.mjs";
import { activeGatewayConfiguration, forwardGatewayRequest, handleAuthorityRequest, createGatewayRuntime, createGatewayLocalMaintenance } from "../src/gateway-runtime.mjs";
import { CloudKitPublicSigner, CloudKitDevelopmentSigner } from "../src/cloudkit-request.mjs";
import { maintenanceRuntimeFixture } from "./support/maintenance-runtime-fixture.mjs";
import { profileInput } from "./support/public-record-fixture.mjs";
import { avatarWorker } from "./support/workerd-image-harness.mjs";

function production(id = randomUUID()) { return { GATEWAY_MODE: "application", GATEWAY_ENVIRONMENT: "production", CLOUDKIT_ENVIRONMENT: "production", GATEWAY_DEPLOYMENT_ID: id, GATEWAY_EXPIRES_AT: "", CLOUDKIT_CONTAINER: "iCloud.mpvEcho.Echo" }; }
function developmentApplication(id = randomUUID()) { return { ...production(id), GATEWAY_ENVIRONMENT: "development", CLOUDKIT_ENVIRONMENT: "development" }; }
function sqlite(path = ":memory:") {
  const db = new DatabaseSync(path);
  const storage = { sql: { exec(sql, ...bindings) { const rows = db.prepare(sql).all(...bindings); return { toArray: () => rows }; } },
    transactionSync(action) { db.exec("BEGIN IMMEDIATE"); try { const value = action(); db.exec("COMMIT"); return value; } catch (error) { db.exec("ROLLBACK"); throw error; } } };
  return { db, storage, close: () => db.close() };
}
function incoming(environment, path = "/v1/auth/challenge") {
  const headers = { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2.17" };
  if (environment !== undefined) headers[gatewayEnvironmentHeader] = environment;
  const request = new Request("https://owned.invalid" + path, { method: "POST", headers, body: '{"purpose":"login"}' });
  Object.defineProperty(request, "cf", { value: { colo: "WAW" } }); return request;
}
test("Production requires explicit trusted mode, matching provider environment and isolated UUID; Development deadlines remain mandatory", async () => {
  const f = await maintenanceRuntimeFixture();
  try {
    const env = { ...f.env, ...production() }, active = activeGatewayConfiguration(env, f.clock());
    assert.equal(active.environment, "production"); assert.equal(active.deadline, null);
    assert.equal(activeGatewayConfiguration(f.env, f.clock()).environment, "development");
    for (const change of [{ GATEWAY_MODE: undefined }, { GATEWAY_MODE: "unknown" }, { GATEWAY_MODE: "development" },
      { GATEWAY_ENVIRONMENT: "development" }, { CLOUDKIT_ENVIRONMENT: "development" }, { GATEWAY_DEPLOYMENT_ID: "" },
      { GATEWAY_DEPLOYMENT_ID: "../other" }, { GATEWAY_DEPLOYMENT_ID: env.GATEWAY_DEPLOYMENT_ID.toUpperCase() },
      { GATEWAY_TRIAL_ID: randomUUID() }, { GATEWAY_EXPIRES_AT: f.env.GATEWAY_EXPIRES_AT }, { PUBLIC_RECORDS_ENABLED: "0" }]) assert.equal(activeGatewayConfiguration({ ...env, ...change }, f.clock()), null);
    for (const GATEWAY_EXPIRES_AT of [undefined, "", new Date(f.clock() - 1).toISOString(), new Date(f.clock() + 8 * 86400000).toISOString()])
      assert.equal(activeGatewayConfiguration({ ...f.env, GATEWAY_EXPIRES_AT }, f.clock()), null);
    assert.equal(activeGatewayConfiguration({ ...f.env, GATEWAY_DEPLOYMENT_ID: randomUUID() }, f.clock()), null);
  } finally { f.close(); }
});
test("same UUID cannot alias Development and Production authority/checkpoint; lifecycle never accepts Production", () => {
  const id = randomUUID(), app = production(id), dev = { GATEWAY_TRIAL_ID: id };
  assert.notEqual(gatewayAuthorityName(app), gatewayAuthorityName(dev));
  assert.notEqual(gatewayCheckpointName(app), gatewayCheckpointName(dev));
  assert.equal(isolatedGatewayScope({ ...app, GATEWAY_TRIAL_ID: id }), false);
  assert.equal(isolatedGatewayScope(app), false); assert.equal(isolatedGatewayScope(dev), true);
  assert.equal(gatewayDeployment({}).environment, "development");
});
test("ordinary Development is explicitly isolated from both trials and Production, without weakening trial expiry", async () => {
  const f = await maintenanceRuntimeFixture(), id = randomUUID();
  try {
    const app = developmentApplication(id), env = { ...f.env, ...app };
    const active = activeGatewayConfiguration(env, f.clock() + 60 * 86400000);
    assert.equal(active.mode, "application"); assert.equal(active.environment, "development");
    assert.equal(active.deadline, null); assert.equal(isolatedGatewayScope(env), false);
    assert.equal(activeGatewayConfiguration(f.env, f.clock() + 60 * 86400000), null);
    assert.equal(gatewayAuthorityName(app), `echoes-community-development-v1-${id}`);
    assert.equal(gatewayCheckpointName(app), `community-registry-checkpoint-development-v1-${id}`);
    for (const other of [production(id), { GATEWAY_TRIAL_ID: id }, {}]) {
      assert.notEqual(gatewayAuthorityName(app), gatewayAuthorityName(other));
      assert.notEqual(gatewayCheckpointName(app), gatewayCheckpointName(other));
    }
    // Existing Production addresses stay byte-for-byte compatible.
    assert.equal(gatewayAuthorityName(production(id)), `echoes-community-production-v1-${id}`);
    assert.equal(gatewayCheckpointName(production(id)), `community-registry-checkpoint-production-v1-${id}`);
    for (const change of [{ GATEWAY_MODE: undefined }, { CLOUDKIT_ENVIRONMENT: "production" },
      { GATEWAY_ENVIRONMENT: "production" }, { GATEWAY_ENVIRONMENT: "Development", CLOUDKIT_ENVIRONMENT: "Development" },
      { GATEWAY_TRIAL_ID: id }, { GATEWAY_EXPIRES_AT: f.env.GATEWAY_EXPIRES_AT }])
      assert.equal(activeGatewayConfiguration({ ...env, ...change }, f.clock()), null);
  } finally { f.close(); }
});
test("ordinary Development refuses a nonempty trial database and persists its own binding across restart", () => {
  const trial = sqlite(), fresh = sqlite(), app = developmentApplication();
  try {
    trial.db.exec("CREATE TABLE retained_fence(value TEXT); INSERT INTO retained_fence VALUES('erased')");
    assert.throws(() => bindGatewayDeployment(trial.storage, app));
    assert.equal(trial.db.prepare("SELECT value FROM retained_fence").get().value, "erased");
    bindGatewayDeployment(fresh.storage, app);
    const before = fresh.db.prepare("SELECT * FROM gateway_deployment_v1").all();
    bindGatewayDeployment(fresh.storage, app, { initialize: false });
    for (const env of [production(app.GATEWAY_DEPLOYMENT_ID), developmentApplication(),
      { CLOUDKIT_CONTAINER: app.CLOUDKIT_CONTAINER, GATEWAY_TRIAL_ID: app.GATEWAY_DEPLOYMENT_ID }])
      assert.throws(() => bindGatewayDeployment(fresh.storage, env));
    assert.deepEqual(fresh.db.prepare("SELECT * FROM gateway_deployment_v1").all(), before);
  } finally { trial.close(); fresh.close(); }
});
test("signer binds signature to the trusted public environment and legacy probe still refuses Production", async () => {
  const keys = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  const config = { container: "iCloud.mpvEcho.Echo", environment: "production", keyID: "synthetic", privateKeyPEM: keys.privateKey.export({ format: "pem", type: "pkcs8" }) };
  assert.throws(() => new CloudKitDevelopmentSigner(config));
  for (const environment of ["development", "production"]) {
    const request = new CloudKitPublicSigner({ ...config, environment }).request("records/lookup", { records: [] });
    const path = `/database/1/iCloud.mpvEcho.Echo/${environment}/public/records/lookup`;
    assert.equal(new URL(request.url).pathname, path);
    const digest = createHash("sha256").update(await request.text()).digest("base64");
    const message = request.headers.get("X-Apple-CloudKit-Request-ISO8601Date") + ":" + digest + ":" + path;
    assert.equal(verify("sha256", Buffer.from(message), keys.publicKey, Buffer.from(request.headers.get("X-Apple-CloudKit-Request-SignatureV1"), "base64")), true);
    assert.throws(() => new CloudKitPublicSigner({ ...config, environment }).request("private/records/lookup", {}));
  }
  for (const environment of [undefined, "Production", "private", "production/private", "../production"]) assert.throws(() => new CloudKitPublicSigner({ ...config, environment }));
});
test("SQLite binding survives restart and refuses cross-environment, cross-scope or missing-row recovery without modifying state", () => {
  const f = sqlite(), app = production(), dev = { GATEWAY_ENVIRONMENT: "development", CLOUDKIT_ENVIRONMENT: "development", CLOUDKIT_CONTAINER: "iCloud.mpvEcho.Echo" };
  try {
    bindGatewayDeployment(f.storage, app); const before = f.db.prepare("SELECT * FROM gateway_deployment_v1").all();
    bindGatewayDeployment(f.storage, { ...app }); bindGatewayDeployment(f.storage, app, { initialize: false });
    for (const env of [dev, production(), { ...app, CLOUDKIT_CONTAINER: "iCloud.other" }]) assert.throws(() => bindGatewayDeployment(f.storage, env));
    assert.deepEqual(f.db.prepare("SELECT * FROM gateway_deployment_v1").all(), before);
    f.db.exec("DELETE FROM gateway_deployment_v1");
    assert.throws(() => bindGatewayDeployment(f.storage, app));
    assert.equal(f.db.prepare("SELECT COUNT(*) AS n FROM gateway_deployment_v1").get().n, 0);
  } finally { f.close(); }
});
test("Production cannot adopt any legacy nonempty database; Development migration preserves its prior state", () => {
  const f = sqlite();
  try {
    f.db.exec("CREATE TABLE retained_fence(value TEXT); INSERT INTO retained_fence VALUES('erased')");
    assert.throws(() => bindGatewayDeployment(f.storage, production()));
    assert.equal(f.db.prepare("SELECT COUNT(*) AS n FROM sqlite_master WHERE name='gateway_deployment_v1'").get().n, 0);
    const dev = { CLOUDKIT_CONTAINER: "iCloud.mpvEcho.Echo" }; bindGatewayDeployment(f.storage, dev);
    assert.equal(f.db.prepare("SELECT value FROM retained_fence").get().value, "erased");
    assert.throws(() => bindGatewayDeployment(f.storage, { ...dev, GATEWAY_TRIAL_ID: randomUUID() }));
  } finally { f.close(); }
});
test("edge rejects missing, duplicate or wrong environment before accessing a Durable Object on every native route family", async () => {
  const f = await maintenanceRuntimeFixture(); const before = f.counts(); let calls = 0;
  try {
    for (const env of [f.env, { ...f.env, ...production() }, { ...f.env, ...developmentApplication() }]) {
      env.COMMUNITY_AUTHORITY = { idFromName() { calls++; throw new Error("must not dispatch"); } };
      for (const path of ["/v1/auth/challenge", "/v1/account/deletion/status", "/v1/community/config", "/v1/community/avatar/read", "/v1/community/avatar/upload", "/v1/community/avatar/preview", "/v1/community/avatar/report", "/v1/moderation/avatar/queue", "/v1/moderation/reports/queue", "/v1/moderation/avatar-reports/queue"])
        for (const value of [undefined, "other", env.GATEWAY_ENVIRONMENT === "development" ? "production" : "development", "Development", "development, production"]) {
          const response = await forwardGatewayRequest(incoming(value, path), env, { clock: f.clock });
          assert.equal(response.status, 409); assert.equal((await response.json()).error, "ENVIRONMENT_MISMATCH");
        }
    }
    assert.equal(calls, 0); assert.deepEqual(f.counts(), before);
  } finally { f.close(); }
});
test("edge preserves trusted environment and rejects an independently forged DO envelope before runtime handling", async () => {
  const f = await maintenanceRuntimeFixture();
  try {
    for (const env of [f.env, { ...f.env, ...production() }, { ...f.env, ...developmentApplication() }]) {
      const config = activeGatewayConfiguration(env, f.clock()); let handled = 0, seen;
      const runtime = { handle(request) { handled++; seen = request; return Response.json({ protocolVersion: 1, accepted: true }); } };
      env.COMMUNITY_AUTHORITY = { idFromName(name) { assert.equal(name, config.authorityName); return "expected"; }, get(id) { return { fetch(request) { return handleAuthorityRequest(request, { runtime, env, objectID: id, clock: f.clock }); } }; } };
      const response = await forwardGatewayRequest(incoming(config.environment), env, { clock: f.clock });
      assert.equal(response.status, 200); assert.equal(handled, 1); assert.equal(seen.headers.get(gatewayEnvironmentHeader), config.environment);
      for (const value of [undefined, "other"]) {
        const headers = new Headers(seen.headers); if (value) headers.set(gatewayEnvironmentHeader, value); else headers.delete(gatewayEnvironmentHeader);
        assert.equal((await handleAuthorityRequest(new Request(seen.url, { method: "POST", headers, body: "{}" }), { runtime, env, objectID: "expected", clock: f.clock })).status, 409);
      }
      assert.equal(handled, 1);
    }
  } finally { f.close(); }
});
test("Production Runtime performs only synthetic Production public record/checkpoint traffic; a late environment change suppresses subsequent writes", async () => {
  const env = production(), checkpointName = gatewayCheckpointName(env);
  const f = await maintenanceRuntimeFixture({ environment: "production", checkpointName, beforeInitialize: storage => bindGatewayDeployment(storage, env) });
  try {
    const runtime = f.activate(env); const record = await runtime.publicRecords.write(profileInput(f.signedIn));
    assert.equal(record.fields.name.value, "Maja");
    const restarted = createGatewayRuntime(f.storage, f.env, { clock: f.clock, fetchImplementation: (...args) => f.model.fetch(...args) });
    assert.ok(restarted.publicRecords); const before = f.model.requests.length;
    f.model.afterCheckpoint = () => { f.env.CLOUDKIT_ENVIRONMENT = "development"; };
    await assert.rejects(runtime.publicRecords.write(profileInput(f.signedIn, "Inne")));
    assert.equal(f.model.requests.length, before);
    assert.throws(() => createGatewayLocalMaintenance(f.storage, { clock: f.clock, env: { ...f.env, ...production() } }));
  } finally { f.close(); }
});
test("ordinary Development uses only its own synthetic CloudKit checkpoint and rejects a later deployment change", async () => {
  const env = developmentApplication(), checkpointName = gatewayCheckpointName(env);
  const f = await maintenanceRuntimeFixture({ checkpointName, beforeInitialize: storage => bindGatewayDeployment(storage, env) });
  try {
    const runtime = f.activate(env);
    assert.equal((await runtime.publicRecords.write(profileInput(f.signedIn))).fields.name.value, "Maja");
    const restarted = createGatewayRuntime(f.storage, f.env, { clock: f.clock, fetchImplementation: (...args) => f.model.fetch(...args) });
    assert.ok(restarted.publicRecords);
    for (const call of f.model.checkpointRequests) {
      const names = call.body.records?.map(r => r.recordName) ?? call.body.operations.map(o => o.record.recordName);
      assert.deepEqual(names, [checkpointName]);
    }
    const before = f.model.requests.length;
    f.model.afterCheckpoint = () => { f.env.GATEWAY_DEPLOYMENT_ID = randomUUID(); };
    await assert.rejects(runtime.publicRecords.write(profileInput(f.signedIn, "Inne")));
    assert.equal(f.model.requests.length, before);
  } finally { f.close(); }
});
test("actual workerd lifecycle wrapper cannot be repurposed as a Production deployment", { timeout: 30000 }, async () => {
  const f = await maintenanceRuntimeFixture(); let worker;
  try {
    worker = await avatarWorker({ lifecycleEntry: true, envBindings: { ...f.env, ...production() } });
    const response = await fetch(worker.origin + "/v1/auth/challenge", { method: "POST", headers: { "Content-Type": "application/json", "X-Echoes-Environment": "production" }, body: '{"purpose":"login"}' });
    assert.equal(response.status, 503); assert.equal((await response.json()).error, "GATEWAY_DISABLED");
    assert.deepEqual((await (await fetch(worker.origin + "/__tables")).json()).tables, []);
  } finally { if (worker) await worker.stop(); f.close(); }
});

for (const environment of ["production", "development"]) test("actual workerd composes the isolated " + environment + " application Runtime and binding but refuses a challenge when provider outbound is denied", { timeout: 30000 }, async () => {
  const f = await maintenanceRuntimeFixture(); let worker;
  try {
    const env = { ...f.env, ...(environment === "production" ? production() : developmentApplication()) };
    worker = await avatarWorker({ deploymentEntry: true, envBindings: env });
    const response = await fetch(worker.origin + "/v1/auth/challenge", { method: "POST", headers: { "Content-Type": "application/json", "X-Echoes-Environment": environment }, body: '{"purpose":"login"}' });
    assert.equal(response.status, 503); assert.equal((await response.json()).error, "PUBLIC_UNAVAILABLE");
    const result = await (await fetch(worker.origin + "/__binding")).json();
    assert.deepEqual(result.bindings, [{ version: 1, container: "iCloud.mpvEcho.Echo", environment, mode: "application", authority: gatewayAuthorityName(env), checkpoint: gatewayCheckpointName(env) }]);
    assert.equal((await fetch(worker.origin + "/__limitseed")).status, 200);
    const admitted = await fetch(worker.origin + "/v1/auth/login", { method: "POST", headers: { "Content-Type": "application/json", "X-Echoes-Environment": environment }, body: "{}" });
    assert.notEqual(admitted.status, 429); // Provider IO is still denied by the harness.
    const budgets = await (await fetch(worker.origin + "/__limits")).json();
    assert.deepEqual(budgets.rows, [{ requests: 301, heavy: 301 }]);
    const wrong = await fetch(worker.origin + "/v1/auth/challenge", { method: "POST", headers: { "X-Echoes-Environment": environment === "production" ? "development" : "production" }, body: "{}" });
    assert.equal(wrong.status, 409); assert.equal((await wrong.json()).error, "ENVIRONMENT_MISMATCH");
  } finally { if (worker) await worker.stop(); f.close(); }
});
test("mutating the accepted Development deadline closes the existing Runtime instead of silently extending it", async () => {
  const f = await maintenanceRuntimeFixture();
  try {
    const runtime = f.activate(), before = f.counts();
    f.env.GATEWAY_EXPIRES_AT = new Date(f.clock() + 7 * 86400000).toISOString();
    await assert.rejects(runtime.publicRecords.write(profileInput(f.signedIn)));
    assert.deepEqual(f.counts(), before);
    const freshRuntime = f.activate();
    assert.equal((await freshRuntime.publicRecords.write(profileInput(f.signedIn))).fields.name.value, "Maja");
  } finally { f.close(); }
});

test("file-backed binding remains authoritative after closing and reopening SQLite", () => {
  const directory = mkdtempSync(join(tmpdir(), "echoes-deployment-test-")), path = join(directory, "state.sqlite"), env = production();
  let f = sqlite(path);
  try {
    bindGatewayDeployment(f.storage, env); const before = f.db.prepare("SELECT binding FROM gateway_deployment_v1").get().binding;
    f.close(); f = sqlite(path);
    bindGatewayDeployment(f.storage, env, { initialize: false });
    assert.throws(() => bindGatewayDeployment(f.storage, production()));
    assert.throws(() => bindGatewayDeployment(f.storage, { CLOUDKIT_CONTAINER: "iCloud.mpvEcho.Echo" }));
    assert.equal(f.db.prepare("SELECT binding FROM gateway_deployment_v1").get().binding, before);
  } finally { f.close(); rmSync(directory, { recursive: true, force: true }); }
});

test("legacy Development local cleanup can bind after expiry without any provider keys; Production cannot initialize through cleanup", async () => {
  const f = await maintenanceRuntimeFixture();
  try {
    f.env.GATEWAY_EXPIRES_AT = new Date(f.clock() - 1).toISOString();
    for (const key of ["CLOUDKIT_PRIVATE_KEY", "APPLE_SIGNIN_PRIVATE_KEY", "REFRESH_KEYS_JSON", "RENEWAL_KEYS_JSON", "REQUEST_BUDGET_KEY"]) delete f.env[key];
    const before = f.counts();
    await createGatewayLocalMaintenance(f.storage, { clock: f.clock, env: f.env }).alarm();
    assert.equal(JSON.parse(f.db.prepare("SELECT binding FROM gateway_deployment_v1").get().binding).environment, "development");
    assert.deepEqual(f.counts(), before);
    const empty = sqlite(); try { assert.throws(() => createGatewayLocalMaintenance(empty.storage, { clock: f.clock, env: production() })); } finally { empty.close(); }
  } finally { f.close(); }
});
