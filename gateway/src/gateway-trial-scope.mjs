import { publicUUID } from "./public-record-schema.mjs";
import { checkpointRecordName } from "./public-registry-checkpoint.mjs";

/** Trusted Development deployment configuration, never a header/body/URL selector. */
export function isolatedGatewayScope(env) {
  return typeof env?.GATEWAY_TRIAL_ID === "string" && publicUUID.test(env.GATEWAY_TRIAL_ID);
}
export function gatewayCheckpointName(env) {
  if (env.GATEWAY_TRIAL_ID === undefined || env.GATEWAY_TRIAL_ID === "") return checkpointRecordName;
  if (!isolatedGatewayScope(env)) throw new Error("Invalid Development trial scope.");
  return "community-registry-checkpoint-trial-v1-" + env.GATEWAY_TRIAL_ID;
}

export const defaultGatewayAuthorityName = "echoes-auth-authority-development-v1";
/** One configured trial owns one named SQLite instance. Never chosen from an HTTP request. */
export function gatewayAuthorityName(env) {
  if (env.GATEWAY_TRIAL_ID === undefined || env.GATEWAY_TRIAL_ID === "") return defaultGatewayAuthorityName;
  if (!isolatedGatewayScope(env)) throw new Error("Invalid Development trial scope.");
  return "echoes-community-trial-v1-" + env.GATEWAY_TRIAL_ID;
}
