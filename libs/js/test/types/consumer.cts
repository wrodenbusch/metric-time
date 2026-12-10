// Type-level consumer test (CommonJS, node16 resolution). Compiled by test/types.test.mjs; never run.
import { EMT, Duration, ms, parse, isStamp, type Fields, type MsFields } from "earthmetrictime";
import { fromTemporal, toInstant } from "earthmetrictime/temporal";
import { fromDateTime, toDateTime } from "earthmetrictime/luxon";
import { formatEMT, parseEMT } from "earthmetrictime/date-fns";
import emtDayjs from "earthmetrictime/dayjs";
import installEMT from "earthmetrictime/moment";
import { EmtClockElement, renderClock, type ClockForm } from "earthmetrictime/clock-element";
import { DateTime } from "luxon";
import dayjs from "dayjs";
import moment from "moment";

const t: EMT = EMT.parse("2026@346.534");
const weekYear: number = t.weekYear;
const nsOfDay: bigint = t.nsOfDay;
const f: Fields = t.fields;
const mf: MsFields = ms.fields(Date.now());
const s: string = ms.stamp(new Date(), 3) + t.stamp() + `${t}`;
const ns: bigint = parse("2026@346");
const d: Duration = t.since(EMT.now()).plus(Duration.of({ millidays: 5 }));
const cmp: boolean = t < EMT.now() || isStamp(s);
const lux: DateTime = toDateTime(fromDateTime(DateTime.now()));
const date: Date = parseEMT(formatEMT(new Date(), 3));
dayjs.extend(emtDayjs);
const dj: string = dayjs().emtStamp(3) + dayjs.emt("2026@346").toISOString() + dayjs().emt().date();
installEMT(moment);
const mo: string = moment().emtStamp(3) + moment.emt(t).toISOString() + String(moment().emtWeekYear());
const form: ClockForm = "time";
const text: string = renderClock(Date.now(), form, 3);
const el: EmtClockElement = document.createElement("emt-clock");
el.precision = 5;
const inst = toInstant<{ epochNanoseconds: bigint }>(t);
const back: EMT = fromTemporal(inst);

// @ts-expect-error there is no `year`
t.year;
// @ts-expect-error fields has no `year` either
f.year;
// @ts-expect-error instants are bigint nanoseconds, not numbers
new EMT(1796906937600);
// @ts-expect-error nsOfDay is a bigint
EMT.of(2026, 346, 0);
// @ts-expect-error unknown duration unit
d.format("hours");
// @ts-expect-error unknown clock form
renderClock(0, "year");

export { weekYear, nsOfDay, mf, ns, cmp, lux, date, dj, mo, text, back };
