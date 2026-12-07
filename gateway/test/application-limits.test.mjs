import assert from "node:assert/strict";
import test from "node:test";
import { DatabaseSync } from "node:sqlite";
import { GatewayLimits } from "../src/gateway-limits.mjs";

function fixture(mode) {
  const db = new DatabaseSync(":memory:"); let now = 1800000000000;
  const storage = {
    sql: { exec(sql, ...args) { const rows = db.prepare(sql).all(...args); return { toArray: () => rows }; } },
    transactionSync(action) { db.exec("BEGIN IMMEDIATE"); try { const r = action(); db.exec("COMMIT"); return r; } catch (e) { db.exec("ROLLBACK"); throw e; } },
    sync: async () => {},
  };
  const clock = () => now;
  return { db, storage, clock, limits: new GatewayLimits(storage, { clock, ...(mode === undefined ? {} : { mode }) }),
    advance(ms) { now += ms; }, close() { db.close(); } };
}
const network = "a".repeat(64), limited = e => e.code === "RATE_LIMITED";

test("application admission supports two foreground map/chat clients on one network for a full hour", async () => {
  const f = fixture("application");
  try {
    // Two area reads and, every30s, a presence renewal per account. No provider IO.
    for (let tick = 0; tick < 240; tick++) {
      for (let account = 0; account < 2; account++) {
        await f.limits.consume(network, { heavy: true });
        await f.limits.consume(network, { heavy: true });
        if (tick % 2 === 0) await f.limits.consume(network, { heavy: true });
      }
      f.advance(15000);
    }
    const row = f.db.prepare("SELECT requests,heavy FROM gateway_daily_v1").get();
    assert.equal(row.requests, 1200); assert.equal(row.heavy, 1200);
  } finally { f.close(); }
});

test("default diagnostic limits still reject the thirteenth shared-network heavy request", async () => {
  const f = fixture();
  try {
    for (let i = 0; i < 12; i++) await f.limits.consume(network, { heavy: true });
    await assert.rejects(() => f.limits.consume(network, { heavy: true }), limited);
  } finally { f.close(); }
});

test("switching trusted admission mode preserves existing daily counters instead of resetting budgets", async () => {
  const f = fixture();
  try {
    const day = Math.floor(f.clock() / 86400000);
    f.db.prepare("INSERT INTO gateway_daily_v1 VALUES(?,300,300)").run(day);
    await assert.rejects(() => f.limits.consume(network, { heavy: true }), limited);
    const app = new GatewayLimits(f.storage, { clock: f.clock, mode: "application" });
    await app.consume(network, { heavy: true });
    assert.equal(f.db.prepare("SELECT heavy FROM gateway_daily_v1").get().heavy, 301);
    await assert.rejects(() => f.limits.consume(network, { heavy: true }), limited);
    assert.equal(f.db.prepare("SELECT heavy FROM gateway_daily_v1").get().heavy, 301);
  } finally { f.close(); }
});

test("application heavy daily ceiling remains persistent and resets only on the next UTC day", async () => {
  const f = fixture("application");
  try {
    const day = Math.floor(f.clock() / 86400000);
    f.db.prepare("INSERT INTO gateway_daily_v1 VALUES(?,7999,7999)").run(day);
    await f.limits.consume(network, { heavy: true });
    await assert.rejects(() => f.limits.consume(network, { heavy: true }), limited);
    assert.equal(f.db.prepare("SELECT heavy FROM gateway_daily_v1 WHERE day=?").get(day).heavy, 8000);
    f.advance((day + 1) * 86400000 - f.clock());
    await f.limits.consume(network, { heavy: true });
    assert.equal(f.db.prepare("SELECT heavy FROM gateway_daily_v1 WHERE day=?").get(day + 1).heavy, 1);
  } finally { f.close(); }
});

test("application total cap and per-network heavy cap still bound rejected and unauthenticated traffic", async () => {
  const f = fixture("application");
  try {
    for (let i = 0; i < 60; i++) await f.limits.consume(network, { heavy: true });
    await assert.rejects(() => f.limits.consume(network, { heavy: true }), limited);
    await f.limits.consume("b".repeat(64), { heavy: true });
    f.db.prepare("UPDATE gateway_daily_v1 SET requests=9999").run();
    await f.limits.consume("b".repeat(64));
    await assert.rejects(() => f.limits.consume("c".repeat(64)), limited);
    assert.equal(f.db.prepare("SELECT requests FROM gateway_daily_v1").get().requests, 10000);
  } finally { f.close(); }
});

test("unknown and prototype admission modes fail before any storage access", () => {
  let calls = 0;
  const storage = { sql: { exec() { calls++; throw Error(); } }, transactionSync: action => action(), sync: async () => {} };
  for (const mode of ["", "production", "__proto__", {}, null, 1]) assert.throws(() => new GatewayLimits(storage, { mode }));
  assert.equal(calls, 0);
});
