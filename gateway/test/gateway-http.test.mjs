import assert from "node:assert/strict";
import { test } from "node:test";
import { generateKeyPairSync, randomBytes, randomUUID } from "node:crypto";
import { RenewalProofs } from "../src/renewal-proofs.mjs";
import { RefreshCredentialVault } from "../src/refresh-credential-vault.mjs";
import { createGatewayRuntime, createGatewayLocalMaintenance, activeGatewayConfiguration, authorityName,
  forwardGatewayRequest, handleAuthorityRequest } from "../src/gateway-runtime.mjs";
import { gatewayAuthorityName } from "../src/gateway-trial-scope.mjs";
import { createGatewayHTTPHandler } from "../src/gateway-http.mjs";
import { fixture, hash, start, syntheticCode } from "./support/authentication-fixture.mjs";
import { PublicCloudKitModel, syntheticPublicKeyConfiguration, publicClient, profileInput } from "./support/public-record-fixture.mjs";
import { sqliteSnapshot, restoreSQLite } from "./support/sqlite-snapshot.mjs";

function setup({ deletionEnabled = true, trialID, ...options } = {}) {
  const refresh = randomBytes(32).toString("base64url"), renewal = randomBytes(32).toString("base64url");
  const f = fixture({ ...options, renewalProofs: new RenewalProofs({ activeKeyID: "v1", keys: { v1: renewal } }),
    credentialVault: new RefreshCredentialVault({ activeKeyID: "v1", keys: { v1: refresh } }) });
  const key = generateKeyPairSync("ec", { namedCurve: "prime256v1" }).privateKey.export({ type: "pkcs8", format: "pem" });
  const env = { ...(trialID ? { GATEWAY_TRIAL_ID: trialID } : {}), GATEWAY_ENABLED: "1", GATEWAY_ENVIRONMENT: "development", ACCOUNT_DELETION_ENABLED: deletionEnabled ? "1" : "0",
    GATEWAY_EXPIRES_AT: new Date(start + 6 * 86400000).toISOString(), CLOUDKIT_CONTAINER: "iCloud.mpvEcho.Echo", CLOUDKIT_ENVIRONMENT: "development",
    APPLE_SIGNIN_KEY_ID: "TESTKEY123", APPLE_SIGNIN_PRIVATE_KEY: key, REFRESH_ACTIVE_KEY_ID: "v1", RENEWAL_ACTIVE_KEY_ID: "v1",
    REFRESH_KEYS_JSON: JSON.stringify({ v1: refresh }), RENEWAL_KEYS_JSON: JSON.stringify({ v1: renewal }),
    REQUEST_BUDGET_KEY: randomBytes(32).toString("base64url") };
  let alarm = null, failAlarm = false, exchangeToken, externalCalls = 0, revokes = 0, exchanges = 0;
  f.storage.getAlarm = async () => alarm;
  f.storage.deleteAlarm = async () => { alarm = null; };
  f.storage.setAlarm = async value => { if (failAlarm) throw new Error("PRIVATE-ALARM-DETAIL"); alarm = value; };
  const fetchImplementation = async (request, fetchOptions) => {
    externalCalls++;
    if (request.url === "https://appleid.apple.com/auth/keys") {
      assert.ok(fetchOptions.signal instanceof AbortSignal); return Response.json({ keys: [f.publicJWK] });
    }
    const form = new URLSearchParams(await request.text());
    assert.equal(form.get("client_id"), "mpvEcho.Echo");
    if (request.url === "https://appleid.apple.com/auth/revoke") { revokes++; return new Response(null, { status: 200 }); }
    assert.equal(request.url, "https://appleid.apple.com/auth/token");
    if (form.get("grant_type") === "authorization_code") exchanges++;
    return Response.json({ access_token: "SYNTHETIC-ACCESS", token_type: "Bearer", expires_in: 3600,
      ...(form.get("grant_type") === "authorization_code" ? { refresh_token: "SYNTHETIC-REFRESH" } : {}),
      id_token: form.get("grant_type") === "authorization_code" ? exchangeToken : f.token(null) });
  };
  const erased = [];
  const erasePublicDataBatch = async context => {
    erased.push(context.accountID); return { accountID: context.accountID, deletionID: context.deletionID, remaining: false };
  };
  const dependencies = { clock: f.clock, fetchImplementation, ...(deletionEnabled ? { erasePublicDataBatch } : {}) };
  const runtime = createGatewayRuntime(f.storage, env, dependencies);
  function request(path, body = {}, token, extra = {}) {
    const headers = new Headers({ "X-Echoes-Environment": "development", "Content-Type": "application/json", ...(token ? { Authorization: "Bearer " + token } : {}), ...extra.headers });
    return new Request("https://echoes-authority.internal" + path, { method: extra.method ?? "POST", headers,
      ...((extra.method ?? "POST") !== "GET" ? { body: extra.rawBody ?? JSON.stringify(body) } : {}) });
  }
  const call = async (path, body = {}, token, extra = {}) => {
    const response = await runtime.handle(request(path, body, token, extra), extra.budget ?? hash("trusted-edge-budget"));
    return { status: response.status, headers: response.headers, body: response.status === 204 ? null : await response.json() };
  };
  return { ...f, env, runtime, dependencies, request, call, erased,
    failAlarm(value) { failAlarm = value; }, alarm: () => alarm, counts: () => ({ externalCalls, exchanges, revokes }),
    async login() {
      const challenge = await call("/v1/auth/challenge", { purpose: "login" }); assert.equal(challenge.status, 200);
      exchangeToken = f.token(challenge.body);
      return call("/v1/auth/login", { challengeID: challenge.body.challengeID, identityToken: exchangeToken, authorizationCode: syntheticCode });
    },
  };
}

