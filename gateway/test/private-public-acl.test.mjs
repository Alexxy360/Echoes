import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { preparePrivatePublicACL, verifyPrivatePublicACLProposal, privatePublicTypes } from "../scripts/prepare-private-public-acl.mjs";
import { inspectSchema } from "../scripts/prepare-community-schema.mjs";
const original = await readFile(new URL("../schema/development-installed-20261121.ckdb", import.meta.url), "utf8");
test("offline ACL proposal changes only the three known public grants while preserving all fields, indexes and other types", () => {
  const result = preparePrivatePublicACL(original), before = inspectSchema(original), after = inspectSchema(result.schema);
  assert.deepEqual(result.changedTypes, privatePublicTypes); assert.equal(after.types.length, 14); assert.deepEqual(after.roles, before.roles);
  for (const type of after.types) {
    const old = before.types.find(t => t.name === type.name); assert.deepEqual(type.fields, old.fields);
    if (privatePublicTypes.includes(type.name)) assert.deepEqual(type.grants, [{ role: "EchoesCommunityService", rights: ["READ", "CREATE", "WRITE"] }]);
    else assert.deepEqual(type, old);
  }
  assert.equal(result.remoteImport, false); assert.deepEqual(result.dataOperations, []); assert.deepEqual(result.roleAssignments, []);
  assert.deepEqual(verifyPrivatePublicACLProposal(original, result.schema), { inputSHA256: result.inputSHA256, proposedSHA256: result.proposedSHA256 });
});
test("proposal is idempotent and preserves already hardened private-type grants", () => {
  const first = preparePrivatePublicACL(original), second = preparePrivatePublicACL(first.schema);
  assert.deepEqual(second.changedTypes, []); assert.equal(second.schema, first.schema);
});
test("unknown access on a private or community type fails closed instead of silently removing permissions", () => {
  for (const changed of [original.replace('GRANT WRITE TO "_creator",', 'GRANT READ, WRITE TO "_creator",'),
    original.replace('GRANT READ TO "_world"', 'GRANT READ TO "_icloud"'),
    original.replace('GRANT READ, CREATE, WRITE TO EchoesCommunityService', 'GRANT READ TO "_world"')]) assert.throws(() => preparePrivatePublicACL(changed));
});
test("new or missing types, roles, malformed grammar and missing numeric schemaVersion require a fresh review", () => {
  for (const changed of [original.replace("RECORD TYPE EchoesPrivateScopeV1", "RECORD TYPE Other"), original + "\nRECORD TYPE Extra (\n value STRING\n);",
    original.replace("CREATE ROLE EchoesCommunityService;", ""), original + "\nCREATE ROLE Additional;", original.replace("DEFINE SCHEMA", "Unknown"),
    original.replace("schemaVersion   INT64", "schemaVersion   STRING")]) assert.throws(() => preparePrivatePublicACL(changed));
});
test("SDK-added private fields are preserved and proposal comparison rejects any hidden mutation", () => {
  const fresh = original.replace("displayName     STRING QUERYABLE SEARCHABLE SORTABLE,", "displayName     STRING QUERYABLE SEARCHABLE SORTABLE,\n        customPrivateField STRING,");
  const prepared = preparePrivatePublicACL(fresh);
  assert.equal(inspectSchema(prepared.schema).types.find(t => t.name === "EchoesPrivateProfileV1").fields.customPrivateField.type, "STRING");
  for (const altered of [prepared.schema + " ", prepared.schema.replace("scopeDigest     STRING", "scopeDigest     INT64"), prepared.schema.replace("GRANT WRITE TO", "GRANT READ TO")])
    assert.throws(() => verifyPrivatePublicACLProposal(fresh, altered));
});
