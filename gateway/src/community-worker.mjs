import { DurableObject } from "cloudflare:workers";
import { activeGatewayConfiguration, createGatewayRuntime, createGatewayLocalMaintenance,
  forwardGatewayRequest, handleAuthorityRequest, isGatewayAuthorityObject } from "./gateway-runtime.mjs";
import { createWorkerAvatarNormalizer } from "./avatar-codecs-workerd.mjs";
import { musicChartsPath, musicChartsResponse } from "./music-charts.mjs";

export default {
  fetch(request, env) {
    if (new URL(request.url).pathname === musicChartsPath && env.MUSIC_CHARTS_ENABLED === "1") {
      return musicChartsResponse(request, env);
    }
    return forwardGatewayRequest(request, env);
  },
};

export class CommunityAuthority extends DurableObject {
  #runtime;
  constructor(ctx, env) {
    super(ctx, env);
    if (!isGatewayAuthorityObject(env, ctx.id)) return;
    ctx.blockConcurrencyWhile(async () => {
      if (!activeGatewayConfiguration(env)) return;
      try {
        // Public storage requires its separate flag and key; missing configuration fails closed.
        this.#runtime = createGatewayRuntime(ctx.storage, env, { avatarNormalizerFactory: createWorkerAvatarNormalizer });
        await this.#runtime.maintenance.schedule();
      } catch { this.#runtime = undefined; }
    });
  }
  async fetch(request) {
    return handleAuthorityRequest(request, { runtime: this.#runtime, env: this.env, objectID: this.ctx.id });
  }
  async alarm() {
    if (!isGatewayAuthorityObject(this.env, this.ctx.id)) return;
    try {
      const maintenance = this.#runtime?.maintenance ?? createGatewayLocalMaintenance(this.ctx.storage, { env: this.env });
      const processor = activeGatewayConfiguration(this.env) ? this.#runtime?.processor : undefined;
      await maintenance.alarm({ processor });
    } catch { throw new Error("Gateway maintenance is unavailable."); }
  }
}
