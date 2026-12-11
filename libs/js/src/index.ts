/**
 * Earth Metric Time: one decimal clock and calendar for the whole Earth.
 *
 *     import { EMT, ms } from "earthmetrictime";
 *     EMT.now().stamp(3);            // '2026@346.534'
 *     ms.stamp(Date.now(), 3);       // the same, on the fast millisecond path
 *     EMT.parse("2026@346.534").toDate();
 *
 * The year number of a stamp is the ISO 8601 week-numbering year and is always called
 * `weekYear`; nothing in this package is named `year`.
 */
export { EMT, Duration } from "./emt.js";
export type { DurationParts } from "./emt.js";
export { EMTFormat, FORMAT_FORMS } from "./format.js";
export type {
  EMTFormatOptions, EMTFormatPart, EMTFormatPartType, FormatForm, Formattable, ResolvedEMTFormatOptions,
} from "./format.js";
export * as ms from "./ms.js";
export type { MsFields, MsInput } from "./ms.js";
export {
  EMTParseError,
  MAX_FRACTION_DIGITS, MJD_UNIX_EPOCH, MS_PER_DAY, NS_PER_DAY, NS_PER_DECIDAY, NS_PER_CENTIDAY,
  NS_PER_MICRODAY, NS_PER_MILLIDAY, DAY, DECIDAY, CENTIDAY, MILLIDAY, MICRODAY, DURATION_UNITS,
  durationWords, parseDurationWords,
  SEASON_NAMES, SPEC_VERSION, WEEKDAY_NAMES, WORDS_STYLES,
  fromUnixNs, toUnixNs, yearStart, yearLength, isLongYear, plusYears,
  formatStamp, formatDate, formatRestricted, formatUrl, formatShort, formatTime, formatClock,
  formatMjd, formatDuration, formatIso,
  parse, parseUrl, parseTime, parseIso, parseDuration, parseTicks, earliest, isStamp, spoken,
  floorDiv, floorMod,
  labels, ordinal, words, parseWords, nthWeekdayOfQuarter, nthWeekdayOfYear, nextQuarterly,
} from "./core.js";
export type { CalendarFields, DurationUnit, DurationWordsStyle, Fields, Labels, WordsStyle, YearOverflow } from "./core.js";

declare const __EMT_VERSION__: string;
/** The package version, injected from package.json at build time. */
export const VERSION: string = __EMT_VERSION__;
