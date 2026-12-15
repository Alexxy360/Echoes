import { DurableObject } from "cloudflare:workers";
import { generateKeyPairSync, randomBytes, randomUUID } from "node:crypto";
import { AuthenticationState } from "../../src/authentication-state.mjs";
import { RenewalProofs } from "../../src/renewal-proofs.mjs";
import { PublicRecordRegistry } from "../../src/public-record-registry.mjs";
import { GatewayLimits } from "../../src/gateway-limits.mjs";
import { AccountDeletionState } from "../../src/account-deletion-state.mjs";
import { GatewayMaintenance } from "../../src/gateway-maintenance.mjs";
import { sqlTableCount } from "../../src/sqlite-schema.mjs";
import { createGatewayRuntime } from "../../src/gateway-runtime.mjs";
import { recordIdentity } from "../../src/public-record-schema.mjs";

function applicationBindings() {
  const privateKey = () => generateKeyPairSync("ec", { namedCurve: "prime256v1" })
    .privateKey.export({ type: "pkcs8", format: "pem" });
  const secret = () => randomBytes(32).toString("base64url");
  return {
    GATEWAY_MODE: "application", GATEWAY_DEPLOYMENT_ID: randomUUID(),
    GATEWAY_ENABLED: "1", GATEWAY_ENVIRONMENT: "development", ACCOUNT_DELETION_ENABLED: "1",
    PUBLIC_RECORDS_ENABLED: "1", PUBLIC_RETENTION_ENABLED: "1", COMMUNITY_ENABLED: "1",
    CLOUDKIT_CONTAINER: "iCloud.mpvEcho.Echo", CLOUDKIT_ENVIRONMENT: "development",
    CLOUDKIT_KEY_ID: "synthetic-public-v1", CLOUDKIT_PRIVATE_KEY: privateKey(),
    APPLE_SIGNIN_KEY_ID: "TESTKEY123", APPLE_SIGNIN_PRIVATE_KEY: privateKey(),
    AVATAR_READ_ENABLED: "1", AVATAR_DOWNLOAD_HOSTS_JSON: '["synthetic-avatar.icloud-content.com"]',
    REFRESH_ACTIVE_KEY_ID: "v1", REFRESH_KEYS_JSON: JSON.stringify({ v1: secret() }),
    RENEWAL_ACTIVE_KEY_ID: "v1", RENEWAL_KEYS_JSON: JSON.stringify({ v1: secret() }),
    REQUEST_BUDGET_KEY: secret(),
  };
}

