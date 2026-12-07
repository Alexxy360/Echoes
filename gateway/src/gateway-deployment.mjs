import { publicUUID } from "./public-record-schema.mjs";

export const gatewayEnvironmentHeader = "X-Echoes-Environment";
/** Deployment input is trusted Worker configuration. HTTP headers never choose a target. */
export function gatewayDeployment(env) {
  if (!env || typeof env !== "object") throw new Error("Gateway deployment is unavailable.");
  const empty = value => value === undefined || value === "";
  if (env.GATEWAY_MODE === "application") {
    if (!["development", "production"].includes(env.GATEWAY_ENVIRONMENT) ||
        env.CLOUDKIT_ENVIRONMENT !== env.GATEWAY_ENVIRONMENT ||
        typeof env.GATEWAY_DEPLOYMENT_ID !== "string" || !publicUUID.test(env.GATEWAY_DEPLOYMENT_ID) ||
        !empty(env.GATEWAY_TRIAL_ID) || !empty(env.GATEWAY_EXPIRES_AT)) throw new Error("Gateway deployment is unavailable.");
    return Object.freeze({ mode: "application", environment: env.GATEWAY_ENVIRONMENT, id: env.GATEWAY_DEPLOYMENT_ID });
  }
  if (env.GATEWAY_MODE !== undefined && env.GATEWAY_MODE !== "development" ||
      env.GATEWAY_ENVIRONMENT !== undefined && env.GATEWAY_ENVIRONMENT !== "development" ||
      env.CLOUDKIT_ENVIRONMENT !== undefined && env.CLOUDKIT_ENVIRONMENT !== "development" ||
      !empty(env.GATEWAY_DEPLOYMENT_ID) || !empty(env.GATEWAY_TRIAL_ID) &&
      (typeof env.GATEWAY_TRIAL_ID !== "string" || !publicUUID.test(env.GATEWAY_TRIAL_ID))) throw new Error("Gateway deployment is unavailable.");
  return Object.freeze({ mode: "development", environment: "development", id: env.GATEWAY_TRIAL_ID || "" });
}
export function matchesGatewayEnvironment(request, config) {
  return request.headers.get(gatewayEnvironmentHeader) === config.environment;
}
export function sameGatewayDeployment(a, b) {
  return a !== null && a !== undefined && b !== null && b !== undefined &&
    a.mode === b.mode && a.environment === b.environment && a.authorityName === b.authorityName &&
    a.checkpointName === b.checkpointName && a.deadline === b.deadline;
}