test("concrete HTTP composition completes challenge, code exchange, access, rotation and idempotent logout", async () => {
  const f = setup();
  try {
    const login = await f.login(); assert.equal(login.status, 200); assert.equal(login.body.protocolVersion, 1);
    assert.equal(login.headers.get("Cache-Control"), "no-store"); assert.equal(login.headers.has("Access-Control-Allow-Origin"), false);
    for (const privateValue of ["SYNTHETIC-REFRESH", "SYNTHETIC-ACCESS", "PRIVATE KEY", "private-synthetic@example.invalid"]) {
      assert.equal(JSON.stringify(login.body).includes(privateValue), false);
    }
    assert.equal((await f.call("/v1/auth/session", {}, login.body.sessionToken)).body.accountID, login.body.accountID);
    f.advance(2 * 3600000);
    assert.equal((await f.call("/v1/auth/session", {}, login.body.sessionToken)).status, 401);
    const next = await f.call("/v1/auth/renew", {}, login.body.renewalToken); assert.equal(next.status, 200);
    assert.notEqual(next.body.renewalToken, login.body.renewalToken); assert.equal(f.counts().exchanges, 1);
    assert.equal((await f.call("/v1/auth/logout", {}, next.body.renewalToken)).status, 204);
    assert.equal((await f.call("/v1/auth/logout", {}, next.body.renewalToken)).status, 204);
    assert.equal((await f.call("/v1/auth/session", {}, next.body.sessionToken)).status, 401);
    assert.equal(f.counts().externalCalls, 2); assert.ok(f.alarm() !== null);
  } finally { f.close(); }
});

test("replaying an older renewal through HTTP unambiguously requires reauthentication and revokes that family", async () => {
  const f = setup();
  try {
    const first = await f.login(), next = await f.call("/v1/auth/renew", {}, first.body.renewalToken);
    assert.equal(next.status, 200);
    const replay = await f.call("/v1/auth/renew", {}, first.body.renewalToken);
    assert.equal(replay.status, 401); assert.equal(replay.body.error, "REAUTH_REQUIRED");
    assert.equal((await f.call("/v1/auth/session", {}, next.body.sessionToken)).status, 401);
  } finally { f.close(); }
});

test("fresh recovery HTTP bypasses the full grant count without a code exchange or implicit session", async () => {
  const f = setup({ deletionEnabled: false });
  try {
    const sessions = [];
    for (let i = 0; i < 5; i++) sessions.push(await f.session());
    const limited = await f.login(); assert.equal(limited.status, 409); assert.equal(limited.body.error, "SESSION_LIMITED");
    assert.equal(f.counts().exchanges, 0);
    const challenge = await f.call("/v1/auth/challenge", { purpose: "session_reset" }); assert.equal(challenge.status, 200);
    const result = await f.call("/v1/auth/session-reset", { challengeID: challenge.body.challengeID,
      identityToken: f.token(challenge.body), expectedAccountID: sessions[0].accountID });
    assert.equal(result.status, 204); assert.equal(result.body, null);
    assert.equal(result.headers.get("Cache-Control"), "no-store"); assert.equal(f.counts().exchanges, 0);
    assert.equal((await f.call("/v1/auth/session", {}, sessions[0].sessionToken)).status, 401);
    const fresh = await f.login(); assert.equal(fresh.status, 200); assert.equal(fresh.body.accountID, sessions[0].accountID);
    assert.equal(f.counts().exchanges, 1);
  } finally { f.close(); }
});

test("reset HTTP accepts only fresh proof fields and cannot use login/deletion nonce purposes", async () => {
  const f = setup();
  try {
    const session = await f.login();
    for (const purpose of ["login", "account_deletion"]) {
      const challenge = await f.call("/v1/auth/challenge", { purpose });
      assert.equal((await f.call("/v1/auth/session-reset", { challengeID: challenge.body.challengeID,
        identityToken: f.token(challenge.body) })).status, 401);
    }
    const challenge = await f.call("/v1/auth/challenge", { purpose: "session_reset" });
    const input = { challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body) };
    for (const fields of [{ ...input, authorizationCode: syntheticCode }, { ...input, authorID: randomUUID() },
      { ...input, expectedAccountID: "bad" }, { challengeID: input.challengeID }]) {
      assert.equal((await f.call("/v1/auth/session-reset", fields)).status, 400);
    }
    assert.equal((await f.call("/v1/auth/session", {}, session.body.sessionToken)).status, 200);
    assert.equal(f.counts().exchanges, 1);
  } finally { f.close(); }
});

test("reset is counted as a heavy route and scheduling precedes its mutation", async () => {
  const f = setup({ deletionEnabled: false });
  try {
    await f.login(); const challenge = await f.call("/v1/auth/challenge", { purpose: "session_reset" });
    const input = { challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body) };
    await f.storage.deleteAlarm();
    f.failAlarm(true);
    assert.equal((await f.call("/v1/auth/session-reset", input)).status, 503);
    assert.equal(f.db.prepare("SELECT count(*) AS n FROM auth_session_reset_fences_v1").get().n, 0);
    assert.equal(f.db.prepare("SELECT heavy FROM gateway_daily_v1").get().heavy, 2);
  } finally { f.close(); }
});

