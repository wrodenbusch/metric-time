// What the published tarball would contain and say (release review findings 1-6).
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { VERSION } from "../dist/esm/index.js";
import { pkgRoot } from "./helpers.mjs";

const pkg = JSON.parse(readFileSync(join(pkgRoot, "package.json"), "utf8"));
const npm = process.platform === "win32" ? "npm.cmd" : "npm";

test("the tarball ships both licence texts, README and STATUS (npm pack --dry-run)", () => {
  const out = execFileSync(npm, ["pack", "--dry-run", "--json", "--ignore-scripts"], { cwd: pkgRoot, encoding: "utf8" });
  const files = JSON.parse(out)[0].files.map((f) => f.path);
  for (const f of ["LICENSE-MIT", "LICENSE-APACHE", "README.md", "STATUS.md", "CHANGELOG.md", "package.json", "dist/emt.min.js",
    "dist/esm/index.js", "dist/cjs/index.js", "dist/cjs/cli.js"]) {
    assert.ok(files.includes(f), `${f} missing from the tarball`);
  }
  assert.ok(!files.some((f) => f.startsWith("src/") || f.startsWith("test/") || f.includes("node_modules")));
});

test("licence metadata agrees everywhere; nothing still says there is no licence", () => {
  assert.strictEqual(pkg.license, "MIT OR Apache-2.0");
  for (const f of ["README.md", "STATUS.md"]) {
    const text = readFileSync(join(pkgRoot, f), "utf8");
    assert.doesNotMatch(text, /UNLICENSED|has not chosen|no LICENSE file/i, f);
    assert.match(text, /MIT OR Apache-2\.0|MIT licence or the Apache License 2\.0/, f);
  }
  const banner = readFileSync(join(pkgRoot, "dist", "emt.min.js"), "utf8").split("\n")[0];
  assert.strictEqual(banner, `/*! earthmetrictime ${pkg.version} | https://earthmetrictime.org | MIT OR Apache-2.0 */`);
});

test("one version: VERSION and the bundle banner come from package.json", () => {
  assert.strictEqual(VERSION, pkg.version);
});

test("repository, bugs and entry points", () => {
  assert.deepStrictEqual(pkg.repository,
    { type: "git", url: "git+https://github.com/wrodenbusch/metric-time.git", directory: "libs/js" });
  assert.strictEqual(pkg.bugs.url, "https://github.com/wrodenbusch/metric-time/issues");
  assert.strictEqual(pkg.homepage, "https://earthmetrictime.org");
  // an ESM file in "browser" breaks require() under browserify / webpack 4
  assert.ok(!("browser" in pkg));
  // peer ranges cover only the majors the suite runs against
  for (const [name, range] of Object.entries(pkg.peerDependencies)) {
    assert.match(range, /^\^[0-9]+\.[0-9]+\.[0-9]+$/, `${name} ${range}`);
    const tested = JSON.parse(readFileSync(join(pkgRoot, "node_modules", name, "package.json"), "utf8")).version;
    assert.strictEqual(tested.split(".")[0], range.slice(1).split(".")[0], `${name}: tested ${tested}, declared ${range}`);
  }
});
