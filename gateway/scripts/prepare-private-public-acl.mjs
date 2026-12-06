import { readFile, writeFile } from "node:fs/promises";
import { createHash } from "node:crypto";
import { fileURLToPath } from "node:url";
import { inspectSchema, communitySchemaRole } from "./prepare-community-schema.mjs";

export const privatePublicTypes = Object.freeze(["EchoesAccessProbeV1", "EchoesPrivateProfileV1", "EchoesPrivateScopeV1"]);
const protectedTypes = ["EchoesAvatarProfileV1", "EchoesAvatarReportV1", "EchoesAvatarV1", "EchoesBlockV1", "EchoesLocalMessageV1",
  "EchoesPresenceV1", "EchoesPublicProfileV1", "EchoesRegistryCheckpointV1", "EchoesReportV1"];
const sha = value => createHash("sha256").update(value).digest("hex");
const grants = value => value.map(g => [g.role, [...g.rights].sort()]).sort(([a], [b]) => a.localeCompare(b));
const locked = value => JSON.stringify(grants(value)) === JSON.stringify([[communitySchemaRole, ["CREATE", "READ", "WRITE"]]]);
const defaults = value => JSON.stringify(grants(value)) === JSON.stringify([["_creator", ["WRITE"]], ["_icloud", ["CREATE"]], ["_world", ["READ"]]]);
const block = (text, name) => text.match(new RegExp(`RECORD TYPE ${name}\\s*\\([\\s\\S]*?\\);`))?.[0];
/** Offline-only contract. Public RBAC is changed; private database ownership is not made public. */
export function preparePrivatePublicACL(original) {
  const before = inspectSchema(original), expected = [...privatePublicTypes, ...protectedTypes, "EchoesGatewayProbeV1", "Users"].sort();
  if (JSON.stringify(before.types.map(t => t.name).sort()) !== JSON.stringify(expected) ||
      !before.roles.includes(communitySchemaRole) || before.roles.length !== 2 ||
      protectedTypes.some(name => !locked(before.types.find(t => t.name === name).grants)) ||
      [...privatePublicTypes, ...protectedTypes].some(name => before.types.find(t => t.name === name).fields.schemaVersion?.type !== "INT64")) throw new Error("Fresh known schema and protected community grants required.");
  let schema = original; const changed = [];
  for (const name of privatePublicTypes) {
    const type = before.types.find(t => t.name === name);
    if (locked(type.grants)) continue;
    if (!defaults(type.grants)) throw new Error("Unexpected public grants require explicit review.");
    const old = block(schema, name);
    const matches = [...old.matchAll(/^([ \t]*)GRANT .+$/gm)];
    if (matches.length !== 3 || matches.some(m => m[1] !== matches[0][1])) throw new Error("Unsupported grant formatting.");
    const replacement = old.replace(/^([ \t]*)GRANT .+,\n/gm, "").replace(/^([ \t]*)GRANT .+$/m,
      matches[0][1] + "GRANT READ, CREATE, WRITE TO " + communitySchemaRole);
    schema = schema.replace(old, replacement); changed.push(name);
  }
  const after = inspectSchema(schema);
  if (JSON.stringify(after.roles) !== JSON.stringify(before.roles)) throw new Error("Role definition changed.");
  for (const old of before.types) {
    const type = after.types.find(t => t.name === old.name);
    if (!type || JSON.stringify(type.fields) !== JSON.stringify(old.fields) ||
        privatePublicTypes.includes(old.name) && !locked(type.grants) ||
        !privatePublicTypes.includes(old.name) && block(original, old.name) !== block(schema, old.name)) throw new Error("Schema preservation failed.");
  }
  return { schema, scope: { team: "22YC9RAP4P", container: "iCloud.mpvEcho.Echo", environment: "development" },
    inputSHA256: sha(original), proposedSHA256: sha(schema), changedTypes: changed, rolesUnchanged: true, fieldsAndIndexesUnchanged: true,
    otherTypesByteIdentical: true, roleAssignments: [], remoteValidation: "not performed", remoteImport: false, dataOperations: [] };
}
export function verifyPrivatePublicACLProposal(original, proposed) {
  const expected = preparePrivatePublicACL(original);
  if (proposed !== expected.schema) throw new Error("Proposal differs from the reviewed public ACL changes.");
  return { inputSHA256: expected.inputSHA256, proposedSHA256: expected.proposedSHA256 };
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (process.argv.length !== 5) throw new Error("Provide fresh schema, proposed schema and report paths. Offline only.");
  const { schema, ...report } = preparePrivatePublicACL(await readFile(process.argv[2], "utf8"));
  await writeFile(process.argv[3], schema, { flag: "wx" });
  await writeFile(process.argv[4], JSON.stringify(report, null, 2) + "\n", { flag: "wx" });
}