test("the native route list rejects generic RPC, methods, queries, browser origin and unexpected identity fields", async () => {
  const f = setup();
  try {
    for (const [path, extra, status] of [["/disableAccount", {}, 404], ["/v1/auth/login?nonce=PRIVATE", {}, 400],
      ["/v1/auth/login", { method: "GET" }, 405], ["/v1/auth/login", { headers: { Origin: "https://attacker.invalid" } }, 403],
      ["/v1/auth/login", { headers: { "Sec-Fetch-Site": "cross-site" } }, 403]]) {
      const result = await f.call(path, {}, undefined, extra); assert.equal(result.status, status);
      assert.equal(result.headers.has("Access-Control-Allow-Origin"), false);
      if (status === 405) assert.equal(result.headers.get("Allow"), "POST");
    }
    for (const key of ["authorID", "expectedNonce", "issuer", "keyURL", "serverBudgetHash"]) {
      const result = await f.call("/v1/auth/login", { challengeID: randomUUID(), identityToken: "PRIVATE", authorizationCode: "PRIVATE", [key]: "PRIVATE" });
      assert.equal(result.status, 400); assert.equal(JSON.stringify(result.body).includes("PRIVATE"), false);
    }
    assert.equal(f.counts().externalCalls, 0);
  } finally { f.close(); }
});

test("JSON input has byte/UTF8/shape/content encoding limits before authentication", async () => {
  const f = setup();
  try {
    const cases = [{ rawBody: "{" }, { rawBody: "null" }, { rawBody: "[]" }, { rawBody: '"text"' },
      { rawBody: new Uint8Array([0xc3, 0x28]) }, { headers: { "Content-Type": "text/plain" }, status: 415 },
      { headers: { "Content-Encoding": "gzip" }, status: 415 }, { rawBody: "x".repeat(257), status: 413 },
      { headers: { "Content-Length": "999999" }, status: 413 }];
    for (const extra of cases) {
      const result = await f.call("/v1/auth/session", {}, "PRIVATE", extra); assert.equal(result.status, extra.status ?? 400);
    }
    assert.equal(f.counts().externalCalls, 0);
  } finally { f.close(); }
});

test("stalled request bodies time out without invoking any state mutation", async () => {
  let invoked = 0;
  const handle = createGatewayHTTPHandler({ authentication: { issueChallenge() { invoked++; } }, login: { login() {} }, renewal: { renew() {} },
    sessionReset: { reset() {} },
    limits: { async consume() {} }, scheduleMaintenance: async () => {}, isEnabled: () => true, inputTimeoutMilliseconds: 15 });
  const request = new Request("https://api.invalid/v1/auth/challenge", { method: "POST", headers: { "Content-Type": "application/json" },
    body: new ReadableStream({ start() {} }), duplex: "half" });
  const result = await handle(request, hash("edge")); assert.equal(result.status, 408); assert.equal(invoked, 0);
});

test("maintenance scheduling must succeed before the one-use code or challenge is processed", async () => {
  const f = setup();
  try {
    f.failAlarm(true); const result = await f.call("/v1/auth/challenge", { purpose: "login" });
    assert.equal(result.status, 503); assert.equal(f.counts().externalCalls, 0);
    assert.equal(f.db.prepare("SELECT count(*) AS count FROM auth_challenges_v1").get().count, 0);
  } finally { f.close(); }
});

test("deletion HTTP returns a recoverable ticket status and only the internal alarm processes public data and Apple", async () => {
  const f = setup();
  try {
    const login = await f.login(), challenge = await f.call("/v1/auth/challenge", { purpose: "account_deletion" });
    const deletionID = randomUUID(), statusToken = deletionID + "." + randomBytes(32).toString("base64url");
    const body = { deletionID, challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body), expectedAccountID: login.body.accountID };
    const first = await f.call("/v1/account/deletion", body, statusToken); assert.equal(first.status, 202);
    assert.equal((await f.call("/v1/auth/session", {}, login.body.sessionToken)).status, 401);
    const retry = await f.call("/v1/account/deletion", { deletionID }, statusToken); assert.equal(retry.status, 202);
    assert.equal(f.erased.length, 0); assert.equal(f.counts().revokes, 0);
    assert.equal((await f.call("/v1/account/deletion/private-cleanup", { deletionID }, statusToken)).status, 200);
    await f.runtime.maintenance.alarm({ processor: f.runtime.processor }); f.advance(60001);
    await f.runtime.maintenance.alarm({ processor: f.runtime.processor });
    const status = await f.call("/v1/account/deletion/status", { deletionID }, statusToken);
    assert.equal(status.body.completed, true); assert.equal(status.body.appleAuthorization, "retained-tokens-processed");
    assert.equal(f.counts().revokes, 1); assert.equal(f.erased.length, 2);
    assert.equal(status.body.accountID, login.body.accountID);
    assert.equal(Object.hasOwn(status.body, "statusToken"), false);
  } finally { f.close(); }
});

async function withPublicRuntime(f, { bootstrap = true, community = false } = {}) {
  const model = new PublicCloudKitModel(), env = { ...f.env, PUBLIC_RECORDS_ENABLED: "1", COMMUNITY_ENABLED: community ? "1" : "0", ...syntheticPublicKeyConfiguration() };
  const fetchImplementation = (request, options) => request.url.startsWith("https://api.apple-cloudkit.com/")
    ? model.fetch(request, options) : f.dependencies.fetchImplementation(request, options);
  const runtime = createGatewayRuntime(f.storage, env, { clock: f.clock, fetchImplementation });
  if (bootstrap) await publicClient((...args) => model.fetch(...args), { clock: f.clock })
    .createCheckpointForBootstrap(await runtime.publicRecords.prepareBootstrap());
  const call = async (path, body = {}, token) => {
    const response = await runtime.handle(f.request(path, body, token), hash("synthetic-checkpoint-budget"));
    return { status: response.status, body: response.status === 204 ? null : await response.json() };
  };
  return { model, env, runtime, call, fetchImplementation };
}

