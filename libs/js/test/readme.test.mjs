// Documentation examples are executed: every ```js block of README.md is run, and every
// line of the form `expression; // => value` is checked against its stated value.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { inspect } from "node:util";
import { pkgRoot } from "./helpers.mjs";

const MODULES = {
  "earthmetrictime": () => import("../dist/esm/index.js"),
  "earthmetrictime/temporal": () => import("../dist/esm/temporal.js"),
  "earthmetrictime/luxon": () => import("../dist/esm/luxon.js"),
  "earthmetrictime/date-fns": () => import("../dist/esm/date-fns.js"),
  "earthmetrictime/dayjs": () => import("../dist/esm/dayjs.js"),
  "earthmetrictime/moment": () => import("../dist/esm/moment.js"),
  "luxon": () => import("luxon"),
  "dayjs": () => import("dayjs"),
  "moment": () => import("moment"),
  "@js-temporal/polyfill": () => import("@js-temporal/polyfill"),
};

const readme = readFileSync(join(pkgRoot, "README.md"), "utf8");
const blocks = [...readme.matchAll(/```js\n(.*?)```/gs)].map((m) => m[1]);

/** Rewrites a README block into an async function body that reports each `// =>` line. */
function compile(source) {
  const lines = [];
  let checks = 0;
  for (const line of source.split("\n")) {
    const imp = /^import\s+(?:(\w+)\s*,?\s*)?(?:\{([^}]*)\})?\s*from\s+"([^"]+)";\s*$/.exec(line);
    if (imp) {
      const [, def, named, from] = imp;
      assert.ok(MODULES[from], `README imports an unknown module: ${from}`);
      lines.push(`const __m${lines.length} = await __load(${JSON.stringify(from)});`);
      const ref = `__m${lines.length - 1}`;
      if (def) lines.push(`const ${def} = ${ref}.default;`);
      if (named) lines.push(`const {${named.replace(/\bas\b/g, ":")}} = ${ref};`);
      continue;
    }
    const chk = /^(.*?);?\s*\/\/ => (.*)$/.exec(line);
    if (chk && !/^\s*(const|let|var)\s/.test(chk[1])) {
      lines.push(`__check((${chk[1].trim().replace(/;$/, "")}), (${chk[2]}), ${JSON.stringify(line.trim())});`);
      checks++;
    } else {
      lines.push(line);
    }
  }
  return { body: lines.join("\n"), checks };
}

test("README: every js example runs and every `// =>` value is right", async () => {
  assert.ok(blocks.length >= 8, `found ${blocks.length} js blocks`);
  const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;
  let total = 0;
  for (const [i, source] of blocks.entries()) {
    const { body, checks } = compile(source);
    const check = (actual, expected, line) => {
      const plain = (v) => (v !== null && typeof v === "object" && !Array.isArray(v) ? { ...v } : v);
      assert.deepStrictEqual(plain(actual), plain(expected), `README block ${i + 1}: ${line}\n  got ${inspect(actual)}`);
    };
    await new AsyncFunction("__load", "__check", body)((name) => MODULES[name](), check);
    total += checks;
  }
  assert.ok(total >= 40, `only ${total} checked lines`);
});

test("README: the adapter table names only entry points that exist", async () => {
  const pkg = JSON.parse(readFileSync(join(pkgRoot, "package.json"), "utf8"));
  for (const [, sub] of readme.matchAll(/`earthmetrictime\/([a-z-]+)`/g)) {
    assert.ok(pkg.exports[`./${sub}`], `README mentions earthmetrictime/${sub}`);
  }
});
