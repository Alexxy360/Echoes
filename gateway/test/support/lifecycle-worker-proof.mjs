import worker, { CommunityAuthority } from "../../src/lifecycle-worker.mjs";
import { authorityName } from "../../src/gateway-runtime.mjs";

/** Local SQL observation only. Never part of the deployment bundle; provider outbound is denied. */
export class LifecycleProofAuthority extends CommunityAuthority {
  async fetch(request) {
    if (new URL(request.url).pathname === "/__tables") return Response.json({
      tables: this.ctx.storage.sql.exec("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name").toArray().map(r => r.name),
    });
    return super.fetch(request);
  }
}
export default {
  fetch(request, env, ctx) {
    if (new URL(request.url).pathname === "/__tables") return env.LIFECYCLE.get(env.LIFECYCLE.idFromName(authorityName)).fetch(new Request("https://echoes-authority.internal/__tables", request));
    // Model only trusted HTTPS/platform metadata on the local HTTP listener.
    const headers = new Headers(request.headers); headers.set("CF-Connecting-IP", "192.0.2.17");
    const forwarded = new Request("https://owned-synthetic.invalid" + new URL(request.url).pathname, { method: request.method, headers, body: request.body, redirect: "manual" });
    Object.defineProperty(forwarded, "cf", { value: { colo: "WAW" } });
    return worker.fetch(forwarded, env, ctx);
  },
};