test("HTTP checkpoint rejects a restored revoked session even when the registration count is unchanged", async () => {
  const f = setup();
  try {
    const active = await withPublicRuntime(f), session = await f.session();
    assert.equal((await active.call("/v1/auth/session", {}, session.sessionToken)).status, 200);
    const beforeLogout = sqliteSnapshot(f.db);
    assert.equal((await active.call("/v1/auth/logout-all", {}, session.sessionToken)).status, 204);
    assert.throws(() => f.state.authorize(session.sessionToken), error => error.code === "INVALID_SESSION");
    restoreSQLite(f.storage, beforeLogout);
    assert.equal(f.state.authorize(session.sessionToken).accountID, session.accountID);
    const reopened = createGatewayRuntime(f.storage, active.env, { clock: f.clock, fetchImplementation: active.fetchImplementation });
    const response = await reopened.handle(f.request("/v1/auth/session", {}, session.sessionToken), hash("rollback-budget"));
    assert.equal(response.status, 503); assert.equal(Object.hasOwn(await response.json(), "accountID"), false);
    assert.equal(active.model.requests.length, 0);
  } finally { f.close(); }
});

test("an anchored authority cannot downgrade to auth-only or continue an older uncheckpointed handler", async () => {
  const f = setup();
  try {
    const session = await f.session(); await withPublicRuntime(f);
    assert.throws(() => createGatewayRuntime(f.storage, f.env, f.dependencies), /Gateway configuration is unavailable/);
    const response = await f.call("/v1/auth/session", {}, session.sessionToken);
    assert.equal(response.status, 503); assert.equal(Object.hasOwn(response.body, "accountID"), false);
    // Expired/disabled runtimes still retain the separate local-only maintenance entry point.
    assert.doesNotThrow(() => createGatewayLocalMaintenance(f.storage, { clock: f.clock }));
  } finally { f.close(); }
});

test("missing checkpoint blocks Apple dispatch and does not create a remote bootstrap from HTTP", async () => {
  const f = setup();
  try {
    const active = await withPublicRuntime(f, { bootstrap: false }), before = f.counts().externalCalls;
    const response = await active.call("/v1/auth/login", { challengeID: randomUUID(), identityToken: "synthetic", authorizationCode: "synthetic" });
    assert.equal(response.status, 503); assert.equal(f.counts().externalCalls, before);
    assert.equal(active.model.controls.size, 0); assert.ok(active.model.checkpointRequests.every(call => call.operation === "lookup"));
  } finally { f.close(); }
});

test("rate limits precede checkpoint calls and an exhausted request cannot cause more CloudKit traffic", async () => {
  const f = setup();
  try {
    const active = await withPublicRuntime(f), session = await f.session();
    for (let i = 0; i < 120; i++) assert.equal((await active.call("/v1/auth/session", {}, session.sessionToken)).status, 200);
    const before = active.model.checkpointRequests.length;
    assert.equal((await active.call("/v1/auth/session", {}, session.sessionToken)).status, 429);
    assert.equal(active.model.checkpointRequests.length, before);
  } finally { f.close(); }
});

test("an unknown post-logout checkpoint result returns no success and reconciles without resurrecting the session", async () => {
  const f = setup();
  try {
    const active = await withPublicRuntime(f), session = await f.session();
    assert.equal((await active.call("/v1/auth/session", {}, session.sessionToken)).status, 200);
    let lose = true;
    active.model.afterCheckpoint = call => { if (lose && call.operation === "modify") { lose = false; throw new Error("PRIVATE lost checkpoint result"); } };
    assert.equal((await active.call("/v1/auth/logout-all", {}, session.sessionToken)).status, 503);
    assert.throws(() => f.state.authorize(session.sessionToken), error => error.code === "INVALID_SESSION");
    assert.equal((await active.call("/v1/auth/session", {}, session.sessionToken)).status, 401);
    assert.equal(active.model.requests.length, 0);
  } finally { f.close(); }
});

test("deletion cannot be enabled without the real erasure dependency and disabled capabilities do not accept jobs", async () => {
  const f = setup({ deletionEnabled: false });
  try {
    assert.equal((await f.call("/v1/auth/challenge", { purpose: "account_deletion" })).status, 503);
    const deletionID = randomUUID(), token = deletionID + "." + randomBytes(32).toString("base64url");
    assert.equal((await f.call("/v1/account/deletion", { deletionID }, token)).status, 503);
    f.env.ACCOUNT_DELETION_ENABLED = "1";
    assert.throws(() => createGatewayRuntime(f.storage, f.env, { clock: f.clock }), /Gateway configuration is unavailable/);
    assert.equal(f.db.prepare("SELECT count(*) AS count FROM auth_account_deletions_v1").get().count, 0);
  } finally { f.close(); }
});

