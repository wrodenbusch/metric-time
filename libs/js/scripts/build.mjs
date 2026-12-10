// Builds dist/: ESM and CommonJS (one file per module, no bundling), type declarations for
// both, and the single-file minified browser build dist/emt.min.js (global `EMT`).
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync, chmodSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { build } from "esbuild";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const src = join(root, "src");
const dist = join(root, "dist");
rmSync(dist, { recursive: true, force: true });
mkdirSync(dist, { recursive: true });

// the version lives in package.json only; it is injected into VERSION and the bundle's banner
const { version } = JSON.parse(readFileSync(join(root, "package.json"), "utf8"));
const define = { __EMT_VERSION__: JSON.stringify(version) };

const entryPoints = readdirSync(src).filter((f) => f.endsWith(".ts")).map((f) => join(src, f));
const common = { entryPoints, define, target: "es2022", platform: "neutral", logLevel: "warning" };
await build({ ...common, format: "esm", outdir: join(dist, "esm") });
await build({ ...common, format: "cjs", outdir: join(dist, "cjs") });
writeFileSync(join(dist, "esm", "package.json"), '{"type":"module"}\n');
writeFileSync(join(dist, "cjs", "package.json"), '{"type":"commonjs"}\n');
chmodSync(join(dist, "cjs", "cli.js"), 0o755);

// declarations: emitted once by tsc (which also type-checks), copied for the CommonJS side
execFileSync(process.execPath, [join(root, "node_modules", "typescript", "bin", "tsc"), "-p", join(root, "tsconfig.json")],
  { stdio: "inherit", cwd: root });
for (const f of readdirSync(join(dist, "esm"))) {
  if (f.endsWith(".d.ts")) cpSync(join(dist, "esm", f), join(dist, "cjs", f));
}

// the browser bundle: core + <emt-clock>, no adapters; the global EMT is the class itself
await build({
  entryPoints: [join(src, "browser.ts")],
  bundle: true,
  minify: true,
  define,
  format: "iife",
  globalName: "EMT",
  footer: { js: "EMT=EMT.default;" },
  target: "es2022",
  platform: "browser",
  outfile: join(dist, "emt.min.js"),
  legalComments: "none",
  banner: { js: `/*! earthmetrictime ${version} | https://earthmetrictime.com | MIT OR Apache-2.0 */` },
  logLevel: "warning",
});
console.log(`built dist/ (emt.min.js: ${statSync(join(dist, "emt.min.js")).size} bytes)`);
