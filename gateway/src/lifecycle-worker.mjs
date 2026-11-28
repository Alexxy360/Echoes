import worker, { CommunityAuthority as BaseAuthority } from "./community-worker.mjs";
import { isolatedGatewayScope } from "./gateway-trial-scope.mjs";
import { gatewayJSON } from "./gateway-http.mjs";

/** Separate service/DO namespace, actual production routes and domain components. No probe RPC. */
export class CommunityAuthority extends BaseAuthority {
  constructor(ctx, env) {
    super(ctx, isolatedGatewayScope(env) ? env : { ...env, GATEWAY_ENABLED: "0" });
  }
  fetch(request) {
    if (!isolatedGatewayScope(this.env)) return gatewayJSON({ error: "GATEWAY_DISABLED" }, 503);
    return super.fetch(request);
  }
  alarm() {
    if (!isolatedGatewayScope(this.env)) return;
    return super.alarm();
  }
}
export default {
  fetch(request, env, ctx) {
    if (!isolatedGatewayScope(env)) return gatewayJSON({ error: "GATEWAY_DISABLED" }, 503);
    return worker.fetch(request, env, ctx);
  },
};