test("public repository is composed only by explicit activation, with its own key and the real erasure processor", async () => {
  const f = setup();
  try {
    assert.equal(f.runtime.publicRecords, undefined);
    for (const changes of [{ PUBLIC_RECORDS_ENABLED: "yes" }, { PUBLIC_RECORDS_ENABLED: "1", ACCOUNT_DELETION_ENABLED: "0" },
      { PUBLIC_RECORDS_ENABLED: "1" }, { PUBLIC_RECORDS_ENABLED: "1", CLOUDKIT_KEY_ID: "test", CLOUDKIT_PRIVATE_KEY: f.env.APPLE_SIGNIN_PRIVATE_KEY },
      { PUBLIC_RECORDS_ENABLED: "1", CLOUDKIT_KEY_ID: "test", CLOUDKIT_PRIVATE_KEY: f.env.APPLE_SIGNIN_PRIVATE_KEY + "\n" }]) {
      assert.throws(() => createGatewayRuntime(f.storage, { ...f.env, ...changes }, f.dependencies), /Gateway configuration is unavailable/);
    }
    const model = new PublicCloudKitModel();
    const env = { ...f.env, PUBLIC_RECORDS_ENABLED: "1", ...syntheticPublicKeyConfiguration() };
    const fetchImplementation = (request, options) => request.url.startsWith("https://api.apple-cloudkit.com/")
      ? model.fetch(request, options) : f.dependencies.fetchImplementation(request, options);
    const runtime = createGatewayRuntime(f.storage, env, { clock: f.clock, fetchImplementation });
    await publicClient((...args) => model.fetch(...args), { clock: f.clock }).createCheckpointForBootstrap(await runtime.publicRecords.prepareBootstrap());
    const session = await f.session();
    const saved = await runtime.publicRecords.write(profileInput(session));
    const challenge = await f.state.issueChallenge(hash(randomUUID()), { purpose: "account_deletion" });
    const deletionID = randomUUID(), statusToken = deletionID + "." + randomBytes(32).toString("base64url");
    const response = await runtime.handle(f.request("/v1/account/deletion", { challengeID: challenge.challengeID,
      identityToken: f.token(challenge), deletionID, expectedAccountID: session.accountID }, statusToken), hash("test-public-budget"));
    assert.equal(response.status, 202);
    await runtime.processor.step(deletionID);
    assert.equal(model.records.get(saved.recordName).fields.erased.value, 1);
    assert.equal(model.records.get(saved.recordName).fields.name, undefined);
    assert.equal(f.erased.length, 0); // The old injected fixture eraser was not used.
    const other = await f.session("another.user"), calls = model.requests.length;
    env.PUBLIC_RECORDS_ENABLED = "0";
    await assert.rejects(() => runtime.publicRecords.write(profileInput(other)));
    assert.equal(model.requests.length, calls);
  } finally { f.close(); }
});

test("community composes real HTTP/policy/repository and owner cleanup survives feature disable and restart", async () => {
  const f = setup();
  try {
    assert.equal((await f.call("/v1/community/config")).status, 503);
    for (const changes of [{ COMMUNITY_ENABLED: "yes" }, { COMMUNITY_ENABLED: "1" }]) {
      assert.throws(() => createGatewayRuntime(f.storage, { ...f.env, ...changes }, f.dependencies), /Gateway configuration is unavailable/);
    }
    const active = await withPublicRuntime(f, { community: true }), a = await f.session(), b = await f.session("reader");
    const sent = await active.call("/v1/community/send", { requestID: randomUUID(), name: "Maja", text: "Treść",
      coordinate: { latitude: 0, longitude: 0 } }, a.sessionToken);
    assert.equal(sent.status, 200);
    assert.equal((await active.call("/v1/community/messages", { coordinate: { latitude: 0, longitude: 0 } }, b.sessionToken)).body.messages.length, 1);
    assert.equal((await active.call("/v1/community/config", {}, b.sessionToken)).body.supportURL, null);
    const block = await active.call("/v1/community/block", { requestID: randomUUID(), accountID: a.accountID, blocked: true, generation: 0 }, b.sessionToken);
    assert.equal(block.status, 200);
    const challenge = await f.state.issueChallenge(hash(randomUUID()), { purpose: "account_deletion" });
    const deletionID = randomUUID(), statusToken = deletionID + "." + randomBytes(32).toString("base64url");
    assert.equal((await active.call("/v1/account/deletion", { deletionID, challengeID: challenge.challengeID,
      identityToken: f.token(challenge), expectedAccountID: a.accountID }, statusToken)).status, 202);
    active.env.COMMUNITY_ENABLED = "0";
    assert.equal((await active.call("/v1/community/config", {}, b.sessionToken)).status, 503);
    const restarted = createGatewayRuntime(f.storage, active.env, { clock: f.clock, fetchImplementation: active.fetchImplementation });
    await restarted.processor.step(deletionID);
    assert.equal(active.model.records.get(sent.body.id).fields.erased.value, 1);
    assert.equal(f.db.prepare("SELECT COUNT(*) AS n FROM community_intents_v1 WHERE account_id=?").get(a.accountID).n, 0);
    assert.equal(f.db.prepare("SELECT COUNT(*) AS n FROM community_accounts_v1 WHERE account_id=?").get(a.accountID).n, 0);
    assert.equal(f.db.prepare("SELECT logical_id FROM community_intents_v1 WHERE account_id=? AND kind='block'").get(b.accountID).logical_id, a.accountID);
  } finally { f.close(); }
});

