import { readFile, lstat, open } from "node:fs/promises";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const account = "3f9b8653a6c3d3b747361243345e4967";
export const service = "echoes-lifecycle-development";
const namespace = "bd06dae982424319823d1a2cad3f56b2";
const prefix = `/workers/scripts/${service}`;
export const secretNames = [
  "APPLE_SIGNIN_PRIVATE_KEY",
  "CLOUDKIT_PRIVATE_KEY",
  "REFRESH_KEYS_JSON",
  "RENEWAL_KEYS_JSON",
  "REQUEST_BUDGET_KEY",
].sort();
const requireScope = (ok, code) => {
  if (!ok)
    throw Object.assign(
      new Error("Development closure refused or incomplete."),
      { code },
    );
};
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const flagNames = [
  "GATEWAY_ENABLED",
  "ACCOUNT_DELETION_ENABLED",
  "PUBLIC_RECORDS_ENABLED",
  "PUBLIC_RETENTION_ENABLED",
  "COMMUNITY_ENABLED",
  "AVATAR_READ_ENABLED",
  "AVATAR_REPORT_ENABLED",
  "AVATAR_REPORT_CANCEL_ENABLED",
  "AVATAR_OWNER_PREVIEW_ENABLED",
  "AVATAR_UPLOAD_ENABLED",
  "AVATAR_REVIEW_ENABLED",
  "AVATAR_REPORT_REVIEW_ENABLED",
  "REPORT_REVIEW_ENABLED",
].sort();
const closureLeadMilliseconds = 180000;
export const closureAtUTC = (plan) =>
  new Date(
    Date.parse(plan.deadlineUTC) - closureLeadMilliseconds,
  ).toISOString();

export function validatePlan(plan) {
  requireScope(
    plan.service === service &&
      plan.namespaceID === namespace &&
      /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/.test(plan.trialID ?? ""),
    "PLAN_SCOPE",
  );
  const start = Date.parse(plan.startedAtUTC),
    end = Date.parse(plan.deadlineUTC);
  requireScope(
    Number.isSafeInteger(start) &&
      Number.isSafeInteger(end) &&
      end - start > closureLeadMilliseconds &&
      end - start <= 10800000,
    "PLAN_WINDOW",
  );
  requireScope(
    plan.plainText?.GATEWAY_TRIAL_ID === plan.trialID &&
      plan.plainText?.GATEWAY_EXPIRES_AT === plan.deadlineUTC &&
      plan.plainText?.CLOUDKIT_ENVIRONMENT === "development" &&
      plan.plainText?.CLOUDKIT_CONTAINER === "iCloud.mpvEcho.Echo",
    "PLAN_CONFIGURATION",
  );
  requireScope(
    Object.values(plan.plainText).every(
      (v) => typeof v === "string" && v.length <= 4096,
    ) &&
      same(
        Object.keys(plan.plainText)
          .filter((k) => k.endsWith("_ENABLED"))
          .sort(),
        flagNames,
      ) &&
      flagNames.every((k) => ["0", "1"].includes(plan.plainText[k])) &&
      !secretNames.some((k) => Object.hasOwn(plan.plainText, k)),
    "PLAN_BINDINGS",
  );
  return plan;
}
function inspect(settings, plan) {
  const bindings = settings.bindings;
  requireScope(
    Array.isArray(bindings) &&
      new Set(bindings.map((b) => b.name)).size === bindings.length,
    "BINDINGS",
  );
  requireScope(
    bindings.every((b) =>
      ["plain_text", "secret_text", "durable_object_namespace"].includes(
        b.type,
      ),
    ),
    "UNKNOWN_BINDING",
  );
  const durable = bindings.filter((b) => b.type === "durable_object_namespace");
  requireScope(
    durable.length === 1 &&
      durable[0].name === "COMMUNITY_AUTHORITY" &&
      durable[0].class_name === "CommunityAuthority" &&
      durable[0].namespace_id === namespace,
    "NAMESPACE",
  );
  const plain = Object.fromEntries(
    bindings
      .filter((b) => b.type === "plain_text")
      .map((b) => [b.name, b.text]),
  );
  requireScope(
    same(Object.keys(plain).sort(), Object.keys(plan.plainText).sort()),
    "PLAIN_NAMES",
  );
  requireScope(
    Object.entries(plain).every(([k, v]) =>
      k.endsWith("_ENABLED")
        ? ["0", plan.plainText[k]].includes(v)
        : v === plan.plainText[k],
    ),
    "REMOTE_SCOPE_CHANGED",
  );
  const secrets = bindings
    .filter((b) => b.type === "secret_text")
    .map((b) => b.name)
    .sort();
  requireScope(
    secrets.every((n) => secretNames.includes(n)),
    "UNKNOWN_SECRET",
  );
  return { plain, secrets };
}

