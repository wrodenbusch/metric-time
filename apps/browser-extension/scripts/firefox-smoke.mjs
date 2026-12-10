// Installation check only: starts headless Firefox through `web-ext run` and waits for it to
// report that dist/firefox was installed as a temporary add-on. It does not open the popup.
//   node scripts/firefox-smoke.mjs            (FIREFOX_BIN picks the binary; default: web-ext's choice)
import { spawn } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = ["web-ext", "run", "--source-dir", join(root, "dist", "firefox"), "--no-reload", "--no-input", "--verbose"];
if (process.env.FIREFOX_BIN) args.push("--firefox", process.env.FIREFOX_BIN);
const child = spawn("npx", args, { cwd: root, env: { ...process.env, MOZ_HEADLESS: "1" }, detached: true });
let log = "";
const finish = (code, message) => {
  console.log(message);
  try { process.kill(-child.pid, "SIGKILL"); } catch { /* already gone */ }
  process.exit(code);
};
const timer = setTimeout(() => finish(1, "FAILED: Firefox did not report the add-on as installed within 120 s\n" + log.slice(-3000)), 120_000);
for (const stream of [child.stdout, child.stderr]) {
  stream.on("data", (chunk) => {
    log += chunk;
    const version = /Firefox ([0-9.]+)|firefox\/([0-9.]+)/i.exec(log);
    if (/Installed .* as a temporary add-on/.test(log)) {
      clearTimeout(timer);
      finish(0, `ok: Firefox installed dist/firefox as a temporary add-on${version ? ` (${version[0]})` : ""}`);
    }
    if (/Error: .*manifest|invalid manifest|could not be installed/i.test(log)) {
      clearTimeout(timer);
      finish(1, "FAILED: Firefox rejected the package\n" + log.slice(-3000));
    }
  });
}
child.on("exit", (code) => { clearTimeout(timer); finish(1, `FAILED: web-ext exited (${code}) before installing\n${log.slice(-3000)}`); });