test("community HTTP publishes and reads multiple synthetic map pins relative to the viewer", async () => {
  const f = setup();
  try {
    const active = await withPublicRuntime(f, { community: true });
    const viewer = await f.session("map-viewer");
    const fixtures = [
      { subject: "map-near-with-song", name: "Test Maja", latitude: 0.008, song: "Echoes — Pink Floyd" },
      { subject: "map-near-no-song", name: "Test Iga", latitude: 0.017, song: "" },
      { subject: "map-outside", name: "Test poza okolicą", latitude: 0.034, song: "" },
    ];
    for (const fixture of fixtures) {
      const peer = await f.session(fixture.subject);
      const result = await active.call("/v1/community/publish", {
        requestID: randomUUID(), name: fixture.name, coordinate: { latitude: fixture.latitude, longitude: 0 },
        song: fixture.song, songID: "", generation: 0, measuredAt: f.clock(),
      }, peer.sessionToken);
      assert.equal(result.status, 200, JSON.stringify(result.body));
    }

    const map = await active.call("/v1/community/nearby", { coordinate: { latitude: 0, longitude: 0 } }, viewer.sessionToken);
    assert.equal(map.status, 200, JSON.stringify(map.body));
    assert.deepEqual(map.body.users.map(({ name, song }) => ({ name, song })), [
      { name: "Test Maja", song: "Echoes — Pink Floyd" },
      { name: "Test Iga", song: "" },
    ]);
  } finally { f.close(); }
});

test("community policy configuration fails closed before traffic for malformed moderation or support", async () => {
  const f = setup();
  try {
    const env = { ...f.env, PUBLIC_RECORDS_ENABLED: "1", COMMUNITY_ENABLED: "1", ...syntheticPublicKeyConfiguration() };
    for (const changes of [{ COMMUNITY_BLOCKED_PHRASES_JSON: "invalid" }, { COMMUNITY_SUPPORT_URL: "javascript:alert(1)" },
      { COMMUNITY_SUPPORT_URL: "https://user:secret@example.invalid" }]) assert.throws(() => createGatewayRuntime(f.storage,
      { ...env, ...changes }, f.dependencies), /Gateway configuration is unavailable/);
    assert.equal(f.counts().externalCalls, 0);
  } finally { f.close(); }
});

test("configuration rejects missing/reused secrets, invalid scope/deadlines, and never falls back to a permissive runtime", () => {
  const f = setup();
  try {
    for (const changes of [{ REQUEST_BUDGET_KEY: "" }, { REQUEST_BUDGET_KEY: JSON.parse(f.env.REFRESH_KEYS_JSON).v1 },
      { RENEWAL_KEYS_JSON: f.env.REFRESH_KEYS_JSON }, { APPLE_SIGNIN_PRIVATE_KEY: "PRIVATE-INVALID" }, { GATEWAY_ENVIRONMENT: "production" },
      { GATEWAY_ENABLED: "0" }, { GATEWAY_EXPIRES_AT: "tomorrow" }, { GATEWAY_EXPIRES_AT: new Date(start + 8 * 86400000).toISOString() }]) {
      assert.throws(() => createGatewayRuntime(f.storage, { ...f.env, ...changes }, f.dependencies), error =>
        error.message === "Gateway configuration is unavailable." && error.cause === undefined);
    }
    assert.equal(activeGatewayConfiguration({}, start), null);
  } finally { f.close(); }
});

test("activation expiry stops new HTTP/provider work while local retention remains callable without keys", async () => {
  const f = setup();
  try {
    await f.login(); const before = f.counts().externalCalls; f.advance(31 * 86400000);
    assert.equal((await f.call("/v1/auth/challenge", { purpose: "login" })).status, 503);
    delete f.env.APPLE_SIGNIN_PRIVATE_KEY; delete f.env.REFRESH_KEYS_JSON; delete f.env.RENEWAL_KEYS_JSON;
    await createGatewayLocalMaintenance(f.storage, { clock: f.clock }).alarm();
    assert.equal(f.counts().externalCalls, before);
    assert.equal(f.db.prepare("SELECT count(*) AS count FROM auth_refresh_credentials_v1").get().count, 0);
  } finally { f.close(); }
});

test("public edge strips spoofed budget/forwarding headers, hashes platform IP and routes every client to one authority", async () => {
  const f = setup(); let seen, names = [];
  try {
    f.env.COMMUNITY_AUTHORITY = { idFromName(name) { names.push(name); return "fixed-object"; }, get(id) {
      assert.equal(id, "fixed-object"); return { fetch(request) { seen = request;
        return handleAuthorityRequest(request, { runtime: f.runtime, env: f.env, objectID: id, clock: f.clock });
      } };
    } };
    const edge = () => { const request = new Request("https://gateway.invalid/v1/auth/challenge", { method: "POST",
      headers: { "Content-Type": "application/json", "CF-Connecting-IP": "192.0.2.17", "X-Echoes-Environment": "development", "X-Echoes-Request-Budget": "a".repeat(64),
        "X-Forwarded-For": "198.51.100.1", Cookie: "PRIVATE-COOKIE" }, body: '{"purpose":"login"}' });
      Object.defineProperty(request, "cf", { value: { colo: "WAW" } }); return request; };
    const response = await forwardGatewayRequest(edge(), f.env, { clock: f.clock }); assert.equal(response.status, 200);
    assert.notEqual(seen.headers.get("X-Echoes-Request-Budget"), "a".repeat(64));
    assert.equal(seen.headers.get("CF-Connecting-IP"), null); assert.equal(seen.headers.get("Cookie"), null);
    assert.equal(seen.headers.get("X-Forwarded-For"), null); assert.equal(seen.url, "https://echoes-authority.internal/v1/auth/challenge");
    assert.ok(names.every(name => name === authorityName)); assert.equal(response.headers.has("Set-Cookie"), false);
    assert.equal((await handleAuthorityRequest(seen, { runtime: f.runtime, env: f.env, objectID: "another-object", clock: f.clock })).status, 503);
  } finally { f.close(); }
});

