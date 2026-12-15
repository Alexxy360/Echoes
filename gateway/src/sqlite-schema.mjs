/** Read current schema metadata without billed sqlite_master scans or a stale table cache. */
export function sqlTableCount(storage, names) {
  if (!Array.isArray(names) || !names.length || names.some(name => typeof name !== "string" || !name) ||
      new Set(names).size !== names.length) throw new Error("SQL metadata is unavailable.");
  const rows = storage.sql.exec("PRAGMA main.table_list").toArray();
  // Unknown PRAGMAs may silently return no result. SQLite exposes its own schema table even in a fresh database.
  if (!Array.isArray(rows) || !rows.length || rows.some(row => !row || typeof row.schema !== "string" ||
      typeof row.name !== "string" || !["table", "view", "virtual", "shadow"].includes(row.type))) {
    throw new Error("SQL metadata is unavailable.");
  }
  const tables = new Set(rows.filter(row => row.schema === "main" && row.type !== "view").map(row => row.name));
  return names.filter(name => tables.has(name)).length;
}
