import { gatewayDeployment } from "./gateway-deployment.mjs";
import { gatewayAuthorityName, gatewayCheckpointName } from "./gateway-trial-scope.mjs";

/** A restored/copied SQLite instance cannot silently adopt a different CloudKit deployment. */
export function bindGatewayDeployment(storage, env, { initialize = true } = {}) {
  const scope = gatewayDeployment(env);
  if (env.CLOUDKIT_CONTAINER !== "iCloud.mpvEcho.Echo") throw new Error("Gateway deployment is unavailable.");
  const expected = JSON.stringify({ version: 1, container: env.CLOUDKIT_CONTAINER, environment: scope.environment,
    mode: scope.mode, authority: gatewayAuthorityName(env), checkpoint: gatewayCheckpointName(env) });
  storage.transactionSync(() => {
    const tables = storage.sql.exec("PRAGMA main.table_list").toArray();
    if (!Array.isArray(tables) || !tables.length || tables.some(row => row.schema !== "main" && row.schema !== "temp" || typeof row.name !== "string")) throw new Error("Gateway deployment is unavailable.");
    const present = tables.some(row => row.schema === "main" && row.name === "gateway_deployment_v1" && row.type === "table");
    if (present) {
      const rows = storage.sql.exec("SELECT singleton,binding FROM gateway_deployment_v1").toArray();
      if (rows.length !== 1 || rows[0].singleton !== 1 || rows[0].binding !== expected) throw new Error("Gateway deployment is unavailable.");
      return;
    }
    // Historical trial instances were exclusively Development. Application mode, in either
    // environment, may bind only an empty instance; it never adopts a previous trial's state.
    const nonempty = tables.some(row => row.schema === "main" && !["sqlite_schema", "sqlite_sequence", "_cf_KV"].includes(row.name));
    if (!initialize || scope.mode === "application" && nonempty) throw new Error("Gateway deployment is unavailable.");
    storage.sql.exec("CREATE TABLE gateway_deployment_v1 (singleton INTEGER PRIMARY KEY CHECK(singleton=1), binding TEXT NOT NULL)");
    storage.sql.exec("INSERT INTO gateway_deployment_v1(singleton,binding) VALUES(1,?)", expected);
  });
}