test("edge fails closed without platform context and rejects redirects or private upstream diagnostics", async () => {
  const f = setup(); let invoked = 0;
  try {
    f.env.COMMUNITY_AUTHORITY = { idFromName: () => "fixed", get: () => ({ async fetch() { invoked++; throw new Error("PRIVATE-UPSTREAM-DETAIL"); } }) };
    const request = f.request("/v1/auth/challenge", { purpose: "login" });
    const missing = await forwardGatewayRequest(request, f.env, { clock: f.clock }); assert.equal(missing.status, 503); assert.equal(invoked, 0);
    const input = () => { const r = f.request("/v1/auth/challenge", { purpose: "login" }, undefined,
      { headers: { "CF-Connecting-IP": "2001:db8::1" } }); Object.defineProperty(r, "cf", { value: { colo: "WAW" } }); return r; };
    const failed = await forwardGatewayRequest(input(), f.env, { clock: f.clock });
    assert.equal(failed.status, 503); assert.equal((await failed.text()).includes("PRIVATE-UPSTREAM"), false);
    f.env.COMMUNITY_AUTHORITY.get = () => ({ fetch: async () => Response.redirect("https://attacker.invalid/", 302) });
    assert.equal((await forwardGatewayRequest(input(), f.env, { clock: f.clock })).status, 503);
    assert.equal(f.counts().externalCalls, 0);
  } finally { f.close(); }
});

test("health stays a shallow liveness response while the default target is disabled", async () => {
  const response = await forwardGatewayRequest(new Request("https://api.invalid/health"), {});
  assert.equal(response.status, 200); assert.deepEqual(await response.json(), { protocolVersion: 1, status: "ok", mode: "development-gateway" });
  assert.equal((await forwardGatewayRequest(new Request("https://api.invalid/v1/auth/challenge", { method: "POST" }), {})).status, 503);
});

test("deletion recovery HTTP issues a new narrow ticket for the same account/job without code exchange or public erasure", async () => {
  const f = setup();
  try {
    const login = await f.login(), deletion = await f.call("/v1/auth/challenge", { purpose: "account_deletion" });
    const deletionID = randomUUID(), statusToken = deletionID + "." + randomBytes(32).toString("base64url");
    await f.call("/v1/account/deletion", { deletionID, challengeID: deletion.body.challengeID, identityToken: f.token(deletion.body) }, statusToken);
    const challenge = await f.call("/v1/auth/challenge", { purpose: "deletion_recovery" }); assert.equal(challenge.status, 200);
    const input = { challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body), expectedAccountID: login.body.accountID };
    const result = await f.call("/v1/account/deletion/recover", input);
    assert.equal(result.status, 200); assert.equal(result.headers.get("Cache-Control"), "no-store");
    assert.equal(result.body.accountID, login.body.accountID); assert.equal(result.body.deletionID, deletionID);
    assert.notEqual(result.body.statusToken, statusToken); assert.equal(f.counts().exchanges, 1);
    assert.equal(f.counts().revokes, 0); assert.equal(f.erased.length, 0);
    for (const name of ["sessionToken", "renewalToken", "appleSubject", "sealedCredential"]) assert.equal(Object.hasOwn(result.body, name), false);
    assert.equal(f.db.prepare("SELECT heavy FROM gateway_daily_v1").get().heavy, 3);
    assert.equal((await f.call("/v1/account/deletion/status", { deletionID }, statusToken)).status, 503);
    const status = await f.call("/v1/account/deletion/status", { deletionID }, result.body.statusToken);
    assert.equal(status.status, 200); assert.equal(status.body.accountID, login.body.accountID);
    assert.equal(Object.hasOwn(status.body, "statusToken"), false);
    assert.equal((await f.call("/v1/account/deletion/private-cleanup", { deletionID }, result.body.statusToken)).status, 200);
    assert.equal((await f.call("/v1/account/deletion/recover", input)).status, 401);
  } finally { f.close(); }
});

test("deletion recovery HTTP rejects bearer substitutes, unknown fields and every other challenge purpose", async () => {
  const f = setup();
  try {
    await f.login(); const challenge = await f.call("/v1/auth/challenge", { purpose: "deletion_recovery" });
    const proof = { challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body) };
    for (const extra of [{ authorizationCode: syntheticCode }, { deletionID: randomUUID() }, { authorID: randomUUID() },
      { expectedAccountID: "bad" }, { statusToken: "untrusted" }]) {
      assert.equal((await f.call("/v1/account/deletion/recover", { ...proof, ...extra })).status, 400);
    }
    assert.equal((await f.call("/v1/account/deletion/recover", proof, "a-bearer-is-not-owner-proof")).status, 400);
    for (const purpose of ["login", "session_reset", "account_deletion"]) {
      const other = await f.call("/v1/auth/challenge", { purpose }, undefined, { budget: hash(randomUUID()) });
      assert.equal((await f.call("/v1/account/deletion/recover", { challengeID: other.body.challengeID, identityToken: f.token(other.body) })).status, 401);
    }
    assert.equal(f.db.prepare("SELECT count(*) AS count FROM auth_account_deletions_v1").get().count, 0);
  } finally { f.close(); }
});

test("deletion recovery is feature-gated and no existing owned job produces a specific no-deletion result", async () => {
  const f = setup(), disabled = setup({ deletionEnabled: false });
  try {
    const challenge = await f.call("/v1/auth/challenge", { purpose: "deletion_recovery" });
    const result = await f.call("/v1/account/deletion/recover", { challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body) });
    assert.equal(result.status, 404); assert.equal(result.body.error, "NO_DELETION");
    assert.equal(f.db.prepare("SELECT count(*) AS count FROM auth_accounts_v1").get().count, 0);
    assert.equal((await disabled.call("/v1/auth/challenge", { purpose: "deletion_recovery" })).status, 503);
    assert.equal((await disabled.call("/v1/account/deletion/recover", {})).status, 503);
    assert.equal(disabled.counts().externalCalls, 0);
  } finally { f.close(); disabled.close(); }
});

