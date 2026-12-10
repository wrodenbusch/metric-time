/**
 * Luxon adapter. Goes through the instant (Luxon has millisecond resolution).
 *
 *     import { DateTime } from "luxon";
 *     import { fromDateTime, toDateTime } from "earthmetrictime/luxon";
 *     fromDateTime(DateTime.now()).stamp(3);
 *     toDateTime(EMT.parse("2026@346.534")).toISO();   // '2026-12-10T12:48:57.600Z'
 */
import { DateTime, Duration as LuxonDuration } from "luxon";
import { Duration, EMT } from "./emt.js";

/** Luxon `DateTime` (any zone) -> EMT. An invalid DateTime throws. */
export function fromDateTime(dt: DateTime): EMT {
  if (!DateTime.isDateTime(dt) || !dt.isValid) throw new RangeError("fromDateTime() needs a valid luxon DateTime");
  return EMT.fromUnixMs(dt.toMillis());
}

/** EMT -> UTC Luxon `DateTime`, floored to the millisecond. */
export function toDateTime(t: EMT): DateTime {
  return DateTime.fromMillis(t.toUnixMs(), { zone: "utc" });
}

/**
 * Luxon `Duration` -> EMT Duration. Durations carrying years, quarters or months are refused:
 * EMT has no year-length or month-length unit.
 */
export function fromLuxonDuration(d: LuxonDuration): Duration {
  if (!LuxonDuration.isDuration(d) || !d.isValid) throw new RangeError("needs a valid luxon Duration");
  if (d.years || d.quarters || d.months) throw new RangeError("EMT durations have no year or month unit");
  const ms = d.toMillis();
  if (!Number.isInteger(ms)) throw new RangeError("duration is not a whole number of milliseconds");
  return Duration.of({ ms });
}

/** EMT Duration -> Luxon `Duration`, truncated toward zero to the millisecond. */
export function toLuxonDuration(d: Duration): LuxonDuration {
  return LuxonDuration.fromMillis(d.toMilliseconds());
}
