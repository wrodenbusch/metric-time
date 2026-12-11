// SPEC section 4: a stamp has the shape of an e-mail address and of user@host.
// These tests record, by running them, what the web platform's own validators do with a
// stamp, and show the guard (isStamp) and the safe spellings (url(), restricted()).
import assert from "node:assert/strict";
import { isIP } from "node:net";
import { test } from "node:test";
import { JSDOM } from "jsdom";
import validator from "validator";
import { z } from "zod";
import { EMT, isStamp } from "../dist/esm/index.js";

const STAMPS = ["2026@346.534", "2026@046.534", "2026@100.5"];

test("a stamp is not a URL, an IP address, a host name or a mention", () => {
  for (const s of STAMPS) {
    assert.throws(() => new URL(s), TypeError);
    assert.strictEqual(URL.canParse(s), false);
    assert.strictEqual(isIP(s), 0);
    assert.ok(!/^(?!-)[A-Za-z0-9-]{1,63}(?<!-)(\.(?!-)[A-Za-z0-9-]{1,63}(?<!-))*$/.test(s)); // host name
    assert.ok(!/^@[A-Za-z_][A-Za-z0-9_]*$/.test(s)); // @mention
    assert.ok(!/(?<![\w.])@[A-Za-z_]\w*/.test(s)); // a mention inside text
  }
});

test("strict validators reject a stamp: validator.js and zod (pinned)", () => {
  for (const s of STAMPS) {
    assert.strictEqual(validator.isEmail(s), false);
    assert.strictEqual(validator.isURL(s), false);
    assert.strictEqual(validator.isFQDN(s), false);
    assert.strictEqual(validator.isIP(s), false);
    assert.strictEqual(z.string().email().safeParse(s).success, false);
    assert.strictEqual(z.string().url().safeParse(s).success, false);
  }
  assert.strictEqual(validator.isEmail("someone@example.org"), true);
});

test("the HTML e-mail validators ARE fooled by a stamp, so guard first", () => {
  // The WHATWG "valid e-mail address" pattern used by <input type=email>, verbatim.
  const whatwg = /^[a-zA-Z0-9.!#$%&'*+\/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*$/;
  const naive = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
  const { window } = new JSDOM(`<!doctype html><input type="email" id="e">`);
  const input = window.document.getElementById("e");
  const looksLikeEmail = (text) => !isStamp(text) && whatwg.test(text);
  for (const s of STAMPS) {
    assert.ok(whatwg.test(s), "the hazard is real: the platform pattern accepts a stamp");
    assert.ok(naive.test(s));
    input.value = s;
    assert.strictEqual(input.checkValidity(), true, "<input type=email> accepts a stamp");
    assert.strictEqual(isStamp(s), true);
    assert.strictEqual(looksLikeEmail(s), false);
  }
  assert.strictEqual(looksLikeEmail("someone@example.org"), true);
  window.close();
});

test("isStamp is narrow", () => {
  for (const s of ["someone@example.org", "2026@example.org", "user@346.534", "@346.534",
    "2026@346.534 ", "2025@364", "2026emt346.534", "mjd61384", "", null, undefined, 2026]) {
    assert.strictEqual(isStamp(s), false, String(s));
  }
  for (const s of [...STAMPS, "2026@346", "-0001@000", "10000@000.1"]) assert.strictEqual(isStamp(s), true, s);
});

test("a stamp directly after // is userinfo; the URL helper and the restricted form avoid it", () => {
  const hazard = new URL("http://2026@046.534/");
  assert.strictEqual(hazard.username, "2026");
  assert.strictEqual(hazard.hostname, "38.0.2.22"); // SPEC 4.2: 046.534 is read as an IPv4 address
  const t = EMT.parse("2026@046.534");
  const safe = t.url(3);
  assert.strictEqual(safe, "2026%40046.534");
  assert.strictEqual(safe, encodeURIComponent(t.stamp(3)));
  const u = new URL(`https://earthmetrictime.org/at/${safe}?t=${safe}`);
  assert.deepStrictEqual([u.username, u.hostname], ["", "earthmetrictime.org"]);
  assert.ok(EMT.parseUrl(u.pathname.split("/").pop()).equals(t));
  assert.ok(EMT.parse(u.searchParams.get("t")).equals(t)); // searchParams decodes %40
  assert.match(t.restricted(3), /^[a-z0-9.]+$/);
  assert.ok(EMT.parse(t.restricted(3)).equals(t));
});
