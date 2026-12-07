import assert from "node:assert/strict";
import { test } from "node:test";
import { createHash, generateKeyPairSync, randomUUID } from "node:crypto";
import { mkdtemp, rm, stat, writeFile, readFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { makeCommunityFullQueryPlan, fullQueryPurpose } from "../scripts/community-full-query-plan.mjs";
import { makeCommunityQueryPlan, verifyCommunityQueryPlan, communityQueryPayload, CommunityQueryPages } from "../scripts/community-query-plan.mjs";
import { CommunityQueryTransport } from "../scripts/community-query-transport.mjs";
import { communityQueryCommand, verifyCommunityQueryPermit, retiredDiagnosticKey } from "../scripts/community-query-cli.mjs";
import { CloudKitDevelopmentSigner } from "../src/cloudkit-request.mjs";
import { CloudKitPublicClient } from "../src/cloudkit-public-client.mjs";
import { publishProtocolPrivateJSON } from "../scripts/community-protocol-files.mjs";
import { queryFixture, CommunityQueryModel } from "./support/community-query-fixture.mjs";

const pair = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const pem = pair.privateKey.export({ type: "pkcs8", format: "pem" });
const code = value => error => error.code === value;
const row = (plan, name) => {
  const item = plan.records.find(value => value.recordName === name);
  return { recordName: name, recordType: item.recordType, fields: { ownerKey: structuredClone(item.initial.ownerKey) } };
};
const permitFor = prepared => ({ schemaVersion: 1, purpose: prepared.plan.purpose, scope: prepared.plan.scope,
  planSHA256: prepared.sha256, window: { id: randomUUID(), issuedAt: prepared.plan.seed.startedAt,
    expiresAt: prepared.plan.seed.startedAt + 60000, mode: "full" }, keyID: "synthetic-query-key",
  publicKeySHA256: createHash("sha256").update(pair.publicKey.export({ type: "spki", format: "der" })).digest("hex"),
  retiredKeyID: retiredDiagnosticKey.keyID, retiredPublicKeySHA256: retiredDiagnosticKey.publicKeySHA256,
  identityModel: "individual-owner-administrator-v1" });

test("legacy inventory hash stays identical to the already approved v1 generator", () => {
  assert.equal(makeCommunityQueryPlan({ runID: "70000000-0000-4000-8000-000000000001", startedAt: 1796594400000 }).sha256,
    "7382a58f40a3654573d724e6cba3ec2460226ebc0964b5176ff8bcc6aa25db67");
});

test("full inventory has eighty exact records and real twenty-five-row pages, including ties and expiry boundaries", () => {
  const prepared = makeCommunityFullQueryPlan(), { plan } = prepared;
  assert.equal(plan.records.length, 80);
  assert.equal(new Set(plan.records.map(value => value.recordName)).size, 80);
  assert.equal(plan.query.resultsLimit, 25);
  assert.equal(plan.query.cutoff - plan.seed.startedAt, 7 * 86400000);
  assert.equal(plan.expected.presence.length, 34); assert.equal(plan.expected.message.length, 34);
  assert.equal(Object.isFrozen(plan.records[0].initial), true);
  for (let offset = 0; offset < plan.records.length; offset += 40) {
    const body = { atomic: false, operations: plan.records.slice(offset, offset + 40).map(item => ({
      operationType: "create", record: { recordName: item.recordName, recordType: item.recordType, fields: item.initial },
    })) };
    assert(Buffer.byteLength(JSON.stringify(body)) <= 65536, "Existing signer body cap must remain unchanged");
  }
  assert.deepEqual(verifyCommunityQueryPlan(JSON.parse(JSON.stringify(plan)), prepared.sha256), prepared);
  for (const kind of ["presence", "message"]) {
    for (const scenario of ["expired", "expiry-exact", "erased", "near-outside", kind === "presence" ? "inactive" : "future"]) {
      assert(!plan.expected[kind].includes(plan.records.find(row => row.kind === kind && row.scenario === scenario).recordName));
    }
    assert(plan.expected[kind].includes(plan.records.find(row => row.kind === kind && row.scenario === "expiry-inside").recordName));
  }
  for (const mutate of [p => p.records.pop(), p => p.query.cutoff++, p => p.query.resultsLimit = 2,
    p => p.scope.environment = "production", p => p.constraints.exactInventoryFilter = true,
    p => p.records[0].initial.name.value = "changed", p => p.seed.extra = true]) {
    const changed = structuredClone(plan); mutate(changed); assert.throws(() => verifyCommunityQueryPlan(changed, prepared.sha256));
  }
});

test("full query and continuation exactly equal actual production payloads without IN or page-size override", async () => {
  const { plan } = makeCommunityFullQueryPlan();
  for (const kind of ["presence", "message"]) for (const marker of [null, "next-page"]) {
    let captured;
    const client = new CloudKitPublicClient({ container: plan.scope.container, environment: "development", keyID: "synthetic-query-key",
      privateKeyPEM: pem, isEnabled: () => true, fetchImplementation: async request => {
        captured = await request.json(); return Response.json({ records: [] });
      } });
    await client.regionalCandidates({ kind, coordinate: plan.query.center, cutoff: plan.query.cutoff, marker });
    assert.deepEqual(communityQueryPayload(plan, kind, marker), captured);
    assert(!captured.query.filterBy.some(value => value.comparator === "IN"));
  }
});

test("full accumulator rejects foreign, duplicate, short and unordered pages and repeated cursors", () => {
  const prepared = makeCommunityFullQueryPlan(), { plan } = prepared;
  for (const kind of ["presence", "message"]) {
    const first = { records: plan.expected[kind].slice(0, 25).map(name => row(plan, name)), continuationMarker: "next" };
    const last = { records: plan.expected[kind].slice(25).map(name => row(plan, name)) };
    const pages = new CommunityQueryPages(prepared, kind);
    assert.equal(pages.accept(first).complete, false);
    assert.equal(pages.accept(last).complete, true);
    for (const mutate of [p => p.records[0].recordName = "foreign", p => p.records[0] = p.records[1],
      p => p.records.reverse(), p => p.records.pop(), p => delete p.continuationMarker]) {
      const bad = structuredClone(first); mutate(bad);
      if (bad.records.length === 24 && bad.continuationMarker) {
        const partial = new CommunityQueryPages(prepared, kind); partial.accept(bad);
        assert.throws(() => partial.accept(last));
      } else assert.throws(() => new CommunityQueryPages(prepared, kind).accept(bad));
    }
    const repeated = new CommunityQueryPages(prepared, kind); repeated.accept(first);
    assert.throws(() => repeated.accept({ ...last, continuationMarker: "next" }));
  }
});

test("full engine creates eighty once, traverses two real-size pages per kind and verifies exact cleanup", async t => {
  const f = await queryFixture(t, makeCommunityFullQueryPlan()), result = await f.run();
  assert.equal(result.protocolSucceeded, true); assert.equal(result.cleanupSucceeded, true);
  assert.equal(f.model.records.size, 0); assert.equal(f.model.calls.length, 11);
  assert.equal(f.model.calls.filter(call => call.operation === "records/query").length, 4);
  await f.reopen(); await assert.rejects(f.run(), code("PROTOCOL_RECOVERY"));
});

test("foreign full-query metadata stops the query and cleans only its exact eighty owned records", async t => {
  const f = await queryFixture(t, makeCommunityFullQueryPlan());
  f.model.before = call => call.operation === "records/query" ? { records: [{ recordName: "foreign", recordType: "EchoesPresenceV1", fields: {} }] } : undefined;
  const result = await f.run();
  assert.equal(result.protocolSucceeded, false); assert.equal(result.cleanupSucceeded, true);
  assert.equal(f.model.records.size, 0); assert.equal(f.model.calls.filter(call => call.operation === "records/query").length, 1);
  assert(f.model.calls.filter(call => call.operation === "records/modify").every(call => call.payload.operations.every(op =>
    f.prepared.plan.records.some(row => row.recordName === op.record.recordName))));
});

test("second create batch rejection still cleans the first batch and never creates unissued records again", async t => {
  const f = await queryFixture(t, makeCommunityFullQueryPlan()); let creates = 0;
  f.model.before = call => {
    if (call.operation === "records/modify" && call.payload.operations[0].operationType === "create" && ++creates === 2) {
      return { records: call.payload.operations.map(op => ({ recordName: op.record.recordName, serverErrorCode: "ACCESS_DENIED" })) };
    }
  };
  const result = await f.run();
  assert.equal(result.protocolSucceeded, false); assert.equal(result.cleanupSucceeded, true);
  assert.equal(creates, 2); assert.equal(f.model.records.size, 0);
  assert.equal(f.model.calls.filter(call => call.operation === "records/query").length, 0);
  const deletes = f.model.calls.filter(call => call.payload.operations?.[0].operationType === "delete");
  assert.equal(deletes.length, 1); assert.equal(deletes[0].payload.operations.length, 40);
});

test("full permits retain time fence and reject old purposes while transport refuses unscoped stale reads", async () => {
  const prepared = makeCommunityFullQueryPlan(), permit = permitFor(prepared), now = prepared.plan.seed.startedAt;
  assert.deepEqual(verifyCommunityQueryPermit(permit, prepared, "full", now), permit);
  const forged = { plan: { ...prepared.plan, purpose: "unreviewed-purpose" }, sha256: prepared.sha256 };
  assert.throws(() => verifyCommunityQueryPermit({ ...permit, purpose: forged.plan.purpose }, forged, "full", now), code("CLI_PERMIT"));
  for (const mutate of [p => p.purpose = "echoes-community-query-development-v1",
    p => { p.window.issuedAt = prepared.plan.query.cutoff - 60000; p.window.expiresAt = prepared.plan.query.cutoff; }]) {
    const bad = structuredClone(permit); mutate(bad); assert.throws(() => verifyCommunityQueryPermit(bad, prepared, "full", bad.window.issuedAt), code("CLI_PERMIT"));
  }
  let requests = 0;
  const signer = new CloudKitDevelopmentSigner({ container: prepared.plan.scope.container, environment: "development", keyID: "synthetic-query-key", privateKeyPEM: pem });
  const transport = new CommunityQueryTransport({ prepared, signer, clock: () => prepared.plan.query.cutoff,
    isEnabled: () => true, fetchImplementation: async () => { requests++; return Response.json({ records: [] }); } });
  await assert.rejects(transport.request("records/query", communityQueryPayload(prepared.plan, "presence")), code("PROTOCOL_SCOPE"));
  assert.equal(requests, 0);
});

test("full CLI prepares and inspects without key/network; explicit signed synthetic run remains one-shot", async t => {
  const root = await mkdtemp(join(tmpdir(), "echoes-full-query-test-")); t.after(() => rm(root, { recursive: true, force: true }));
  let requests = 0;
  const prepared = await communityQueryCommand(["prepare-full", root], { fetchImplementation: async () => { requests++; throw new Error("No network"); } });
  assert.equal(prepared.records.length, 80); assert.equal(prepared.networkRequests, 0); assert.equal(requests, 0);
  const inspected = await communityQueryCommand(["inspect", prepared.directory, prepared.planSHA256]); assert.equal(inspected.state, null);
  assert.equal((await stat(join(prepared.directory, "inventory.json"))).mode & 0o077, 0);
  const content = JSON.parse(await readFile(join(prepared.directory, "inventory.json"), "utf8"));
  const expanded = makeCommunityFullQueryPlan(content.seed); assert.equal(expanded.sha256, content.sha256);
  const permit = permitFor(expanded), permitPath = join(prepared.directory, "permit.json"), keyPath = join(prepared.directory, "synthetic-unregistered-key.pem");
  await publishProtocolPrivateJSON(permitPath, permit); await writeFile(keyPath, pem, { mode: 0o600 });
  const model = new CommunityQueryModel();
  let barriers = 0;
  const options = { waitForQueryIndexes: async () => { barriers++; assert.equal(requests, 4); }, env: { ECHOES_ALLOW_COMMUNITY_QUERY_DEV: "1" }, clock: () => expanded.plan.seed.startedAt,
    fetchImplementation: async (request, requestOptions) => {
      requests++; const payload = await request.json(), operation = new URL(request.url).pathname.split("/").slice(-2).join("/");
      return Response.json(await model.request(operation, payload, requestOptions));
    } };
  const args = ["run", prepared.directory, prepared.planSHA256, permitPath, keyPath];
  const result = await communityQueryCommand(args, options);
  assert.equal(result.protocolSucceeded, true, JSON.stringify({ errorCode: result.errorCode, callsTotal: result.callsTotal, cleanup: result.cleanupSucceeded }));
  assert.equal(result.cleanupSucceeded, true); assert.equal(requests, 11);
  assert.equal(barriers, 1);
  await assert.rejects(communityQueryCommand(args, options), code("CLI_RECOVERY")); assert.equal(requests, 11);
});

test("full query index barrier runs once after all seeds are verified and before the first query", async t => {
 const f=await queryFixture(t,makeCommunityFullQueryPlan());let barrier=0,settled=false;
 f.model.before=call=>{if(call.operation==="records/query")assert.equal(settled,true);};
 const result=await f.run({waitForQueryIndexes:async({expiresAt})=>{
  barrier++;assert.equal(f.model.records.size,80);assert.equal(f.model.calls.length,4);
  assert.equal(f.model.calls.at(-1).operation,"records/lookup");assert.ok(expiresAt>f.clock());
  await Promise.resolve();settled=true;
 }});
 assert.equal(result.protocolSucceeded,true);assert.equal(result.cleanupSucceeded,true);assert.equal(barrier,1);
 assert.equal(f.model.calls.length,11);assert.equal(f.model.calls.filter(v=>v.operation==="records/query").length,4);
});
test("expiry or revocation during the full-query barrier prevents any query without retry",async t=>{
 for(const fault of ["expiry","revocation"]){
  const f=await queryFixture(t,makeCommunityFullQueryPlan());let authorized=true;
  const result=await f.run({isAuthorized:()=>authorized,waitForQueryIndexes:async()=>{
   if(fault==="expiry")f.advance(60001);else authorized=false;
  }});
  assert.equal(result.protocolSucceeded,false);assert.equal(result.cleanupSucceeded,false);
  assert.equal(f.model.calls.filter(v=>v.operation==="records/query").length,0);
  assert.equal(result.errorCode,fault==="expiry"?"PROTOCOL_WINDOW":"PROTOCOL_DENIED");
 }
});

test("legacy v1 never invokes the optional full-query index barrier",async t=>{
 const f=await queryFixture(t);let barriers=0;
 const result=await f.run({waitForQueryIndexes:async()=>{barriers++;throw new Error("must not run");}});
 assert.equal(result.protocolSucceeded,true);assert.equal(result.cleanupSucceeded,true);assert.equal(barriers,0);
});

test("coarse Apple location candidates may contain only the known outer boundary in exact sort order",()=>{
 // These seeds put the optional boundary first on page two for presence and
 // messages respectively. Removing an arbitrary first row can remove only that
 // optional result, which is valid and must not be expected to throw.
 for(const runID of ["70000000-0000-4000-8000-000000000002","70000000-0000-4000-8000-000000000011"]){
 const prepared=makeCommunityFullQueryPlan({runID,startedAt:1796594400000}),{plan}=prepared;
 for(const kind of ["presence","message"]){
  const key=kind==="presence"?"updatedAt":"createdAt";
  const allowed=plan.records.filter(r=>r.kind===kind&&(plan.expected[kind].includes(r.recordName)||r.scenario==="near-outside"))
   .sort((a,b)=>b.initial[key].value-a.initial[key].value||(a.recordName<b.recordName?1:a.recordName>b.recordName?-1:0));
  const first={records:allowed.slice(0,25).map(r=>row(plan,r.recordName)),continuationMarker:"coarse-next"};
  const last={records:allowed.slice(25).map(r=>row(plan,r.recordName))};
  const pages=new CommunityQueryPages(prepared,kind);assert.equal(pages.accept(first).complete,false);const final=pages.accept(last);assert.equal(final.complete,true);assert.equal(final.recordNames.length,35);
  for(const scenario of ["far","expired","expiry-exact","erased",kind==="presence"?"inactive":"future"]){
   const bad=structuredClone(first);bad.records[0]=row(plan,plan.records.find(r=>r.kind===kind&&r.scenario===scenario).recordName);
   assert.throws(()=>new CommunityQueryPages(prepared,kind).accept(bad));
  }
  const optional=plan.records.find(r=>r.kind===kind&&r.scenario==="near-outside").recordName;
  const withoutOptional=allowed.filter(r=>r.recordName!==optional);
  const requiredOnly=new CommunityQueryPages(prepared,kind);
  assert.equal(requiredOnly.accept({records:withoutOptional.slice(0,25).map(r=>row(plan,r.recordName)),continuationMarker:"required-next"}).complete,false);
  const requiredFinal=requiredOnly.accept({records:withoutOptional.slice(25).map(r=>row(plan,r.recordName))});
  assert.equal(requiredFinal.complete,true);assert.deepEqual(requiredFinal.recordNames,plan.expected[kind]);
  const requiredMissing=last.records.find(r=>plan.expected[kind].includes(r.recordName));assert.ok(requiredMissing);
  const missing=new CommunityQueryPages(prepared,kind);missing.accept(first);assert.throws(()=>missing.accept({...last,records:last.records.filter(r=>r.recordName!==requiredMissing.recordName)}));
  const duplicate=new CommunityQueryPages(prepared,kind);duplicate.accept(first);assert.throws(()=>duplicate.accept({...last,records:[first.records[0],...last.records]}));
 }
 }
});
