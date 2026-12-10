// One command: `npm run build`. Produces four unpacked extensions from the one source tree:
//
//   dist/chrome            dist/firefox            the normal builds
//   dist/chrome-newtab     dist/firefox-newtab     the same, plus the clock as the new-tab page
//
// (A new-tab override is a static manifest key and cannot be switched on at run time, so
// "optional" has to mean a second build.) No remote code: everything is copied or bundled here.
import { build } from "esbuild";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { deflateSync } from "node:zlib";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const src = join(root, "src");
const dist = join(root, "dist");
const libBundle = join(root, "..", "..", "libs", "js", "dist", "emt.min.js");
if (!existsSync(libBundle)) {
  console.error("libs/js/dist/emt.min.js is missing: run `npm ci && npm run build` in libs/js first");
  process.exit(1);
}

// ---------- icons: the website's mark (dial ring, four ticks, the Sun hand), rasterised here ----------
function crc32(buf) {
  let c, crc = 0xffffffff;
  for (let n = 0; n < buf.length; n++) {
    c = (crc ^ buf[n]) & 0xff;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xffffffff) >>> 0;
}
function png(size, rgba) {
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const len = Buffer.alloc(4), crc = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    crc.writeUInt32BE(crc32(body));
    return Buffer.concat([len, body, crc]);
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(size, 0);
  head.writeUInt32BE(size, 4);
  head.set([8, 6, 0, 0, 0], 8);
  const raw = Buffer.alloc(size * (size * 4 + 1));
  for (let y = 0; y < size; y++) rgba.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head),
    chunk("IDAT", deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]);
}
function icon(size) {
  const GROUND = [0x0d, 0x10, 0x17], INK = [0xeb, 0xe3, 0xd1], ACCENT = [0xf2, 0x7a, 0x52];
  const S = 4; // supersampling
  const segment = (px, py, ax, ay, bx, by) => {
    const dx = bx - ax, dy = by - ay;
    const t = Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)));
    return Math.hypot(px - ax - t * dx, py - ay - t * dy);
  };
  // geometry in the 64-unit space of the website's icon.svg; strokes thicken a little at 16 px
  const w = size <= 16 ? 1.5 : 1;
  const colourAt = (x, y) => {
    const qx = Math.abs(x - 32) - 18, qy = Math.abs(y - 32) - 18; // rounded square, radius 14
    if (Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) > 14) return null;
    const r = Math.hypot(x - 32, y - 32);
    if (r <= 3 * w) return ACCENT;
    if (segment(x, y, 32, 32, 43.5, 47.5) <= 1.5 * w) return ACCENT;
    if (Math.abs(r - 21) <= 1.25 * w) return INK;
    for (const [ax, ay, bx, by] of [[32, 7, 32, 13], [32, 51, 32, 57], [7, 32, 13, 32], [51, 32, 57, 32]]) {
      if (segment(x, y, ax, ay, bx, by) <= 1.25 * w) return INK;
    }
    return GROUND;
  };
  const out = Buffer.alloc(size * size * 4);
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < S; sy++) {
        for (let sx = 0; sx < S; sx++) {
          const c = colourAt(((px + (sx + 0.5) / S) * 64) / size, ((py + (sy + 0.5) / S) * 64) / size);
          if (c) { r += c[0]; g += c[1]; b += c[2]; a++; }
        }
      }
      const i = (py * size + px) * 4;
      if (a) out.set([Math.round(r / a), Math.round(g / a), Math.round(b / a), Math.round((a * 255) / (S * S))], i);
    }
  }
  return png(size, out);
}

// ---------- the content script: bundled from the library's sources, tree-shaken ----------
const content = await build({
  entryPoints: [join(src, "content.ts")],
  bundle: true, minify: true, format: "iife", target: "es2022", platform: "browser",
  write: false, legalComments: "none", logLevel: "warning",
  // executeScript() returns the value of the script's final expression
  globalName: "__emtResult", footer: { js: "__emtResult.default;" },
});
const contentJs = content.outputFiles[0].text;

// ---------- assemble ----------
const manifest = JSON.parse(readFileSync(join(src, "manifest.json"), "utf8"));
const STATIC = ["popup.html", "popup.js", "newtab.html", "newtab.js", "dial.js", "site.css"];
rmSync(dist, { recursive: true, force: true });
for (const browser of ["chrome", "firefox"]) {
  for (const newtab of [false, true]) {
    const out = join(dist, browser + (newtab ? "-newtab" : ""));
    mkdirSync(join(out, "icons"), { recursive: true });
    for (const f of STATIC) cpSync(join(src, f), join(out, f));
    cpSync(join(src, "fonts"), join(out, "fonts"), { recursive: true });
    cpSync(libBundle, join(out, "emt.min.js"));
    writeFileSync(join(out, "content.js"), contentJs);
    for (const size of [16, 32, 48, 128]) writeFileSync(join(out, "icons", `${size}.png`), icon(size));
    const m = structuredClone(manifest);
    if (browser === "chrome") {
      delete m.browser_specific_settings; // Chrome warns about keys it does not know
      m.minimum_chrome_version = "121";
    }
    if (newtab) m.chrome_url_overrides = { newtab: "newtab.html" };
    writeFileSync(join(out, "manifest.json"), JSON.stringify(m, null, 2) + "\n");
  }
}
console.log(`built dist/{chrome,firefox}{,-newtab}  (content.js ${contentJs.length} bytes, emt.min.js ${readFileSync(libBundle).length} bytes)`);
