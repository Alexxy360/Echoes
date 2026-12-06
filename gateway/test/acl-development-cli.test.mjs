import test from "node:test";
import assert from "node:assert/strict";
import { mkdtemp, writeFile, readFile, rm, chmod, unlink, symlink } from "node:fs/promises";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { generateKeyPairSync, randomUUID, createHash, verify } from "node:crypto";
import { aclDevelopmentCommand } from "../scripts/acl-development-cli.mjs";
import { aclRecordTypes, aclScope, aclSchemaMarker, makeACLPlan, verifyACLPlan, aclTargets, aclDevicePlan, aclSeedReceiptHash, aclNativeReportAccepted } from "../scripts/acl-development-plan.mjs";
import { preparePrivatePublicACL } from "../scripts/prepare-private-public-acl.mjs";
import { CloudKitDevelopmentSigner } from "../src/cloudkit-request.mjs";
import { ACLDevelopmentTransport } from "../scripts/acl-development-transport.mjs";
const schema = preparePrivatePublicACL(await readFile(new URL("../schema/development-installed-20261121.ckdb", import.meta.url), "utf8")).schema;
const code = value => error => error?.code === value;
const digest = value => createHash("sha256").update(value).digest("hex");
async function fixture(t) {
  const root = await mkdtemp(join(tmpdir(), "echoes-acl-cli-test-")); t.after(() => rm(root, { recursive: true, force: true }));
  const path = join(root, "schema.ckdb"); await writeFile(path, schema, { mode: 0o600 });
  const prepared = await aclDevelopmentCommand(["prepare", root, path]), inventory = JSON.parse(await readFile(join(prepared.directory, "inventory.json"), "utf8"));
  const pair = generateKeyPairSync("ec", { namedCurve: "prime256v1" }), pem = pair.privateKey.export({ type: "pkcs8", format: "pem" });
  let now = Date.now(); const f = { root, prepared, inventory, pem, records: new Map(), calls: [], before: null, after: null,
    keyPath: join(root,"synthetic-key.pem"), permitPath: join(root,"permit.json"), reportPath: join(root,"native-synthetic.json"), env: { ECHOES_ALLOW_ORDINARY_ACL_DEVELOPMENT: "1" }, advance(ms) { now += ms; },
    permit: { schemaVersion: 1, purpose: inventory.plan.purpose, scope: { ...aclScope }, planSHA256: prepared.planSHA256,
      window: { id: randomUUID(), issuedAt: now, expiresAt: now + 60000, mode: "full" }, keyID: "synthetic-acl-key", publicKeySHA256: digest(pair.publicKey.export({ type: "spki", format: "der" })), serviceIdentitySHA256: "a".repeat(64), identityModel: "individual-owner-administrator-v1" },
    async save() { await writeFile(f.permitPath, JSON.stringify(f.permit), { mode: 0o600 }); },
    async freshCleanup() { f.permit.window = { id: randomUUID(), issuedAt: now, expiresAt: now + 60000, mode: "cleanup" }; await f.save(); },
    args(command) { return [command,prepared.directory,prepared.planSHA256,f.permitPath,f.keyPath,...(command === "finish" ? [f.reportPath] : [])]; },
    async run(command) { return aclDevelopmentCommand(f.args(command), f.options); },
    async receipt() { return JSON.parse(await readFile(join(prepared.directory,"seed-receipt.json"),"utf8")); },
    async native(overrides={}) { const receipt=await f.receipt(); const value={runID:inventory.plan.runID,seedReceiptSHA256:aclSeedReceiptHash(receipt),schemaSHA256:inventory.plan.schemaSHA256,positiveControlPassed:true,
      operations:aclRecordTypes.flatMap(recordType=>["read","create","update","delete"].map(operation=>({recordType,operation,permissionDenied:true,unexpectedlyAllowed:false}))),completed:true,...overrides};
      await writeFile(f.reportPath,JSON.stringify(value),{mode:0o600});return value; },
  };
  f.options={env:f.env,clock:()=>now,async fetchImplementation(request,options){
    assert.equal(request.method,"POST");assert.equal(request.redirect,"manual");assert.equal(options.signal.aborted,false);
    const path=new URL(request.url).pathname,raw=await request.text(),payload=JSON.parse(raw);assert.ok(path.startsWith("/database/1/iCloud.mpvEcho.Echo/development/public/"));
    const stamp=request.headers.get("X-Apple-CloudKit-Request-ISO8601Date"),hash=createHash("sha256").update(raw).digest("base64");
    assert.equal(verify("sha256",Buffer.from(`${stamp}:${hash}:${path}`),pair.publicKey,Buffer.from(request.headers.get("X-Apple-CloudKit-Request-SignatureV1"),"base64")),true);
    const operation=path.split("/").at(-1);f.calls.push({operation,payload});const override=await f.before?.(operation,payload);if(override)return override;
    const records=operation==="lookup"?payload.records.map(({recordName})=>{const r=f.records.get(recordName);return r?{...structuredClone(r),...(payload.desiredKeys?{fields:{}}:{})}:{recordName,serverErrorCode:"NOT_FOUND"};}):payload.operations.map(({operationType,record})=>{
      const previous=f.records.get(record.recordName);
      if(operationType==="create"){if(previous)return{recordName:record.recordName,serverErrorCode:"EXISTS"};const result={...structuredClone(record),recordChangeTag:"tag-"+f.calls.length+"-"+record.recordName};f.records.set(record.recordName,result);return structuredClone(result);}
      assert.equal(operationType,"delete");assert.ok(record.recordChangeTag);if(!previous)return{recordName:record.recordName,serverErrorCode:"NOT_FOUND"};
      if(previous.recordChangeTag!==record.recordChangeTag)return{recordName:record.recordName,serverErrorCode:"CONFLICT"};f.records.delete(record.recordName);return{recordName:record.recordName,deleted:true};});
    await f.after?.(operation,payload);return Response.json({records:records.reverse()});
  }};
  await writeFile(f.keyPath,pem,{mode:0o600});await f.save();return f;
}
test("offline private preparation/inspection fixes twelve types and twenty-four unique names",async t=>{
 const f=await fixture(t),v=await aclDevelopmentCommand(["inspect",f.prepared.directory,f.prepared.planSHA256]);assert.equal(v.networkRequests,0);assert.equal(v.seedConfirmed,false);assert.equal(f.prepared.targets.length,12);assert.equal(new Set(f.prepared.targets.flatMap(t=>[t.existingRecordName,t.newRecordName])).size,24);assert.equal(f.calls.length,0);
});
test("signed synthetic full flow needs six calls, exports only native configuration and conditionally deletes only its inventory",async t=>{
 const f=await fixture(t),seed=await f.run("seed");assert.equal(seed.status,"seed_verified");assert.equal(seed.networkRequests,3);assert.equal(f.records.size,12);assert.deepEqual(f.calls[0].payload.desiredKeys,[]);
 const plan=JSON.parse(await readFile(seed.devicePlanFile,"utf8"));assert.equal(plan.seedReceiptSHA256,seed.seedReceiptSHA256);assert.equal(Object.keys(plan).some(k=>/key|token|credential/i.test(k)),false);
 await f.native();const result=await f.run("finish");assert.equal(result.aclAccepted,true);assert.equal(result.cleanupVerified,true);assert.equal(result.checkedAbsentNames.length,24);assert.equal(result.networkRequests,3);assert.equal(f.calls.length,6);assert.equal(f.records.size,0);
 await assert.rejects(f.run("seed"),code("CLI_FILE_WRITE"));await assert.rejects(f.run("finish"),code("CLI_FILE_WRITE"));assert.equal(f.calls.length,6);
});
test("disabled commands refuse before opening a missing inventory or key",async()=>{await assert.rejects(aclDevelopmentCommand(["seed","/missing","a".repeat(64),"/missing/permit","/missing/key"],{env:{}}),code("ACL_DISABLED"));});
test("wrong scope, model, window, plan and fingerprints refuse before reading a missing key",async t=>{
 const f=await fixture(t),good=structuredClone(f.permit);await unlink(f.keyPath);
 for(const change of [p=>p.scope.environment="production",p=>p.scope.database="private",p=>p.scope.container="iCloud.other",p=>p.identityModel="unknown",p=>p.window.expiresAt+=1800000,p=>p.window.issuedAt+=60001,p=>p.window.mode="cleanup",p=>p.planSHA256="f".repeat(64),p=>p.publicKeySHA256="bad",p=>p.extra=true]){f.permit=structuredClone(good);change(f.permit);await f.save();await assert.rejects(f.run("seed"),code("ACL_PERMIT"));}assert.equal(f.calls.length,0);
});
test("public permissions, symlinks, wrong keys and tampered inventories never dispatch",async t=>{
 const f=await fixture(t);await chmod(f.permitPath,0o644);await assert.rejects(f.run("seed"),code("CLI_PRIVATE_FILE"));await chmod(f.permitPath,0o600);
 const path=f.permitPath;f.permitPath=join(f.root,"linked");await symlink(path,f.permitPath);await assert.rejects(f.run("seed"),code("CLI_PRIVATE_FILE"));f.permitPath=path;
 f.permit.publicKeySHA256="b".repeat(64);await f.save();await assert.rejects(f.run("seed"),code("ACL_KEY"));const inv=structuredClone(f.inventory);inv.plan.runID=randomUUID();await writeFile(join(f.prepared.directory,"inventory.json"),JSON.stringify(inv),{mode:0o600});await assert.rejects(f.run("seed"),code("ACL_PLAN"));assert.equal(f.calls.length,0);
});
test("pre-existing records use metadata only and are never overwritten, read for fields, or deleted",async t=>{
 const f=await fixture(t),target=f.prepared.targets[0],foreign={recordName:target.existingRecordName,recordType:target.recordType,fields:{private:{value:"NEVER-READ"}},recordChangeTag:"foreign"};f.records.set(foreign.recordName,foreign);
 await assert.rejects(f.run("seed"),code("ACL_COLLISION"));assert.equal(f.calls.length,1);const result=await f.run("cleanup");assert.equal(result.networkRequests,0);assert.deepEqual(f.records.get(foreign.recordName),foreign);
});
test("EXISTS is durable and emergency cleanup skips the colliding record",async t=>{
 const f=await fixture(t),target=f.prepared.targets[0];f.before=(op,p)=>{if(op==="modify"&&p.operations[0].operationType==="create")f.records.set(target.existingRecordName,{recordName:target.existingRecordName,recordType:target.recordType,fields:{schemaVersion:{value:1}},recordChangeTag:"race-owner"});};
 await assert.rejects(f.run("seed"),code("ACL_SEED"));f.before=null;const result=await f.run("cleanup");assert.equal(result.cleanupVerified,true);assert.deepEqual(result.skippedExistingNames,[target.existingRecordName]);assert.equal(f.records.size,1);assert.equal(f.records.get(target.existingRecordName).recordChangeTag,"race-owner");
});
test("expired unknown create never retries; a fresh explicit cleanup window reconciles issued seeds",async t=>{
 const f=await fixture(t);f.after=op=>{if(op==="modify"){f.advance(60001);f.after=null;}};await assert.rejects(f.run("seed"),code("ACL_TRANSPORT_DENIED"));assert.equal(f.records.size,12);const before=f.calls.length;await assert.rejects(f.run("seed"),code("ACL_PERMIT"));assert.equal(f.calls.length,before);
 await f.freshCleanup();const result=await f.run("cleanup");assert.equal(result.checkedAbsentNames.length,12);assert.equal(result.cleanupVerified,true);assert.equal(f.records.size,0);
});
test("allowed SDK access cannot pass and its disposable new record is included in cleanup",async t=>{
 const f=await fixture(t);await f.run("seed");const report=await f.native();report.completed=false;report.failure="public-access-allowed";report.operations=report.operations.slice(0,2);report.operations[1]={...report.operations[1],permissionDenied:false,unexpectedlyAllowed:true};await writeFile(f.reportPath,JSON.stringify(report),{mode:0o600});
 const target=f.prepared.targets[0];f.records.set(target.newRecordName,{recordName:target.newRecordName,recordType:target.recordType,fields:{schemaVersion:{value:aclSchemaMarker(f.inventory.plan)}},recordChangeTag:"sdk-create"});const result=await f.run("finish");assert.equal(result.aclAccepted,false);assert.equal(result.cleanupVerified,true);assert.equal(f.records.size,0);
});
test("concurrent tag change cannot be force-deleted; explicit emergency cleanup uses a new conditional tag",async t=>{
 const f=await fixture(t);await f.run("seed");await f.native();const target=f.prepared.targets[0];f.after=(op,p)=>{if(op==="lookup"&&p.records.length===24){f.records.get(target.existingRecordName).recordChangeTag="changed-after-read";f.after=null;}};
 await assert.rejects(f.run("finish"),code("ACL_CLEANUP"));assert.equal(f.records.size,1);const result=await f.run("cleanup");assert.equal(result.cleanupVerified,true);assert.equal(f.records.size,0);assert.ok(f.calls.flatMap(c=>c.payload.operations??[]).every(o=>o.operationType!=="forceDelete"));
});
test("foreign fields are never deleted or treated as a successful denial",async t=>{
 const f=await fixture(t);await f.run("seed");await f.native();f.records.get(f.prepared.targets[0].existingRecordName).fields.private={value:"FOREIGN"};const before=f.calls.length;await assert.rejects(f.run("finish"),code("ACL_FOREIGN_RECORD"));assert.equal(f.calls.length,before+1);assert.equal(f.records.size,12);
});
test("wrong native run/hash/order or altered window refuses, and missing private control or entries cannot pass",async t=>{
 const f=await fixture(t);await f.run("seed");const receipt=await f.receipt(),good=await f.native();for(const report of [{...good,runID:randomUUID()},{...good,seedReceiptSHA256:"f".repeat(64)},{...good,operations:good.operations.slice().reverse()}])assert.throws(()=>aclNativeReportAccepted(report,f.inventory,receipt),code("ACL_NATIVE_REPORT"));
 assert.equal(aclNativeReportAccepted({...good,positiveControlPassed:false},f.inventory,receipt),false);assert.equal(aclNativeReportAccepted({...good,operations:good.operations.slice(0,47)},f.inventory,receipt),false);
 f.permit.window.expiresAt+=1000;await f.save();const count=f.calls.length;await assert.rejects(f.run("finish"),code("ACL_PERMIT"));assert.equal(f.calls.length,count);
});
test("transport refuses arbitrary names, fields, generic queries, unversioned deletes and new-record server creates",async t=>{
 const f=await fixture(t),transport=new ACLDevelopmentTransport({prepared:f.inventory,signer:new CloudKitDevelopmentSigner({container:aclScope.container,environment:"development",keyID:"synthetic",privateKeyPEM:f.pem}),isEnabled:()=>true,fetchImplementation:f.options.fetchImplementation}),target=f.prepared.targets[0];
 for(const [operation,payload]of [["records/query",{}],["records/lookup",{records:[{recordName:"foreign"}]}],["records/modify",{atomic:false,operations:[{operationType:"delete",record:{recordName:target.existingRecordName,recordType:target.recordType}}]}],["records/modify",{atomic:false,operations:[{operationType:"create",record:{recordName:target.newRecordName,recordType:target.recordType,fields:{schemaVersion:{value:1,type:"INT64"}}}}]}]])await assert.rejects(transport.request(operation,payload));assert.equal(f.calls.length,0);
});
test("lease excludes a second process while the first request is held",async t=>{
 const f=await fixture(t);let enter,release;const entered=new Promise(r=>enter=r),held=new Promise(r=>release=r);let once=true;
 f.before=async()=>{if(once){once=false;enter();await held;}};const active=f.run("seed");await entered;
 await assert.rejects(f.run("seed"),code("ACL_BUSY"));assert.equal(f.calls.length,1);release();assert.equal((await active).status,"seed_verified");
});
test("revoked permit, disabled opt-in and rolled-back clock stop before any create",async t=>{
 for(const fault of ["permit","flag","clock"]){const f=await fixture(t);f.after=async()=>{f.after=null;if(fault==="permit")await f.save();if(fault==="flag")f.env.ECHOES_ALLOW_ORDINARY_ACL_DEVELOPMENT="0";if(fault==="clock")f.advance(-1);};
  await assert.rejects(f.run("seed"),code("ACL_TRANSPORT_DENIED"));assert.equal(f.calls.length,1);assert.equal(f.records.size,0);
 }
});
test("durable nine-call reservation ceiling refuses before network even with a valid key",async t=>{
 const f=await fixture(t);for(let n=1;n<=9;n++)await writeFile(join(f.prepared.directory,"request-"+f.permit.window.id+"-"+n+".json"),"{}",{mode:0o600});
 await assert.rejects(f.run("seed"),code("ACL_LIMIT"));assert.equal(f.calls.length,0);
});
test("lost create response cannot authorize removal of an unmarked racing record",async t=>{
 const f=await fixture(t),target=f.prepared.targets[0];f.before=op=>{if(op==="modify"){f.records.set(target.existingRecordName,{recordName:target.existingRecordName,recordType:target.recordType,fields:{schemaVersion:{type:"INT64",value:1}},recordChangeTag:"unrelated"});throw Error("synthetic-lost-reply");}};
 await assert.rejects(f.run("seed"),code("ACL_TRANSPORT_RESPONSE"));f.before=null;const before=f.calls.length;await assert.rejects(f.run("cleanup"),code("ACL_FOREIGN_RECORD"));assert.equal(f.calls.length,before+1);assert.equal(f.records.size,1);
});

