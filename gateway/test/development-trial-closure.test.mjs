import { strict as assert } from "node:assert";
import { test } from "node:test";
import { readFile, mkdtemp, writeFile, rm, stat } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import {
  validatePlan,
  closureAtUTC,
  closeTrial,
  secretNames,
  service,
} from "../scripts/close-community-development-trial.mjs";
const config = JSON.parse(
  await readFile(
    new URL("../wrangler.lifecycle.jsonc", import.meta.url),
    "utf8",
  ),
);
const review = {
  namespaceID: "bd06dae982424319823d1a2cad3f56b2",
  trialID: "a6000000-0000-4000-8000-000000000001",
};
const plain = { ...config.vars };
for (const name of [
  "GATEWAY_ENABLED",
  "ACCOUNT_DELETION_ENABLED",
  "PUBLIC_RECORDS_ENABLED",
  "PUBLIC_RETENTION_ENABLED",
  "COMMUNITY_ENABLED",
])
  plain[name] = "1";
const at = Date.UTC(2026, 11, 1, 16);
plain.GATEWAY_TRIAL_ID = review.trialID;
plain.GATEWAY_EXPIRES_AT = new Date(at + 10800000).toISOString();
const plan = {
  service,
  namespaceID: review.namespaceID,
  trialID: review.trialID,
  startedAtUTC: new Date(at).toISOString(),
  deadlineUTC: plain.GATEWAY_EXPIRES_AT,
  plainText: plain,
};
function fixture({
  namespace = review.namespaceID,
  unknownSecret = false,
  failDelete = false,
  ignoreFlags = false,
} = {}) {
  let intent = false,
    receipt = null;
  const calls = [];
  let route = { enabled: true, previews_enabled: false };
  let settings = {
    bindings: [
      ...Object.entries(plain).map(([name, text]) => ({
        name,
        text,
        type: "plain_text",
      })),
      {
        name: "COMMUNITY_AUTHORITY",
        type: "durable_object_namespace",
        class_name: "CommunityAuthority",
        namespace_id: namespace,
      },
      ...secretNames.map((name) => ({ name, type: "secret_text" })),
      ...(unknownSecret ? [{ name: "OTHER_SECRET", type: "secret_text" }] : []),
    ],
    logpush: false,
    observability: { enabled: false },
  };
  const api = async (method, path, options = {}) => {
    calls.push([method, path]);
    assert(calls.length <= 11);
    if (method !== "GET") assert(intent, "intent must precede every mutation");
    if (method === "GET" && path.endsWith("/settings"))
      return structuredClone(settings);
    if (method === "GET" && path.endsWith("/subdomain"))
      return structuredClone(route);
    if (method === "POST" && path.endsWith("/subdomain")) {
      assert.deepEqual(options.json, {
        enabled: false,
        previews_enabled: false,
      });
      route = { ...options.json };
      return route;
    }
    if (method === "DELETE") {
      assert.equal(route.enabled, false);
      assert.equal(route.previews_enabled, false);
      const name = path.split("/").at(-1);
      assert(secretNames.includes(name));
      if (failDelete)
        throw Object.assign(new Error("uncertain transport"), {
          code: "SYNTHETIC_UNCERTAIN",
        });
      settings.bindings = settings.bindings.filter((b) => b.name !== name);
      return null;
    }
    if (method === "PATCH" && path.endsWith("/settings")) {
      assert.equal(
        settings.bindings.filter((b) => b.type === "secret_text").length,
        0,
      );
      const value = JSON.parse(await options.form.get("settings").text());
      assert.equal(value.logpush, false);
      assert.equal(value.observability.enabled, false);
      assert(!value.bindings.some((b) => b.type === "secret_text"));
      if (!ignoreFlags)
        settings = {
          ...value,
          bindings: value.bindings.map((b) =>
            b.type === "durable_object_namespace"
              ? { ...b, namespace_id: namespace }
              : b,
          ),
        };
      return structuredClone(settings);
    }
    assert.fail("Unexpected path or method");
  };
  return {
    api,
    calls,
    recordIntent: async () => {
      assert.equal(intent, false);
      intent = true;
    },
    recordReceipt: async (r) => {
      receipt = r;
    },
    getReceipt: () => receipt,
  };
}
test("closure disables route before deleting only its five secrets and verifies every final flag", async () => {
  const f = fixture();
  const receipt = await closeTrial({ plan, ...f });
  assert.equal(receipt.activeSecretBindings, 0);
  assert.equal(receipt.flagsOff, 13);
  assert.equal(f.calls.length, 11);
  assert.equal(f.calls.filter((c) => c[0] === "DELETE").length, 5);
  assert(f.getReceipt());
});
for (const [options, code] of [
  [{ namespace: "different" }, "NAMESPACE"],
  [{ unknownSecret: true }, "UNKNOWN_SECRET"],
]) {
  test(`${code} refuses closure before any remote mutation`, async () => {
    const f = fixture(options);
    await assert.rejects(closeTrial({ plan, ...f }), (e) => e.code === code);
    assert.deepEqual(
      f.calls.map((c) => c[0]),
      ["GET"],
    );
    assert.equal(f.getReceipt(), null);
  });
}
test("uncertain deletion is not retried and cannot claim closure", async () => {
  const f = fixture({ failDelete: true });
  await assert.rejects(
    closeTrial({ plan, ...f }),
    (e) => e.code === "SYNTHETIC_UNCERTAIN",
  );
  assert.equal(f.calls.filter((c) => c[0] === "DELETE").length, 1);
  assert.equal(f.getReceipt(), null);
});
test("provider ACK without final disabled flags does not produce a success receipt", async () => {
  const f = fixture({ ignoreFlags: true });
  await assert.rejects(
    closeTrial({ plan, ...f }),
    (e) => e.code === "CLOSURE_NOT_CONFIRMED",
  );
  assert.equal(f.getReceipt(), null);
});
test("scope longer than three hours is refused", () => {
  assert.throws(() =>
    validatePlan({
      ...plan,
      deadlineUTC: new Date(at + 10800001).toISOString(),
    }),
  );
});
test("missing deployment credential prevents arming the timer before activation", async () => {
  const root = await mkdtemp(join(tmpdir(), "echoes-closure-missing-token-"));
  try {
    const start = Date.now(),
      deadline = new Date(start + 300000).toISOString();
    const localPlan = {
      ...plan,
      startedAtUTC: new Date(start).toISOString(),
      deadlineUTC: deadline,
      plainText: { ...plain, GATEWAY_EXPIRES_AT: deadline },
    };
    await writeFile(
      join(root, "frozen-execution.json"),
      JSON.stringify(localPlan),
      { mode: 0o600 },
    );
    await writeFile(
      join(root, "activation-consent.json"),
      JSON.stringify({
        approved: true,
        service,
        trialID: plan.trialID,
        deadlineUTC: deadline,
        allowIndependentClosure: true,
        secretNames,
      }),
      { mode: 0o600 },
    );
    // Synthetic consent fixture only. No token exists, so this child cannot issue an API call.
    await assert.rejects(
      promisify(execFile)(
        process.execPath,
        [
          new URL(
            "../scripts/close-community-development-trial.mjs",
            import.meta.url,
          ).pathname,
          "--arm",
          join(root, "frozen-execution.json"),
        ],
        { timeout: 5000 },
      ),
      (error) => {
        assert.equal(error.code, 1);
        assert.match(error.stderr, /ENOENT/);
        return true;
      },
    );
    await assert.rejects(
      stat(join(root, "closure-armed.json")),
      (e) => e.code === "ENOENT",
    );
  } finally {
    await rm(root, { recursive: true, force: true });
  }
});

test("independent closure starts three minutes before the immutable HTTP deadline", () => {
  assert.equal(
    Date.parse(plan.deadlineUTC) - Date.parse(closureAtUTC(plan)),
    180000,
  );
});
test("unknown feature flags and plaintext secret names are refused", () => {
  const renamed = { ...plain, SOMETHING_ENABLED: "0" };
  delete renamed.AVATAR_READ_ENABLED;
  for (const invalid of [
    renamed,
    { ...plain, CLOUDKIT_PRIVATE_KEY: "synthetic" },
    { ...plain, GATEWAY_ENABLED: "true" },
  ]) {
    assert.throws(
      () => validatePlan({ ...plan, plainText: invalid }),
      (error) => error.code === "PLAN_BINDINGS",
    );
  }
});
