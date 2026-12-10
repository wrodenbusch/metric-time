// Runs desktop/js/emt-core.js (and the two copies shipped inside the GNOME and KDE
// packages) against the full vectors/vectors.json.  Usage: node test_core.mjs VECTORS_JSON
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const vectors = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const coreText = readFileSync(join(here, 'emt-core.js'), 'utf8');
let checks = 0, failures = 0;

function expect(got, want, what) {
    checks++;
    if (got !== want) {
        failures++;
        if (failures <= 20)
            console.error(`FAIL ${what}: got ${JSON.stringify(got)} want ${JSON.stringify(want)}`);
    }
}

function testCore(text, label) {
    const ctx = {};
    vm.createContext(ctx);
    vm.runInContext(text, ctx);
    let rows = 0;
    for (const r of vectors.instants) {
        // the widget's instant is whole milliseconds: floor the vector's nanoseconds
        const ns = BigInt(r.unix_ns);
        let ms = ns / 1000000n;
        if (ns % 1000000n < 0n)
            ms -= 1n;
        const unixMs = Number(ms);
        if (!Number.isSafeInteger(unixMs))
            continue; // none in the current vectors; counted below
        rows++;
        const f = ctx.emtFields(unixMs);
        expect(f.weekYear, r.week_year, `${label} weekYear ${r.unix_ns}`);
        expect(f.day, r.day, `${label} day ${r.unix_ns}`);
        expect(f.weekday, r.weekday, `${label} weekday`);
        expect(f.week, r.week, `${label} week`);
        expect(f.quarter, r.quarter, `${label} quarter`);
        expect(f.leapWeek, r.leap_week, `${label} leapWeek`);
        expect(f.longYear, r.long_year, `${label} longYear`);
        expect(f.mjdDay, r.mjd_day, `${label} mjdDay`);
        expect(String(f.msOfDay), String(BigInt(r.ns_of_day) / 1000000n), `${label} msOfDay`);
        // 5 digits (0.864 s) is coarser than a millisecond, so flooring to ms cannot change them
        expect(ctx.emtFormatStamp(unixMs, 3), r.stamp3, `${label} stamp3`);
        expect(ctx.emtFormatStamp(unixMs, 5), r.stamp5, `${label} stamp5`);
        expect(ctx.emtFormatStamp(unixMs, 0), r.date, `${label} date`);
        expect(ctx.emtFormatShort(unixMs, 3), r.short3, `${label} short3`);
        expect(ctx.emtFormatTime(unixMs, 3), r.time3, `${label} time3`);
        expect(ctx.emtFormatTime(unixMs, 5), r.time5, `${label} time5`);
        expect(ctx.emtFormatClock(unixMs, 3), r.clock3, `${label} clock3`);
        expect(ctx.emtFormatClock(unixMs, 5), r.clock5, `${label} clock5`);
        // the next tick really is the first millisecond with a different reading
        const wait = ctx.emtMsUntilNextTick(unixMs, 3);
        checks++;
        if (ctx.emtFormatStamp(unixMs + wait, 3) === r.stamp3 || ctx.emtFormatStamp(unixMs + wait - 1, 3) !== r.stamp3) {
            failures++;
            if (failures <= 20)
                console.error(`FAIL ${label} next tick at ${r.unix_ns}: wait ${wait}`);
        }
    }
    for (const y of vectors.years) {
        expect(ctx.emtYearStart(y.week_year), y.start_unix_day, `${label} yearStart ${y.week_year}`);
        expect(ctx.emtYearLength(y.week_year), y.length, `${label} yearLength ${y.week_year}`);
    }
    for (const [fn, p] of [['emtFormatStamp', 8], ['emtFormatStamp', -1], ['emtFormatStamp', 2.5], ['emtFormatTime', 2], ['emtFormatClock', 0]]) {
        checks++;
        try {
            ctx[fn](0, p);
            failures++;
            console.error(`FAIL ${label} ${fn}(0, ${p}) should throw`);
        } catch (e) { /* expected */ }
    }
    expect(ctx.emtFormatStamp(Date.UTC(2027, 0, 1), 0), '2026@368', `${label} 1 January 2027`);
    expect(ctx.emtDescribe(1796906937600).length, 5, `${label} describe`);
    return rows;
}

const rows = testCore(coreText, 'core');
// the copies inside the two desktop packages must be the same text (GNOME's has an export line)
for (const [path, strip] of [
    ['../gnome-shell/emt-clock@earthmetrictime.com/emt.js', /\nexport \{[^}]*\};\n$/],
    ['../plasma/com.earthmetrictime.clock/contents/code/emt.js', null],
]) {
    let text;
    try {
        text = readFileSync(join(here, path), 'utf8');
    } catch (e) {
        console.error(`FAIL cannot read ${path}`);
        failures++;
        continue;
    }
    if (strip)
        text = text.replace(strip, '\n');
    expect(text === coreText, true, `${path} is in sync with emt-core.js`);
}
console.log(`desktop JS core: ${rows} of ${vectors.instants.length} instants, ${vectors.years.length} years, ${checks} checks, ${failures} failures`);
process.exit(failures ? 1 : 0);