test("server device plan and ownership marker match the shared native synthetic fixture",async()=>{
 const prepared=makeACLPlan(schema,{runID:"91000000-0000-4000-8000-000000000001",privateAccountIDs:["91000000-0000-4000-8000-000000000002","91000000-0000-4000-8000-000000000003"]});
 const receipt={schemaVersion:1,planSHA256:prepared.sha256,runID:prepared.plan.runID,schemaSHA256:prepared.plan.schemaSHA256,window:{id:"91000000-0000-4000-8000-000000000004",issuedAt:1800000000000,expiresAt:1800001800000,mode:"full"},permitSHA256:"c".repeat(64),keyID:"synthetic-unregistered",publicKeySHA256:"d".repeat(64),seeds:aclTargets(prepared.plan).map((t,i)=>({recordName:t.existingRecordName,recordType:t.recordType,recordChangeTag:"synthetic-tag-"+i}))};
 const fixture=JSON.parse(await readFile(new URL("../../EchoesCloudKit/Tests/EchoesCloudKitTests/Fixtures/acl-server-synthetic-plan.json",import.meta.url),"utf8"));
 assert.deepEqual(fixture,{synthetic:true,devicePlan:aclDevicePlan(prepared,receipt,"a".repeat(64)),expectedSchemaMarker:aclSchemaMarker(prepared.plan)});
 for(const change of [p=>p.scope.environment="production",p=>p.recordTypes.push("Users"),p=>p.privateAccountIDs[0]=p.privateAccountIDs[1],p=>p.extra=true]){const bad=structuredClone(prepared);change(bad.plan);bad.sha256=digest(JSON.stringify(bad.plan));assert.throws(()=>verifyACLPlan(bad),code("ACL_PLAN"));}
});
