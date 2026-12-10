// Shared by every test file. The vectors are read from the repository's vectors/vectors.json
// in full; nothing is copied into the test suite.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const here = dirname(fileURLToPath(import.meta.url));
export const pkgRoot = join(here, "..");
export const repoRoot = join(here, "..", "..", "..");
export const vectors = JSON.parse(readFileSync(join(repoRoot, "vectors", "vectors.json"), "utf8"));
if (vectors.instants.length !== 6576) throw new Error("vectors.json changed size: update the documented counts");

/** Small seeded PRNG (mulberry32) so property tests are reproducible. */
export function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** A random bigint in [-span, span]. */
export function randomBig(rand, span) {
  let v = 0n;
  for (let i = 0; i < 5; i++) v = (v << 30n) | BigInt(Math.floor(rand() * 2 ** 30));
  return (v % (2n * span + 1n)) - span;
}

export const NS_PER_DAY = 86_400_000_000_000n;
