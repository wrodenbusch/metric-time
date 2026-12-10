// The published type declarations, as a TypeScript user sees them: a strict consumer is
// compiled against the package's own "exports" map, once as ESM and once as CommonJS,
// with skipLibCheck off. The @ts-expect-error lines assert what must NOT compile
// (a `year` property, number instants, unknown units).
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { join } from "node:path";
import { test } from "node:test";
import { here, pkgRoot } from "./helpers.mjs";

// Two programs: a real project is one or the other, and each gets its own copy of the declarations.
for (const kind of ["mts", "cts"]) {
  test(`type declarations: a strict ${kind === "mts" ? "ESM" : "CommonJS"} consumer compiles`, () => {
    const tsc = join(pkgRoot, "node_modules", "typescript", "bin", "tsc");
    const r = spawnSync(process.execPath, [tsc, "-p", join(here, "types", `tsconfig.${kind}.json`)], { encoding: "utf8" });
    assert.strictEqual(r.status, 0, r.stdout + r.stderr);
  });
}