test("maintenance scheduling failure prevents capability rotation and keeps the old owner ticket usable", async () => {
  const f = setup();
  try {
    await f.login(); const challenge = await f.call("/v1/auth/challenge", { purpose: "account_deletion" });
    const deletionID = randomUUID(), statusToken = deletionID + "." + randomBytes(32).toString("base64url");
    await f.call("/v1/account/deletion", { deletionID, challengeID: challenge.body.challengeID, identityToken: f.token(challenge.body) }, statusToken);
    const recovery = await f.call("/v1/auth/challenge", { purpose: "deletion_recovery" });
    await f.storage.deleteAlarm(); f.failAlarm(true);
    assert.equal((await f.call("/v1/account/deletion/recover", { challengeID: recovery.body.challengeID, identityToken: f.token(recovery.body) })).status, 503);
    f.failAlarm(false);
    assert.equal((await f.call("/v1/account/deletion/status", { deletionID }, statusToken)).status, 200);
    assert.equal(f.db.prepare("SELECT state FROM auth_challenges_v1 WHERE challenge_id=?").get(recovery.body.challengeID).state, "pending");
  } finally { f.close(); }
});


test("trusted trial UUID routes to its own authority and client selectors cannot choose another instance", async () => {
  for (const trialID of [randomUUID(), randomUUID()]) {
    const f = setup({ trialID }), names = []; let seen;
    try {
      const runtime = createGatewayRuntime(f.storage, f.env, f.dependencies);
      const expected = gatewayAuthorityName(f.env);
      f.env.COMMUNITY_AUTHORITY = { idFromName(name) { names.push(name); return "id:" + name; }, get(id) {
        assert.equal(id, "id:" + expected);
        return { fetch(request) { seen = request; return handleAuthorityRequest(request, { runtime, env: f.env, objectID: id, clock: f.clock }); } };
      } };
      const request = f.request("/v1/auth/challenge", { purpose: "login" }, undefined, { headers: {
        "CF-Connecting-IP": "192.0.2.17", "X-Echoes-Trial-ID": randomUUID(), "X-Echoes-Authority": authorityName,
      } });
      Object.defineProperty(request, "cf", { value: { colo: "WAW" } });
      const response = await forwardGatewayRequest(request, f.env, { clock: f.clock });
      assert.equal(response.status, 200);
      assert.ok(names.length >= 2); assert.ok(names.every(name => name === expected));
      assert.equal(seen.headers.has("X-Echoes-Trial-ID"), false); assert.equal(seen.headers.has("X-Echoes-Authority"), false);
      const before = names.length;
      assert.equal((await forwardGatewayRequest(f.request("/v1/auth/challenge?trial=" + randomUUID()), f.env, { clock: f.clock })).status, 400);
      assert.equal(names.length, before);
      assert.equal(f.counts().externalCalls, 0);
    } finally { f.close(); }
  }
});

test("authority rejects the legacy or previous trial object before dispatching any request", async () => {
  const f = setup(); let invoked = 0;
  try {
    f.env.GATEWAY_TRIAL_ID = randomUUID();
    f.env.COMMUNITY_AUTHORITY = { idFromName: name => "id:" + name };
    const expected = gatewayAuthorityName(f.env), runtime = { handle() { invoked++; return Response.json({ ok: true }); } };
    const request = () => f.request("/v1/auth/challenge", { purpose: "login" }, undefined, { headers: { "X-Echoes-Request-Budget": "a".repeat(64) } });
    for (const objectID of ["id:" + authorityName, "id:echoes-community-trial-v1-" + randomUUID(), "other-object"]) {
      assert.equal((await handleAuthorityRequest(request(), { runtime, env: f.env, objectID, clock: f.clock })).status, 503);
    }
    assert.equal(invoked, 0);
    assert.equal((await handleAuthorityRequest(request(), { runtime, env: f.env, objectID: "id:" + expected, clock: f.clock })).status, 200);
    f.env.GATEWAY_TRIAL_ID = randomUUID();
    assert.equal((await handleAuthorityRequest(request(), { runtime, env: f.env, objectID: "id:" + expected, clock: f.clock })).status, 503);
    assert.equal(invoked, 1);
  } finally { f.close(); }
});

test("trusted scope change while awaiting an authority response closes the edge without returning old material", async () => {
  const f = setup();
  try {
    f.env.GATEWAY_TRIAL_ID = randomUUID(); const expected = gatewayAuthorityName(f.env);
    f.env.COMMUNITY_AUTHORITY = { idFromName: name => "id:" + name, get(id) {
      assert.equal(id, "id:" + expected);
      return { async fetch() { f.env.GATEWAY_TRIAL_ID = randomUUID(); return Response.json({ privateMaterial: "previous-trial-content" }); } };
    } };
    const request = f.request("/v1/auth/challenge", { purpose: "login" }, undefined, { headers: { "CF-Connecting-IP": "192.0.2.17" } });
    Object.defineProperty(request, "cf", { value: { colo: "WAW" } });
    const response = await forwardGatewayRequest(request, f.env, { clock: f.clock });
    assert.equal(response.status, 503);
    assert.deepEqual(await response.json(), { protocolVersion: 1, error: "GATEWAY_DISABLED" });
    assert.equal(f.counts().externalCalls, 0);
  } finally { f.close(); }
});
