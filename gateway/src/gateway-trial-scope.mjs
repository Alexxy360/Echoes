import { gatewayDeployment } from "./gateway-deployment.mjs";
import { checkpointRecordName } from "./public-registry-checkpoint.mjs";

/** Trusted Development deployment configuration, never a header/body/URL selector. */
export function isolatedGatewayScope(env) {
  try { const scope = gatewayDeployment(env); return scope.mode === "development" && scope.id !== ""; }
  catch { return false; }
}
export function gatewayCheckpointName(env) {
  const scope = gatewayDeployment(env);
  if (scope.mode === "application") return `community-registry-checkpoint-${scope.environment}-v1-${scope.id}`;
  if (scope.id === "") return checkpointRecordName;
  if (!isolatedGatewayScope(env)) throw new Error("Invalid Development trial scope.");
  return "community-registry-checkpoint-trial-v1-" + env.GATEWAY_TRIAL_ID;
}

export const defaultGatewayAuthorityName = "echoes-auth-authority-development-v1";
/** One configured trial owns one named SQLite instance. Never chosen from an HTTP request. */
export function gatewayAuthorityName(env) {
  const scope = gatewayDeployment(env);
  if (scope.mode === "application") return `echoes-community-${scope.environment}-v1-${scope.id}`;
  if (scope.id === "") return defaultGatewayAuthorityName;
  if (!isolatedGatewayScope(env)) throw new Error("Invalid Development trial scope.");
  return "echoes-community-trial-v1-" + env.GATEWAY_TRIAL_ID;
}
