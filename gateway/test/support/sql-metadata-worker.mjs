import { DurableObject } from "cloudflare:workers";
import { AuthenticationState } from "../../src/authentication-state.mjs";
import { RenewalProofs } from "../../src/renewal-proofs.mjs";
import { PublicRecordRegistry } from "../../src/public-record-registry.mjs";
import { GatewayLimits } from "../../src/gateway-limits.mjs";
import { AccountDeletionState } from "../../src/account-deletion-state.mjs";
import { GatewayMaintenance } from "../../src/gateway-maintenance.mjs";
import { sqlTableCount } from "../../src/sqlite-schema.mjs";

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
        if (metering) operations.push({ read: cursor.rowsRead, written: cursor.rowsWritten });
        return { toArray: () => rows };
      } },
      transactionSync: action => this.ctx.storage.transactionSync(action),
      sync: () => this.ctx.storage.sync(), getAlarm: () => this.ctx.storage.getAlarm(),
      setAlarm: value => this.ctx.storage.setAlarm(value), deleteAlarm: () => this.ctx.storage.deleteAlarm(),
    };
    const clock = () => now;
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
