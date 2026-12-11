// Earth Metric Time: a small self-contained core for desktop widgets.
//
// Plain functions, no imports, no exports, so the same text loads in QML (KDE Plasma),
// in GJS (GNOME Shell, with an export line appended) and in Node (the tests).
// Input is always milliseconds since the Unix epoch (Date.now()), which is all a panel
// clock has.  Everything is integer arithmetic on Numbers below 2^53; fractions are
// TRUNCATED, never rounded; divisions are floor divisions.
//
// The year number is the ISO week-numbering year, so it is called weekYear, never
// "year": 1 January 2027 is 2026@368.  Day numbers count from 0; weeks, weekdays and
// quarters are shown counted from 1 (isoWeek, isoWeekday, quarterNumber, weekOfQuarter:
// "Thursday · week 50 · Q4"), and the 0-based week/weekday/quarter are for arithmetic.

var EMT_MS_PER_DAY = 86400000;
var EMT_WEEKDAY_NAMES = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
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
        mjdDay: unixDay + 40587,
        // 1-based display labels (SPEC section 3a); the leap week has no quarter
        isoWeek: emtFloorDiv(day, 7) + 1,
        isoWeekday: weekday + 1,
        quarterNumber: day >= 364 ? null : emtFloorDiv(day, 91) + 1,
        weekOfQuarter: day >= 364 ? null : emtFloorDiv(day % 91, 7) + 1,
        weekdayName: EMT_WEEKDAY_NAMES[weekday]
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

// ---- weeks, quarters and dates in words (SPEC section 3a, English) ----

var EMT_SEASONS = ["Winter", "Spring", "Summer", "Fall"];

// "1st", "2nd", "3rd", "11th", "23rd"
function emtOrdinal(n) {
    var t = n % 100, u = n % 10;
    return n + (t >= 10 && t <= 20 ? "th" : u === 1 ? "st" : u === 2 ? "nd" : u === 3 ? "rd" : "th");
}

// The 1-based labels of a day of a week-year.
function emtLabels(weekYear, day) {
    if (!(Math.floor(day) === day && day >= 0 && day < emtYearLength(weekYear)))
        throw new RangeError("day out of range for year");
    var leap = day >= 364;
    return {
        isoWeek: emtFloorDiv(day, 7) + 1, isoWeekday: day % 7 + 1,
        quarterNumber: leap ? null : emtFloorDiv(day, 91) + 1,
        weekOfQuarter: leap ? null : emtFloorDiv(day % 91, 7) + 1,
        weekdayName: EMT_WEEKDAY_NAMES[day % 7], leapWeek: leap
    };
}

// Written-out form; style is "day", "quarter" (default), "season", "year", "week" or "display".
function emtWords(weekYear, day, style) {
    var L = emtLabels(weekYear, day), wd = L.weekdayName, y = emtFormatWeekYear(weekYear);
    if (style === undefined)
        style = "quarter";
    if (style === "day")
        return y + " day " + emtPad(day, 3);
    if (style === "display")
        return L.leapWeek ? wd + " \u00b7 leap week" : wd + " \u00b7 week " + L.isoWeek + " \u00b7 Q" + L.quarterNumber;
    if (L.leapWeek && (style === "quarter" || style === "season"))
        return "leap " + wd + " " + y;
    if (style === "quarter")
        return "the " + emtOrdinal(L.weekOfQuarter) + " " + wd + " of Q" + L.quarterNumber + " " + y;
    if (style === "season")
        return "the " + emtOrdinal(L.weekOfQuarter) + " " + wd + " of " + EMT_SEASONS[L.quarterNumber - 1] + " " + y;
    if (style === "year")
        return "the " + emtOrdinal(L.isoWeek) + " " + wd + " of " + y;
    if (style === "week")
        return wd + " of week " + L.isoWeek + ", " + y;
    throw new RangeError("unknown style");
}

function emtFormatWords(unixMs, style) {
    var f = emtFields(unixMs);
    return emtWords(f.weekYear, f.day, style);
}

// Strict inverse of emtWords (not the display line): returns {weekYear, day}, or throws.
function emtParseWords(s) {
    var WD = "(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)", Y = "(-?[0-9]{4,})",
        ORD = "([1-9][0-9]?)(st|nd|rd|th)", m, y, d, n, q;
    function year(t) {
        var digits = t.replace("-", "");
        if ((t.charAt(0) === "-" && /^0+$/.test(digits)) || (digits.length > 4 && digits.charAt(0) === "0"))
            throw new RangeError("non-canonical year");
        if (digits.length > 15)
            throw new RangeError("year out of range");
        return parseInt(t, 10);
    }
    function ord(num, suf) {
        n = parseInt(num, 10);
        if (emtOrdinal(n) !== num + suf)
            throw new RangeError("wrong ordinal suffix");
        return n;
    }
    if ((m = new RegExp("^" + Y + " day ([0-9]{3})$").exec(s))) {
        y = year(m[1]); d = parseInt(m[2], 10);
    } else if ((m = new RegExp("^the " + ORD + " " + WD + " of Q([1-4]) " + Y + "$").exec(s)) ||
               (m = new RegExp("^the " + ORD + " " + WD + " of (Winter|Spring|Summer|Fall|Autumn) " + Y + "$").exec(s))) {
        ord(m[1], m[2]);
        if (n > 13)
            throw new RangeError("a quarter has 13 weeks");
        q = /^[1-4]$/.test(m[4]) ? parseInt(m[4], 10) - 1 : (m[4] === "Autumn" ? 3 : EMT_SEASONS.indexOf(m[4]));
        y = year(m[5]); d = q * 91 + (n - 1) * 7 + EMT_WEEKDAY_NAMES.indexOf(m[3]);
    } else if ((m = new RegExp("^the " + ORD + " " + WD + " of " + Y + "$").exec(s))) {
        ord(m[1], m[2]);
        y = year(m[4]); d = (n - 1) * 7 + EMT_WEEKDAY_NAMES.indexOf(m[3]);
    } else if ((m = new RegExp("^" + WD + " of week ([1-9][0-9]?), " + Y + "$").exec(s))) {
        y = year(m[3]); d = (parseInt(m[2], 10) - 1) * 7 + EMT_WEEKDAY_NAMES.indexOf(m[1]);
    } else if ((m = new RegExp("^leap " + WD + " " + Y + "$").exec(s))) {
        y = year(m[2]); d = 364 + EMT_WEEKDAY_NAMES.indexOf(m[1]);
    } else {
        throw new RangeError("not an Earth Metric Time date in words");
    }
    if (!(d >= 0 && d < emtYearLength(y)))
        throw new RangeError("no such day in that year");
    return {weekYear: y, day: d};
}

// A few lines for a tooltip or popup.
function emtDescribe(unixMs) {
    var f = emtFields(unixMs);
    return [
        emtFormatStamp(unixMs, 5),
        emtWords(f.weekYear, f.day, "display"),
        emtWords(f.weekYear, f.day, "quarter"),
        "day " + emtPad(f.day, 3) + " of week-year " + emtFormatWeekYear(f.weekYear) +
            " (" + (f.longYear ? 371 : 364) + " days)",
        new Date(unixMs).toISOString().replace(".000Z", "Z") + " UTC"
    ];
}
export {emtFields, emtFormatStamp, emtFormatShort, emtFormatTime, emtFormatClock, emtMsUntilNextTick, emtDescribe, emtYearStart, emtYearLength, emtLabels, emtWords, emtFormatWords, emtParseWords, emtOrdinal};