// Only configuration and credential bindings are changed. No SQL, CloudKit or storage call exists.
export async function closeTrial({ plan, api, recordIntent, recordReceipt }) {
  validatePlan(plan);
  const first = inspect(await api("GET", `${prefix}/settings`), plan);
  await api("GET", `${prefix}/subdomain`);
  await recordIntent({
    service,
    trialID: plan.trialID,
    namespaceID: namespace,
    maximumRequests: 11,
  });
  await api("POST", `${prefix}/subdomain`, {
    json: { enabled: false, previews_enabled: false },
  });
  for (const name of first.secrets)
    await api("DELETE", `${prefix}/secrets/${name}`);
  const bindings = Object.entries(first.plain).map(([name, text]) => ({
    name,
    type: "plain_text",
    text: name.endsWith("_ENABLED") ? "0" : text,
  }));
  bindings.push({
    name: "COMMUNITY_AUTHORITY",
    type: "durable_object_namespace",
    class_name: "CommunityAuthority",
  });
  const form = new FormData();
  form.set(
    "settings",
    new Blob(
      [
        JSON.stringify({
          bindings,
          logpush: false,
          observability: { enabled: false },
        }),
      ],
      { type: "application/json" },
    ),
  );
  await api("PATCH", `${prefix}/settings`, { form });
  const finalSettings = await api("GET", `${prefix}/settings`),
    final = inspect(finalSettings, plan);
  const route = await api("GET", `${prefix}/subdomain`);
  requireScope(
    final.secrets.length === 0 &&
      Object.entries(final.plain).every(
        ([k, v]) => !k.endsWith("_ENABLED") || v === "0",
      ) &&
      !finalSettings.logpush &&
      !finalSettings.observability?.enabled &&
      route.enabled === false &&
      route.previews_enabled === false,
    "CLOSURE_NOT_CONFIRMED",
  );
  const receipt = {
    service,
    trialID: plan.trialID,
    namespaceID: namespace,
    flagsOff: 13,
    activeSecretBindings: 0,
    workerURL: false,
    previewURL: false,
    confirmedAtUTC: new Date().toISOString(),
    historicalProviderCopiesRemoved: false,
  };
  await recordReceipt(receipt);
  return receipt;
}

