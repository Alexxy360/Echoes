import worker, { CommunityAuthority } from "../../src/community-worker.mjs";
import { gatewayAuthorityName } from "../../src/gateway-trial-scope.mjs";

/** Test-only observation of the real application authority. All provider outbound is denied. */
export class DeploymentProofAuthority extends CommunityAuthority {
  fetch(request) {
    if (new URL(request.url).pathname === "/__binding") return Response.json({
      bindings: this.ctx.storage.sql.exec("SELECT binding FROM gateway_deployment_v1").toArray().map(row => JSON.parse(row.binding)),
    });
    return super.fetch(request);
  }
}
export default { fetch(request, env, ctx) {
  const path = new URL(request.url).pathname;
  if (path === "/__binding") return env.COMMUNITY_AUTHORITY.get(env.COMMUNITY_AUTHORITY.idFromName(gatewayAuthorityName(env)))
    .fetch(new Request("https://echoes-authority.internal/__binding"));
  const headers = new Headers(request.headers); headers.set("CF-Connecting-IP", "192.0.2.17");
  const incoming = new Request("https://owned-synthetic.invalid" + path, { method: request.method, headers, body: request.body, redirect: "manual" });
  Object.defineProperty(incoming, "cf", { value: { colo: "WAW" } });
  return worker.fetch(incoming, env, ctx);
} };
