// Earth Metric Time: a small self-contained core for desktop widgets.
//
// Plain functions, no imports, no exports, so the same text loads in QML (KDE Plasma),
// in GJS (GNOME Shell, with an export line appended) and in Node (the tests).
// Input is always milliseconds since the Unix epoch (Date.now()), which is all a panel
// clock has.  Everything is integer arithmetic on Numbers below 2^53; fractions are
// TRUNCATED, never rounded; divisions are floor divisions.
//
// The year number is the ISO week-numbering year, so it is called weekYear, never
// "year": 1 January 2027 is 2026@368.

var EMT_MS_PER_DAY = 86400000;
var EMT_MAX_PRECISION = 7; // 1e-7 day is 8.64 ms; a millisecond clock has no more to give

function emtFloorDiv(a, b) {
    return Math.floor(a / b);
}

function emtDaysFromCivil(y, m, d) {
    y -= m <= 2 ? 1 : 0;
    var era = emtFloorDiv(y, 400);
    var yoe = y - era * 400;
    var doy = emtFloorDiv(153 * (m + (m > 2 ? -3 : 9)) + 2, 5) + d - 1;
    var doe = yoe * 365 + emtFloorDiv(yoe, 4) - emtFloorDiv(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}

function emtCivilYear(unixDay) {
    var z = unixDay + 719468;
    var era = emtFloorDiv(z, 146097);
    var doe = z - era * 146097;
    var yoe = emtFloorDiv(doe - emtFloorDiv(doe, 1460) + emtFloorDiv(doe, 36524) - emtFloorDiv(doe, 146096), 365);
    var doy = doe - (365 * yoe + emtFloorDiv(yoe, 4) - emtFloorDiv(yoe, 100));
    var mp = emtFloorDiv(5 * doy + 2, 153);
    var m = mp + (mp < 10 ? 3 : -9);
    return yoe + era * 400 + (m <= 2 ? 1 : 0);
}

function emtWeekdayOfUnixDay(unixDay) {
    return (((unixDay + 3) % 7) + 7) % 7; // 0 = Monday
}

function emtYearStart(weekYear) {
    var jan4 = emtDaysFromCivil(weekYear, 1, 4);
    return jan4 - emtWeekdayOfUnixDay(jan4);
}

function emtYearLength(weekYear) {
    return emtYearStart(weekYear + 1) - emtYearStart(weekYear);
}

// Every field of the instant `unixMs` (milliseconds since the Unix epoch).
function emtFields(unixMs) {
    var unixDay = emtFloorDiv(unixMs, EMT_MS_PER_DAY);
    var msOfDay = unixMs - unixDay * EMT_MS_PER_DAY;
    var weekday = emtWeekdayOfUnixDay(unixDay);
    var weekYear = emtCivilYear(unixDay - weekday + 3);
    var day = unixDay - emtYearStart(weekYear);
    return {
        weekYear: weekYear,
        day: day,
        msOfDay: msOfDay,
        weekday: weekday,
        week: emtFloorDiv(day, 7),
        quarter: emtFloorDiv(day, 91),
        leapWeek: day >= 364,
        longYear: emtYearLength(weekYear) === 371,
        mjdDay: unixDay + 40587
    };
}

function emtPad(n, width) {
    var s = String(n);
    while (s.length < width)
        s = "0" + s;
    return s;
}

function emtCheckPrecision(precision, lowest) {
    if (!(precision >= lowest && precision <= EMT_MAX_PRECISION && Math.floor(precision) === precision))
        throw new RangeError("precision must be an integer from " + lowest + " to " + EMT_MAX_PRECISION);
}

// The first `precision` digits of the fraction of the day, truncated.
function emtFractionDigits(msOfDay, precision) {
    if (precision === 0)
        return "";
    // msOfDay < 8.64e7 and 10^precision <= 1e7: the product is below 2^53 and exact.
    return emtPad(Math.floor(msOfDay * Math.pow(10, precision) / EMT_MS_PER_DAY), precision);
}

function emtFormatWeekYear(weekYear) {
    return (weekYear < 0 ? "-" : "") + emtPad(Math.abs(weekYear), 4);
}

// "2026@346.534"; precision 0 gives the date, "2026@346".
function emtFormatStamp(unixMs, precision) {
    if (precision === undefined)
        precision = 3;
    emtCheckPrecision(precision, 0);
    var f = emtFields(unixMs);
    return emtFormatWeekYear(f.weekYear) + "@" + emtPad(f.day, 3) +
        (precision ? "." + emtFractionDigits(f.msOfDay, precision) : "");
}

// "@346.534": DISPLAY ONLY (the year is implied).  Never store or parse it.
function emtFormatShort(unixMs, precision) {
    if (precision === undefined)
        precision = 3;
    emtCheckPrecision(precision, 0);
    var f = emtFields(unixMs);
    return "@" + emtPad(f.day, 3) + (precision ? "." + emtFractionDigits(f.msOfDay, precision) : "");
}

// "534emt" or "534.12emt": millidays, then decimals of a milliday.
function emtFormatTime(unixMs, precision) {
    if (precision === undefined)
        precision = 3;
    emtCheckPrecision(precision, 3);
    var d = emtFractionDigits(emtFields(unixMs).msOfDay, precision);
    return d.slice(0, 3) + (precision > 3 ? "." + d.slice(3) : "") + "emt";
}

// ".534": clock faces only.
function emtFormatClock(unixMs, precision) {
    if (precision === undefined)
        precision = 3;
    emtCheckPrecision(precision, 1);
    return "." + emtFractionDigits(emtFields(unixMs).msOfDay, precision);
}

// Milliseconds until the last shown digit changes: when to redraw next.
function emtMsUntilNextTick(unixMs, precision) {
    emtCheckPrecision(precision, 0);
    var f = emtFields(unixMs);
    var scale = Math.pow(10, precision);
    var units = Math.floor(f.msOfDay * scale / EMT_MS_PER_DAY);
    var next = Math.ceil((units + 1) * EMT_MS_PER_DAY / scale); // first ms inside the next unit
    return Math.max(1, next - f.msOfDay);
}

var EMT_WEEKDAY_NAMES = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

// A few lines for a tooltip or popup.
function emtDescribe(unixMs) {
    var f = emtFields(unixMs);
    return [
        emtFormatStamp(unixMs, 5),
        EMT_WEEKDAY_NAMES[f.weekday] + " (weekday " + f.weekday + "), week " + f.week,
        f.leapWeek ? "leap week" : "quarter " + f.quarter + ", day " + (f.day % 91) + " of the quarter",
        "day " + emtPad(f.day, 3) + " of week-year " + emtFormatWeekYear(f.weekYear) +
            " (" + (f.longYear ? 371 : 364) + " days)",
        new Date(unixMs).toISOString().replace(".000Z", "Z") + " UTC"
    ];
}
export {emtFields, emtFormatStamp, emtFormatShort, emtFormatTime, emtFormatClock, emtMsUntilNextTick, emtDescribe, emtYearStart, emtYearLength};