async function privateRead(path, maximum) {
  const stat = await lstat(path);
  requireScope(
    stat.isFile() &&
      !stat.isSymbolicLink() &&
      !(stat.mode & 0o077) &&
      stat.size <= maximum,
    "PRIVATE_FILE",
  );
  return readFile(path, "utf8");
}
async function exclusive(path, value) {
  const file = await open(path, "wx", 0o600);
  try {
    await file.writeFile(JSON.stringify(value, null, 2) + "\n");
    await file.sync();
  } finally {
    await file.close();
  }
}
async function main() {
  const mode = process.argv[2];
  if (!["--arm", "--close"].includes(mode)) {
    console.log(
      JSON.stringify({
        status: "prepared_disabled_until_concrete_consent",
        service,
        requests: 0,
        maximumClosureRequests: 11,
      }),
    );
    return;
  }
  const planPath = resolve(process.argv[3] ?? ""),
    root = dirname(planPath);
  requireScope(planPath.endsWith("/frozen-execution.json"), "PLAN_FILE");
  const plan = validatePlan(JSON.parse(await privateRead(planPath, 16384)));
  const consent = JSON.parse(
    await privateRead(root + "/activation-consent.json", 16384),
  );
  requireScope(
    consent.approved === true &&
      consent.service === service &&
      consent.trialID === plan.trialID &&
      consent.deadlineUTC === plan.deadlineUTC &&
      consent.allowIndependentClosure === true &&
      same(consent.secretNames?.slice().sort(), secretNames),
    "CONCRETE_CONSENT",
  );
  const token = (
    await privateRead(root + "/deployment-token.txt", 2048)
  ).trim();
  requireScope(token.length >= 16 && !/[\r\n]/.test(token), "TOKEN_FORMAT");
  if (mode === "--arm") {
    requireScope(
      Date.now() < Date.parse(closureAtUTC(plan)) &&
        Date.parse(plan.deadlineUTC) - Date.now() <= 10800000,
      "ARM_WINDOW",
    );
    await exclusive(root + "/closure-armed.json", {
      service,
      trialID: plan.trialID,
      deadlineUTC: plan.deadlineUTC,
      PID: process.pid,
      closeAtUTC: closureAtUTC(plan),
      armedAtUTC: new Date().toISOString(),
    });
    while (Date.now() < Date.parse(closureAtUTC(plan)))
      await new Promise((resolve) =>
        setTimeout(
          resolve,
          Math.min(30000, Date.parse(closureAtUTC(plan)) - Date.now()),
        ),
      );
  }
  let requests = 0;
  const api = async (method, path, body = {}) => {
    const allowed = new Set([
      `GET ${prefix}/settings`,
      `GET ${prefix}/subdomain`,
      `POST ${prefix}/subdomain`,
      `PATCH ${prefix}/settings`,
      ...secretNames.map((name) => `DELETE ${prefix}/secrets/${name}`),
    ]);
    requireScope(
      allowed.has(`${method} ${path}`) && ++requests <= 11,
      "REQUEST_SCOPE_OR_BUDGET",
    );
    const headers = {
      Authorization: `Bearer ${token}`,
      "User-Agent": "Echoes-Development-Closure/1",
    };
    if (body.json) headers["Content-Type"] = "application/json";
    const response = await fetch(
      `https://api.cloudflare.com/client/v4/accounts/${account}${path}`,
      {
        method,
        headers,
        body: body.form ?? (body.json ? JSON.stringify(body.json) : undefined),
        redirect: "manual",
        signal: AbortSignal.timeout(15000),
      },
    );
    const reader = response.body?.getReader();
    let total = 0;
    const chunks = [];
    requireScope(reader, "EMPTY_RESPONSE");
    try {
      while (true) {
        const next = await reader.read();
        if (next.done) break;
        total += next.value.length;
        requireScope(total <= 65536, "RESPONSE_LIMIT");
        chunks.push(next.value);
      }
    } catch (error) {
      await reader.cancel().catch(() => {});
      throw error;
    }
    const value = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    requireScope(response.ok && value.success === true, "CF_OPERATION_FAILED");
    return value.result;
  };
  try {
    const receipt = await closeTrial({
      plan,
      api,
      recordIntent: (value) => exclusive(root + "/closure-intent.json", value),
      recordReceipt: (value) =>
        exclusive(root + "/closure-receipt.json", { ...value, requests }),
    });
    console.log(
      JSON.stringify({
        status: "closed_and_confirmed",
        service,
        requests,
        activeSecretBindings: receipt.activeSecretBindings,
      }),
    );
  } catch (error) {
    await exclusive(root + "/closure-incomplete.json", {
      service,
      trialID: plan.trialID,
      atUTC: new Date().toISOString(),
      requests,
      code: error.code ?? "STEP_FAILED",
      noAutomaticRetry: true,
    }).catch(() => {});
    throw error;
  }
}
if (
  process.argv[1] &&
  resolve(process.argv[1]) === fileURLToPath(import.meta.url)
) {
  main().catch((error) => {
    console.error(
      JSON.stringify({
        status: "refused_or_incomplete",
        code: error.code ?? "STEP_FAILED",
        noAutomaticRetry: true,
      }),
    );
    process.exitCode = 1;
  });
}
