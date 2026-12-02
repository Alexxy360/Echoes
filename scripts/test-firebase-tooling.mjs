import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFile, mkdir, writeFile, mkdtemp, rm } from "node:fs/promises";
import { dirname, join, parse } from "node:path";
import { tmpdir } from "node:os";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
const require = createRequire(import.meta.url);
const run = promisify(execFile);

test("installed Firebase tooling creates a real readable archive with patched TAR and without unused native tooling", async () => {
  const cli = createRequire(require.resolve("firebase-tools/package.json"));
  const staticServer = createRequire(cli.resolve("superstatic/package.json"));
  assert.throws(() => staticServer.resolve("re2"), {
    code: "MODULE_NOT_FOUND",
  });
  assert.throws(() => require.resolve("node-gyp"), {
    code: "MODULE_NOT_FOUND",
  });
  let directory = dirname(cli.resolve("tar"));
  let metadata;
  while (directory !== parse(directory).root) {
    try {
      const candidate = JSON.parse(
        await readFile(join(directory, "package.json"), "utf8"),
      );
      if (candidate.name === "tar") {
        metadata = candidate;
        break;
      }
    } catch (error) {
      if (error.code !== "ENOENT") throw error;
    }
    directory = dirname(directory);
  }
  assert(metadata, "resolve the actual TAR used by Firebase CLI");
  const version = metadata.version.split(".").map(Number);
  assert(
    version[0] === 8 && (version[1] > 0 || version[2] >= 2),
    "patched TAR8 is required",
  );
  const { createLocalBuildTarArchive } = cli("./lib/deploy/apphosting/util.js");
  const root = await mkdtemp(join(tmpdir(), "echoes-tooling-archive-"));
  let archive;
  try {
    const source = join(root, "source"),
      output = join(root, "output");
    await mkdir(join(source, "sub"), { recursive: true });
    await mkdir(output);
    await writeFile(join(source, "hello.txt"), "Echoes synthetic archive\n");
    await writeFile(join(source, "sub", "config.json"), '{"synthetic":true}\n');
    archive = await createLocalBuildTarArchive(
      { backendId: "echoes-tooling-test", localBuild: true },
      source,
      ["."],
    );
    // An independent implementation reads the archive produced by the real CLI function.
    await run("tar", ["-xzf", archive, "-C", output], { timeout: 10000 });
    assert.equal(
      await readFile(join(output, "hello.txt"), "utf8"),
      "Echoes synthetic archive\n",
    );
    assert.equal(
      await readFile(join(output, "sub", "config.json"), "utf8"),
      '{"synthetic":true}\n',
    );
  } finally {
    if (archive) await rm(archive, { force: true });
    await rm(root, { recursive: true, force: true });
  }
});
