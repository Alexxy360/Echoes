import assert from "node:assert/strict";
import { test } from "node:test";
import { DatabaseSync } from "node:sqlite";
import { sqlTableCount } from "../src/sqlite-schema.mjs";

test("metadata counts current main tables, not views/temp aliases, across schema changes and rollback", () => {
  const db = new DatabaseSync(":memory:");
  const storage = { sql: { exec: sql => ({ toArray: () => db.prepare(sql).all() }) } };
  try {
    db.exec("CREATE TABLE present(id INTEGER); CREATE VIEW view_only AS SELECT * FROM present; CREATE TEMP TABLE temp_only(id INTEGER)");
    assert.equal(sqlTableCount(storage, ["present", "missing", "view_only", "temp_only"]), 1);
    db.exec("BEGIN; CREATE TABLE missing(id INTEGER)");
    assert.equal(sqlTableCount(storage, ["present", "missing"]), 2);
    db.exec("ROLLBACK");
    assert.equal(sqlTableCount(storage, ["present", "missing"]), 1);
    db.exec("DROP TABLE present; CREATE VIEW present AS SELECT 1");
    assert.equal(sqlTableCount(storage, ["present"]), 0);
  } finally { db.close(); }
});

test("missing/unsupported or malformed metadata refuses instead of silently skipping cleanup", () => {
  for (const value of [[], null, [{ schema: "main", name: "a" }], [{ schema: "main", name: "a", type: "unknown" }]]) {
    assert.throws(() => sqlTableCount({ sql: { exec: () => ({ toArray: () => value }) } }, ["a"]), /SQL metadata is unavailable/);
  }
});