// Local test entry only. Actual workerd SQL accounting; no provider or real credentials.
export default { fetch(request, env) { return env.METADATA.get(env.METADATA.idFromName("synthetic-metadata")).fetch(request); } };
export class MetadataAuthority extends DurableObject {
  async alarm() { throw new Error("Unexpected synthetic alarm."); }
  async fetch(request) {
    let now = Date.now(); const operations = [];
    let metering = false;
    const storage = {
      sql: { exec: (sql, ...args) => {
        const cursor = this.ctx.storage.sql.exec(sql, ...args), rows = cursor.toArray();
        if (metering) operations.push({ schemaProbe: sql.includes("sqlite_master"), read: cursor.rowsRead, written: cursor.rowsWritten });
        return { toArray: () => rows };
      } },
      transactionSync: action => this.ctx.storage.transactionSync(action),
      sync: () => this.ctx.storage.sync(), getAlarm: () => this.ctx.storage.getAlarm(),
      setAlarm: value => this.ctx.storage.setAlarm(value), deleteAlarm: () => this.ctx.storage.deleteAlarm(),
    };
    const clock = () => now;
    if (new URL(request.url).pathname === "/cold-maintenance") {
      const env = applicationBindings();
      let providerRequests = 0;
      const options = { clock, fetchImplementation: () => { providerRequests++; throw new Error("Unexpected provider request."); } };
      // Reopen an existing object. Photo tables remain after the feature is disabled.
      createGatewayRuntime(storage, env, options);
      env.AVATAR_READ_ENABLED = "0";
      delete env.AVATAR_DOWNLOAD_HOSTS_JSON;
      const registry = new PublicRecordRegistry(storage, { clock });
      const accountID = randomUUID();
      storage.sql.exec("INSERT INTO auth_accounts_v1(account_id,subject_hash) VALUES(?,?)", accountID, "a".repeat(64));
      storage.transactionSync(() => {
        for (let i = 0; i < 11; i++) {
          const ownerID = randomUUID(), identity = recordIdentity(ownerID, "message", randomUUID());
          storage.sql.exec(`INSERT INTO public_records_v1(record_name,account_id,kind,logical_key,phase,record_tag,generation,
            created_at,started_at,asset_claims) VALUES(?,?, 'message',?,'erased','synthetic-tag',0,?,?,0)`,
          identity.recordName, ownerID, identity.logicalKey, now, now);
          storage.sql.exec("INSERT INTO public_record_counts_v1(scope,value) VALUES(?,1)", ownerID);
        }
        storage.sql.exec("UPDATE public_record_counts_v1 SET value=11 WHERE scope='*'");
        for (let i = 0; i < 5; i++) {
          storage.sql.exec(`INSERT INTO auth_renewal_grants_v1(grant_id,token_hash,account_id,generation,expires_at,
            state,proof_key_id,proof_sequence) VALUES(?,?,?,0,?,'active','v1',0)`,
          randomUUID(), randomBytes(32).toString("hex"), accountID, now + 3600000);
        }
      });
      const messageID = randomUUID();
      const message = await registry.reserve({ accountID, kind: "message", logicalID: messageID, requestID: messageID, payloadHash: "b".repeat(64) });
      await registry.settle(message, "synthetic-tag");
      storage.sql.exec("INSERT INTO gateway_daily_v1(day,requests,heavy) VALUES(?,1,0)", Math.floor(now / 86400000));
      const schemaObjects = storage.sql.exec("SELECT COUNT(*) AS n FROM sqlite_master").toArray()[0].n;
      const rowsRead = items => items.reduce((sum, item) => sum + item.read, 0);
      try {
        metering = true;
        const runtime = createGatewayRuntime(storage, env, options);
        await runtime.maintenance.schedule();
        const startup = operations.splice(0);
        await runtime.maintenance.alarm({ processor: runtime.processor });
        return Response.json({ schemaObjects, startupRowsRead: rowsRead(startup), alarmRowsRead: rowsRead(operations),
          schemaProbeRowsRead: rowsRead([...startup, ...operations].filter(item => item.schemaProbe)), nextAlarm: await storage.getAlarm(),
          expectedAlarm: now + 60000, providerRequests });
      } finally { await storage.deleteAlarm(); }
    }
    if (new URL(request.url).pathname === "/admission") {
      const limits = new GatewayLimits(storage, { clock, mode: "application" });
      let accepted = 0;
      metering = true;
      for (let tick = 0; tick < 240; tick++) {
        for (let account = 0; account < 2; account++) {
          for (let call = 0; call < (tick % 2 === 0 ? 3 : 2); call++) {
            await limits.consume("a".repeat(64), { heavy: true }); accepted++;
          }
        }
        now += 15000;
      }
      return Response.json({ accepted, rowsRead: operations.reduce((n, o) => n + o.read, 0),
        rowsWritten: operations.reduce((n, o) => n + o.written, 0),
        databaseBytes: this.ctx.storage.sql.databaseSize, providerRequests: 0 });
    }
    new AuthenticationState(storage, { clock, renewalProofs: new RenewalProofs({ activeKeyID: "synthetic",
      keys: { synthetic: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" } }) });
    const registry = new PublicRecordRegistry(storage, { clock });
    const limits = new GatewayLimits(storage, { clock }), deletions = new AccountDeletionState(storage, { clock });
    const maintenance = new GatewayMaintenance(storage, { clock, limits, deletions });
    storage.sql.exec("INSERT INTO gateway_daily_v1(day,requests,heavy) VALUES(?,1,0)", Math.floor(now / 86400000));
    try {
      metering = true;
      await maintenance.alarm({ retention: {
        prepare: () => registry.backfillRetention(),
        schedule: () => registry.retentionSchedule(),
        step() { throw new Error("An idle database has no records due for retention."); },
      } });
      const alarmRowsRead = operations.reduce((sum, op) => sum + op.read, 0), nextAlarm = await storage.getAlarm();
      operations.length = 0;
      const count = sqlTableCount(storage, ["auth_sessions_v1", "auth_accounts_v1", "missing_table"]);
      const metadataRowsRead = operations.reduce((sum, op) => sum + op.read, 0);
      const metadataRowsWritten = operations.reduce((sum, op) => sum + op.written, 0);
      const legacy = this.ctx.storage.sql.exec("SELECT name FROM sqlite_master WHERE type='table' AND name IN ('auth_sessions_v1','auth_accounts_v1','missing_table')");
      const legacyCount = legacy.toArray().length, legacyRowsRead = legacy.rowsRead;
      return Response.json({ alarmRowsRead, nextAlarm, expectedAlarm: now + 60000,
        count, legacyCount, metadataRowsRead, metadataRowsWritten, legacyRowsRead });
    } finally { await storage.deleteAlarm(); }
  }
}
