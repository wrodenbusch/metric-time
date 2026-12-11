# Earth Metric Time for R.
#
# An `emt` vector stores, for each instant, the Unix day number (as the double vector
# itself) and the nanoseconds elapsed in that day (attribute "ns"). Both are whole
# numbers far below 2^53, so every double is exact and the resolution is one nanosecond
# over the whole supported range, without any 64-bit integer type. Nanoseconds since
# the Unix epoch do NOT fit a double (2^53 ns is 104 days), so they are only ever
# exchanged as decimal character strings or bit64::integer64.

NS_PER_DAY <- 86400000000000
MJD_UNIX_EPOCH <- 40587
MAX_PRECISION <- 18L
MIN_WEEK_YEAR <- -999999999
MAX_WEEK_YEAR <- 999999999

# ---------- calendar arithmetic (R's %/% and %% are floor division already) ----------

.days_from_civil <- function(y, m, d) {
  y <- y - (m <= 2)
  era <- y %/% 400
  yoe <- y - era * 400
  doy <- (153 * (m + ifelse(m > 2, -3, 9)) + 2) %/% 5 + d - 1
  doe <- yoe * 365 + yoe %/% 4 - yoe %/% 100 + doy
  era * 146097 + doe - 719468
}

.civil_year <- function(unix_day) {
  z <- unix_day + 719468
  era <- z %/% 146097
  doe <- z - era * 146097
  yoe <- (doe - doe %/% 1460 + doe %/% 36524 - doe %/% 146096) %/% 365
  doy <- doe - (365 * yoe + yoe %/% 4 - yoe %/% 100)
  mp <- (5 * doy + 2) %/% 153
  yoe + era * 400 + (mp >= 10)
}

.weekday <- function(unix_day) (unix_day + 3) %% 7

.year_start <- function(week_year) {
  jan4 <- .days_from_civil(week_year, 1, 4)
  jan4 - .weekday(jan4)
}

.year_length <- function(week_year) .year_start(week_year + 1) - .year_start(week_year)

.MIN_UNIX_DAY <- .year_start(MIN_WEEK_YEAR)
.MAX_UNIX_DAY <- .year_start(MAX_WEEK_YEAR + 1) - 1

.whole <- function(x, what) {
  if (!(is.numeric(x) || (is.logical(x) && all(is.na(x))))) stop(what, " must be numeric", call. = FALSE)
  x <- as.numeric(x)
  if (any(x != floor(x), na.rm = TRUE)) stop(what, " must be whole numbers", call. = FALSE)
  x
}

.check_week_year <- function(week_year) {
  if (any(week_year < MIN_WEEK_YEAR | week_year > MAX_WEEK_YEAR, na.rm = TRUE)) {
    stop("week_year is outside the supported range -999999999..999999999", call. = FALSE)
  }
}

#' Week-years
#'
#' `emt_year_start()` gives the Unix day (days since 1970-01-01) of day 0 of a
#' week-year: the Monday of the week containing 4 January of that Gregorian year.
#' `emt_year_length()` is 364, or 371 in a long year; `emt_is_long_year()` says which.
#' 71 years in every 400 are long.
#'
#' @param week_year Numeric vector of ISO week-numbering years.
#' @return A numeric (or logical) vector the length of `week_year`.
#' @examples
#' emt_year_length(2025:2027)
#' emt_is_long_year(2026)
#' @export
emt_year_start <- function(week_year) {
  week_year <- .whole(week_year, "week_year")
  .check_week_year(week_year)
  .year_start(week_year)
}

#' @rdname emt_year_start
#' @export
emt_year_length <- function(week_year) {
  week_year <- .whole(week_year, "week_year")
  .check_week_year(week_year)
  .year_length(week_year)
}

#' @rdname emt_year_start
#' @export
emt_is_long_year <- function(week_year) emt_year_length(week_year) == 371

#' The same day number some week-years on
#'
#' "N years later" keeps the day number. A leap-week day (364-370) that lands in a
#' short year becomes day 363 with `overflow = "clamp"` and is an error with
#' `overflow = "error"`.
#'
#' @param week_year,day Numeric vectors: a week-year and a 0-based day in it.
#' @param years Whole number of week-years to add (may be negative).
#' @param overflow `"clamp"` (default) or `"error"`.
#' @return A data frame with columns `week_year`, `day` and `clamped`.
#' @examples
#' emt_plus_years_fields(2026, c(346, 370), 1)
#' @export
emt_plus_years_fields <- function(week_year, day, years, overflow = c("clamp", "error")) {
  overflow <- match.arg(overflow)
  week_year <- .whole(week_year, "week_year")
  day <- .whole(day, "day")
  years <- .whole(years, "years")
  .check_week_year(week_year)
  if (any(day < 0 | day >= .year_length(week_year), na.rm = TRUE)) stop("no such day in week_year", call. = FALSE)
  y <- week_year + years
  .check_week_year(y)
  clamped <- day >= .year_length(y)
  if (overflow == "error" && any(clamped, na.rm = TRUE)) stop("no such day in target week-year", call. = FALSE)
  data.frame(week_year = y, day = ifelse(clamped, 363, day + 0 * y), clamped = clamped)
}

# ---------- exact decimal strings <-> (day, ns) pairs ----------

.is_int_string <- function(x) grepl("\\A-?(0|[1-9][0-9]*)\\z", x, perl = TRUE) & x != "-0"

# Long division of non-negative decimal strings by NS_PER_DAY, two digits at a time so
# that the running remainder times 100 stays below 2^53.
.divmod_day <- function(mag) {
  mag <- ifelse(nchar(mag) %% 2 == 1, paste0("0", mag), mag)
  width <- max(nchar(mag), 2L)
  mag <- paste0(strrep("0", width - nchar(mag)), mag)
  q <- numeric(length(mag))
  r <- numeric(length(mag))
  for (k in seq(1L, width, by = 2L)) {
    r <- r * 100 + as.numeric(substr(mag, k, k + 1L))
    q <- q * 100 + r %/% NS_PER_DAY
    r <- r %% NS_PER_DAY
  }
  list(q = q, r = r)
}

# Signed nanoseconds (character, whole numeric or integer64) -> floor-split (day, ns).
.ns_to_pair <- function(x, what = "nanoseconds") {
  if (inherits(x, "integer64")) x <- as.character(x)
  if (is.numeric(x)) {
    x <- .whole(x, what)
    if (any(abs(x) > 2^53, na.rm = TRUE)) {
      stop(what, " above 2^53 cannot be exact in a double; pass a character string or bit64::integer64", call. = FALSE)
    }
    return(list(day = x %/% NS_PER_DAY, ns = x %% NS_PER_DAY))
  }
  if (!is.character(x)) stop(what, " must be character, numeric or integer64", call. = FALSE)
  bad <- !is.na(x) & !.is_int_string(x)
  if (any(bad)) stop("not a decimal integer: ", encodeString(x[bad][1], quote = "\""), call. = FALSE)
  na <- is.na(x)
  x[na] <- "0"
  neg <- startsWith(x, "-")
  mag <- sub("^-", "", x)
  if (any(nchar(mag) > 30L)) stop(what, " out of range", call. = FALSE)
  d <- .divmod_day(mag)
  day <- ifelse(neg, ifelse(d$r == 0, -d$q, -d$q - 1), d$q)
  ns <- ifelse(neg & d$r != 0, NS_PER_DAY - d$r, d$r)
  day[na] <- NA
  ns[na] <- NA
  list(day = day, ns = ns)
}

# (day, ns) with 0 <= ns < NS_PER_DAY -> exact decimal string of day * NS_PER_DAY + ns.
.pair_to_string <- function(day, ns) {
  e11 <- 1e11 # NS_PER_DAY == 864 * 1e11
  neg <- !is.na(day) & day < 0
  hi <- ifelse(neg, -day * 864 - ns %/% e11, day * 864 + ns %/% e11)
  lo <- ns %% e11
  borrow <- neg & lo > 0
  hi <- hi - borrow
  lo <- ifelse(borrow, e11 - lo, lo)
  out <- ifelse(hi == 0, sprintf("%.0f", lo), paste0(sprintf("%.0f", hi), sprintf("%011.0f", lo)))
  out <- paste0(ifelse(neg, "-", ""), out)
  out[is.na(day)] <- NA_character_
  out
}

# ---------- the emt class ----------

.new_emt <- function(day, ns) structure(day, ns = ns, class = "emt")

.pair <- function(x) {
  if (!inherits(x, "emt")) x <- as_emt(x)
  list(day = as.numeric(unclass(x)), ns = attr(x, "ns"))
}

.checked_emt <- function(day, ns) {
  if (any(day < .MIN_UNIX_DAY | day > .MAX_UNIX_DAY, na.rm = TRUE)) {
    stop("instant is outside the Earth Metric Time range (week-years -999999999..999999999)", call. = FALSE)
  }
  if (any(ns < 0 | ns >= NS_PER_DAY, na.rm = TRUE)) stop("ns_of_day must be in [0, 86400000000000)", call. = FALSE)
  ns[is.na(day)] <- NA
  day[is.na(ns)] <- NA
  .new_emt(day, ns)
}

#' Create Earth Metric Time instants
#'
#' An `emt` vector holds instants on the POSIX time scale at nanosecond resolution.
#' `emt_from_fields()` builds them from EMT fields, `emt_from_unix_day()` from a Unix
#' day number, `emt_from_unix_ns()` from nanoseconds since 1970-01-01T00:00:00Z, and
#' `emt_now()` reads the system clock (microsecond resolution).
#'
#' Nanoseconds since the Unix epoch do not fit in a double (2^53 ns is 104 days), so
#' `emt_from_unix_ns()` takes decimal **character strings** or `bit64::integer64`;
#' whole doubles are accepted only up to 2^53 in magnitude.
#'
#' @param week_year ISO week-numbering year. **Not** the Gregorian year.
#' @param day Day of the week-year, counting from 0 (0-363, or 0-370 in a long year).
#' @param ns_of_day Nanoseconds since the day began at 00:00 UTC.
#' @param unix_day Days since 1970-01-01 (negative before it).
#' @param unix_ns Nanoseconds since the Unix epoch: character, `integer64`, or whole
#'   numeric no larger than 2^53.
#' @return An `emt` vector.
#' @examples
#' emt_from_fields(2026, 346, 46137600000000)
#' emt_from_unix_ns("1796906937600000000")
#' @export
emt_from_fields <- function(week_year, day, ns_of_day = 0) {
  week_year <- .whole(week_year, "week_year")
  day <- .whole(day, "day")
  ns_of_day <- .whole(ns_of_day, "ns_of_day")
  .check_week_year(week_year)
  if (any(day < 0 | day >= .year_length(week_year), na.rm = TRUE)) stop("no such day in week_year", call. = FALSE)
  if (min(length(week_year), length(day), length(ns_of_day)) == 0L) return(.new_emt(numeric(0), numeric(0)))
  n <- max(length(week_year), length(day), length(ns_of_day))
  .checked_emt(rep_len(.year_start(week_year) + day, n), rep_len(ns_of_day, n))
}

#' @rdname emt_from_fields
#' @export
emt_from_unix_day <- function(unix_day, ns_of_day = 0) {
  unix_day <- .whole(unix_day, "unix_day")
  ns_of_day <- .whole(ns_of_day, "ns_of_day")
  if (min(length(unix_day), length(ns_of_day)) == 0L) return(.new_emt(numeric(0), numeric(0)))
  n <- max(length(unix_day), length(ns_of_day))
  .checked_emt(rep_len(unix_day, n), rep_len(ns_of_day, n))
}

#' @rdname emt_from_fields
#' @export
emt_from_unix_ns <- function(unix_ns) {
  p <- .ns_to_pair(unix_ns, "unix_ns")
  .checked_emt(p$day, p$ns)
}

#' @rdname emt_from_fields
#' @export
emt_now <- function() as_emt(Sys.time())

#' Convert to and from Earth Metric Time
#'
#' `as_emt()` converts `POSIXct`, `POSIXlt`, `Date` and character vectors (parsed with
#' [emt_parse()]). `as.POSIXct()` and `as.Date()` convert back. Every conversion goes
#' through the instant; time zones are irrelevant.
#'
#' A `POSIXct` is a double count of seconds, good to about a microsecond for present-day
#' dates, so `as_emt()` reads it **to the nearest microsecond** and `as.POSIXct()` gives
#' the nearest double. Use [emt_unix_ns()] / [emt_from_unix_ns()] or an 18-digit stamp
#' when nanoseconds matter. `as.Date()` gives the UTC calendar day (the time of day is
#' dropped); a `Date` converts to the start of that day.
#'
#' @param x Object to convert.
#' @param tz Time zone attribute for the resulting `POSIXct` (display only).
#' @param ... Passed on to methods.
#' @return An `emt` vector, a `POSIXct` or a `Date`.
#' @examples
#' x <- as_emt(as.POSIXct("2026-12-10 12:48:57.6", tz = "UTC"))
#' x
#' as.POSIXct(x)
#' as_emt(as.Date("2027-01-01"))   # 2026@368: the week-year is not the Gregorian year
#' @export
as_emt <- function(x, ...) UseMethod("as_emt")

#' @rdname as_emt
#' @export
as_emt.emt <- function(x, ...) x

#' @rdname as_emt
#' @export
as_emt.POSIXct <- function(x, ...) {
  sec <- as.numeric(unclass(x))
  day <- floor(sec / 86400)
  us <- round((sec - day * 86400) * 1e6) # nearest microsecond: see Details
  carry <- !is.na(us) & us >= 86400e6
  day[carry] <- day[carry] + 1
  us[carry] <- 0
  .checked_emt(day, us * 1000)
}

#' @rdname as_emt
#' @export
as_emt.POSIXlt <- function(x, ...) as_emt(as.POSIXct(x))

#' @rdname as_emt
#' @export
as_emt.Date <- function(x, ...) {
  day <- floor(as.numeric(unclass(x)))
  .checked_emt(day, 0 * day)
}

#' @rdname as_emt
#' @export
as_emt.character <- function(x, ...) emt_parse(x, ...)

#' @rdname as_emt
#' @export
as_emt.logical <- function(x, ...) {
  if (!all(is.na(x))) stop("only NA can be converted from logical to emt", call. = FALSE)
  .new_emt(rep(NA_real_, length(x)), rep(NA_real_, length(x)))
}

#' @rdname as_emt
#' @export
as.POSIXct.emt <- function(x, tz = "UTC", ...) {
  p <- .pair(x)
  .POSIXct(p$day * 86400 + p$ns / 1e9, tz = tz)
}

#' @rdname as_emt
#' @export
as.Date.emt <- function(x, ...) structure(as.numeric(unclass(x)), class = "Date")

# ----- fields -----

#' Fields of an instant
#'
#' These counts start at 0, for arithmetic: `emt_day()` is 0-363 (0-370 in a long
#' year), `emt_weekday()` is 0 = Monday ... 6 = Sunday, `emt_week()` is 0-52 and
#' `emt_quarter()` is 0-3, with 4 meaning the leap week (days 364-370), which belongs
#' to no quarter. For display use the 1-based labels of [emt_iso_week()] and friends
#' (week 1-53, Monday = 1, Q1-Q4). `emt_fields()` includes both.
#'
#' `emt_week_year()` is the ISO 8601 week-numbering year. It is **not** the Gregorian
#' year: 1 January 2027 is `2026@368`. Nothing in this package is called plain `year`.
#'
#' @param x An `emt` vector (or something [as_emt()] converts).
#' @return A numeric or logical vector; `emt_unix_ns()` returns exact decimal strings,
#'   and `emt_fields()` a data frame with one column per field.
#' @examples
#' x <- emt_parse("2026@346.534")
#' emt_week_year(x); emt_day(x); emt_weekday(x)
#' emt_fields(x)
#' @export
emt_week_year <- function(x) {
  d <- .pair(x)$day
  .civil_year(d - .weekday(d) + 3)
}

#' @rdname emt_week_year
#' @export
emt_day <- function(x) {
  d <- .pair(x)$day
  d - .year_start(.civil_year(d - .weekday(d) + 3))
}

#' @rdname emt_week_year
#' @export
emt_ns_of_day <- function(x) .pair(x)$ns

#' @rdname emt_week_year
#' @export
emt_weekday <- function(x) .weekday(.pair(x)$day)

#' @rdname emt_week_year
#' @export
emt_week <- function(x) emt_day(x) %/% 7

#' @rdname emt_week_year
#' @export
emt_quarter <- function(x) emt_day(x) %/% 91

#' @rdname emt_week_year
#' @export
emt_leap_week <- function(x) emt_day(x) >= 364

#' @rdname emt_week_year
#' @export
emt_long_year <- function(x) .year_length(emt_week_year(x)) == 371

#' @rdname emt_week_year
#' @export
emt_mjd_day <- function(x) .pair(x)$day + MJD_UNIX_EPOCH

#' @rdname emt_week_year
#' @export
emt_unix_day <- function(x) .pair(x)$day

#' @rdname emt_week_year
#' @export
emt_millidays <- function(x) .pair(x)$ns %/% (NS_PER_DAY / 1000)

#' @rdname emt_week_year
#' @export
emt_unix_ns <- function(x) {
  p <- .pair(x)
  .pair_to_string(p$day, p$ns)
}

#' @rdname emt_week_year
#' @export
emt_fields <- function(x) {
  day <- emt_day(x)
  data.frame(
    week_year = emt_week_year(x), day = day, ns_of_day = emt_ns_of_day(x), weekday = emt_weekday(x),
    week = day %/% 7, quarter = day %/% 91, leap_week = day >= 364, long_year = emt_long_year(x),
    mjd_day = emt_mjd_day(x), .labels(day)[c("iso_week", "iso_weekday", "quarter_number", "week_of_quarter", "weekday_name", "moon", "day_of_moon")]
  )
}

# ----- formatting (fractions are TRUNCATED, never rounded) -----

.precision <- function(precision, min) {
  if (!is.numeric(precision) || length(precision) != 1L || is.na(precision) || precision != floor(precision) ||
    precision < min || precision > MAX_PRECISION) {
    stop("precision must be a single whole number from ", min, " to ", MAX_PRECISION, call. = FALSE)
  }
  as.integer(precision)
}

# Exactly `precision` digits of ns / per, truncated: long division one digit at a time,
# so that nothing exceeds 2^53.
.frac_digits <- function(ns, per, precision) {
  out <- character(length(ns))
  for (k in seq_len(precision)) {
    ns <- ns * 10
    out <- paste0(out, sprintf("%.0f", ns %/% per))
    ns <- ns %% per
  }
  out
}

.fmt_year <- function(wy) paste0(ifelse(wy < 0, "-", ""), sprintf("%04.0f", abs(wy)))

.stamp <- function(x, sep, precision, with_year = TRUE) {
  precision <- .precision(precision, 0)
  p <- .pair(x)
  wy <- emt_week_year(x)
  year <- if (with_year) .fmt_year(wy) else ""
  out <- paste0(year, sep, sprintf("%03.0f", p$day - .year_start(wy)))
  if (precision > 0) out <- paste0(out, ".", .frac_digits(p$ns, NS_PER_DAY, precision))
  out[is.na(p$day)] <- NA_character_
  out
}

#' Written forms
#'
#' Each function returns a character vector. Fractions are **truncated, never
#' rounded**; `precision` is the number of fraction digits, 0 to 18.
#'
#' * `emt_stamp()`: `2026@346.53412`, the canonical date and time (precision 0 gives the date).
#' * `emt_date()`: `2026@346`.
#' * `emt_restricted()`: `2026emt346.53412`, the only fallback where `@` is not allowed.
#' * `emt_url()`: `2026%40346.53412`, for a URL path or query.
#' * `emt_short()`: `@346.534`, display only; never stored or parsed.
#' * `emt_time()`: `534emt` or `534.12emt`, the time of day alone (precision 3 or more).
#' * `emt_clock()`: `.534`, clock faces only (precision 1 or more).
#' * `emt_mjd()`: `mjd61384.53412`, the Modified Julian Date, truncated toward minus infinity.
#' * `emt_spoken()`: `"five thirty-four E M T"`; takes an `emt` vector or millidays 0-999.
#'
#' A stamp of 14 or more digits carries a nanosecond instant exactly:
#' `emt_parse(emt_stamp(x, 18))` is `x`.
#'
#' @section Saving: `as.character()`, `format()` and `print()` write the 5-digit
#'   display form, which names an interval of 0.864 seconds. Anything that goes
#'   through `as.character()` -- `write.csv()`, `paste()`, `factor()` and so `table()`
#'   -- therefore keeps only that much. To save instants without loss write
#'   `emt_stamp(x, 18)` or `emt_unix_ns(x)`. (`==`, `match()`, `%in%`, `unique()` and
#'   `duplicated()` compare the exact instant.)
#'
#' A stamp has the shape of an e-mail address. Never auto-link one, check
#' [emt_is_stamp()] before treating text as an address or host, and in a URL use
#' `emt_url()` in the path or query, never directly after `//`.
#'
#' @param x An `emt` vector (or something [as_emt()] converts).
#' @param precision Number of fraction digits (a single whole number).
#' @param form For `format()`: one of `"stamp"`, `"date"`, `"restricted"`, `"url"`,
#'   `"short"`, `"time"`, `"clock"`, `"mjd"`.
#' @param ... Ignored.
#' @return A character vector the length of `x`.
#' @examples
#' x <- emt_parse("2026@346.534")
#' emt_stamp(x, 3); emt_time(x); emt_mjd(x, 3); emt_url(x, 3); emt_spoken(x)
#' format(x, precision = 9)
#' @export
emt_stamp <- function(x, precision = 5) .stamp(x, "@", precision)

#' @rdname emt_stamp
#' @export
emt_date <- function(x) .stamp(x, "@", 0)

#' @rdname emt_stamp
#' @export
emt_restricted <- function(x, precision = 5) .stamp(x, "emt", precision)

#' @rdname emt_stamp
#' @export
emt_url <- function(x, precision = 5) .stamp(x, "%40", precision)

#' @rdname emt_stamp
#' @export
emt_short <- function(x, precision = 3) .stamp(x, "@", precision, with_year = FALSE)

#' @rdname emt_stamp
#' @export
emt_time <- function(x, precision = 3) {
  precision <- .precision(precision, 3)
  p <- .pair(x)
  d <- .frac_digits(p$ns, NS_PER_DAY, precision)
  out <- paste0(substr(d, 1, 3), if (precision > 3) paste0(".", substr(d, 4, precision)) else "", "emt")
  out[is.na(p$day)] <- NA_character_
  out
}

#' @rdname emt_stamp
#' @export
emt_clock <- function(x, precision = 3) {
  precision <- .precision(precision, 1)
  p <- .pair(x)
  out <- paste0(".", .frac_digits(p$ns, NS_PER_DAY, precision))
  out[is.na(p$day)] <- NA_character_
  out
}

#' @rdname emt_stamp
#' @export
emt_mjd <- function(x, precision = 5) {
  precision <- .precision(precision, 0)
  p <- .pair(x)
  # With M the whole MJD day and F the truncated fraction digits the value is M + 0.F.
  # For negative M that is written -(|M| - 0.F), which needs a borrow when F is not zero.
  m <- p$day + MJD_UNIX_EPOCH
  frac <- .frac_digits(p$ns, NS_PER_DAY, precision)
  neg <- !is.na(m) & m < 0
  borrow <- neg & grepl("[1-9]", frac)
  if (any(borrow)) {
    # frac = 10^precision - frac: nine's complement before the last non-zero digit,
    # ten's complement of that digit, zeros after it.
    f <- frac[borrow]
    head <- sub("^(.*)[1-9]0*$", "\\1", f)
    last <- as.numeric(sub("^.*([1-9])0*$", "\\1", f))
    zeros <- sub("^.*[1-9](0*)$", "\\1", f)
    frac[borrow] <- paste0(chartr("0123456789", "9876543210", head), 10 - last, zeros)
  }
  whole <- abs(m) - borrow
  out <- paste0("mjd", ifelse(neg, "-", ""), sprintf("%.0f", whole), if (precision > 0) paste0(".", frac) else "")
  out[is.na(p$day)] <- NA_character_
  out
}

.ONES <- c(
  "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
  "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"
)
.TENS <- c("", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety")

#' @rdname emt_stamp
#' @export
emt_spoken <- function(x) {
  md <- if (inherits(x, "emt")) emt_millidays(x) else .whole(x, "millidays")
  if (any(md < 0 | md > 999, na.rm = TRUE)) stop("millidays must be 0 to 999", call. = FALSE)
  na <- is.na(md)
  md[na] <- 0
  h <- md %/% 100
  r <- md %% 100
  tail <- ifelse(r == 0, "hundred",
    ifelse(r < 10, paste("oh", .ONES[r + 1]),
      ifelse(r < 20, .ONES[r + 1],
        paste0(.TENS[r %/% 10 + 1], ifelse(r %% 10 != 0, paste0("-", .ONES[r %% 10 + 1]), ""))
      )
    )
  )
  out <- paste(.ONES[h + 1], tail, "E M T")
  out[na] <- NA_character_
  out
}

#' @rdname emt_stamp
#' @export
format.emt <- function(x, precision = NULL, form = "stamp", ...) {
  form <- match.arg(form, c("stamp", "date", "restricted", "url", "short", "time", "clock", "mjd"))
  if (is.null(precision)) precision <- if (form %in% c("short", "time", "clock")) 3 else 5
  switch(form,
    stamp = emt_stamp(x, precision),
    date = emt_date(x),
    restricted = emt_restricted(x, precision),
    url = emt_url(x, precision),
    short = emt_short(x, precision),
    time = emt_time(x, precision),
    clock = emt_clock(x, precision),
    mjd = emt_mjd(x, precision)
  )
}

#' @export
as.character.emt <- function(x, ...) emt_stamp(x, 5) # display precision: see ?emt_stamp, "Saving"

#' @export
print.emt <- function(x, ...) {
  cat("<emt[", length(x), "]>\n", sep = "")
  if (length(x)) print(emt_stamp(x, 5), quote = FALSE, ...)
  invisible(x)
}

#' @export
length.emt <- function(x) length(unclass(x))

#' @export
`[.emt` <- function(x, i, ...) .new_emt(unclass(x)[i], attr(x, "ns")[i])

#' @export
`[[.emt` <- function(x, i) .new_emt(unclass(x)[[i]], attr(x, "ns")[[i]])

#' @export
`[<-.emt` <- function(x, i, value) {
  value <- .pair(value)
  day <- as.numeric(unclass(x))
  ns <- attr(x, "ns")
  day[i] <- value$day
  ns[i] <- value$ns
  .new_emt(day, ns)
}

#' @export
c.emt <- function(...) {
  parts <- lapply(list(...), .pair)
  .new_emt(unlist(lapply(parts, `[[`, "day")), unlist(lapply(parts, `[[`, "ns")))
}

#' @export
rep.emt <- function(x, ...) .new_emt(rep(as.numeric(unclass(x)), ...), rep(attr(x, "ns"), ...))

#' @export
is.na.emt <- function(x) is.na(as.numeric(unclass(x)))

#' @export
unique.emt <- function(x, ...) x[!duplicated(emt_unix_ns(x))]

# duplicated(), match(), %in% and table() would otherwise see only the day number (the
# double itself) or the 5-digit as.character(); compare the exact instant instead.

#' @export
duplicated.emt <- function(x, incomparables = FALSE, ...) duplicated(emt_unix_ns(x), incomparables = incomparables, ...)

#' @export
anyDuplicated.emt <- function(x, incomparables = FALSE, ...) anyDuplicated(emt_unix_ns(x), incomparables = incomparables, ...)

#' @export
mtfrm.emt <- function(x) emt_unix_ns(x)

#' @export
as.list.emt <- function(x, ...) lapply(seq_along(x), function(k) x[k])

#' @export
Summary.emt <- function(..., na.rm = FALSE) {
  if (!.Generic %in% c("min", "max", "range")) {
    stop("'", .Generic, "' is not defined for emt vectors", call. = FALSE)
  }
  x <- c.emt(...)
  missing <- is.na(x)
  width <- if (.Generic == "range") 2L else 1L
  if (any(missing) && !na.rm) return(.new_emt(rep(NA_real_, width), rep(NA_real_, width)))
  x <- x[!missing]
  if (!length(x)) stop("no non-missing instants to take the ", .Generic, " of", call. = FALSE)
  p <- .pair(x)
  o <- order(p$day, p$ns)
  switch(.Generic, min = x[o[1]], max = x[o[length(o)]], range = x[c(o[1], o[length(o)])])
}

#' @export
summary.emt <- function(object, ...) {
  ok <- object[!is.na(object)]
  out <- if (length(ok)) c(Min = emt_stamp(min(ok)), Max = emt_stamp(max(ok))) else c(Min = NA_character_, Max = NA_character_)
  nas <- sum(is.na(object))
  if (nas) out <- c(out, "NA's" = as.character(nas))
  noquote(out)
}

#' @export
as.data.frame.emt <- function(x, row.names = NULL, optional = FALSE, ..., nm = deparse1(substitute(x))) {
  force(nm)
  as.data.frame.vector(x, row.names = row.names, optional = optional, ..., nm = nm)
}

#' @export
xtfrm.emt <- function(x) {
  # A rank that orders by (day, ns) exactly; day * NS_PER_DAY + ns would lose precision.
  p <- .pair(x)
  o <- order(p$day, p$ns, na.last = TRUE)
  rank <- numeric(length(o))
  rank[o] <- seq_along(o)
  same <- c(FALSE, diff(p$day[o]) == 0 & diff(p$ns[o]) == 0)
  for (k in which(same)) rank[o[k]] <- rank[o[k - 1]]
  rank[is.na(p$day)] <- NA
  rank
}

#' Compare instants
#'
#' `==`, `!=`, `<`, `<=`, `>` and `>=` compare `emt` vectors exactly, to the nanosecond.
#' Arithmetic operators are not defined; use [emt_add_days()], [emt_add_ns()],
#' [emt_plus_years()] and [emt_diff_ns()].
#'
#' @param e1,e2 `emt` vectors (or objects [as_emt()] converts).
#' @return A logical vector.
#' @examples
#' x <- emt_parse(c("2026@346.534", "2026@347"))
#' x[1] < x[2]
#' @export
Ops.emt <- function(e1, e2) {
  if (!.Generic %in% c("==", "!=", "<", "<=", ">", ">=")) {
    stop("'", .Generic, "' is not defined for emt vectors; see ?emt_add_days", call. = FALSE)
  }
  a <- .pair(e1)
  b <- .pair(e2)
  cmp <- sign(a$day - b$day)
  cmp <- ifelse(cmp == 0, sign(a$ns - b$ns), cmp)
  switch(.Generic,
    `==` = cmp == 0, `!=` = cmp != 0, `<` = cmp < 0, `<=` = cmp <= 0, `>` = cmp > 0, `>=` = cmp >= 0
  )
}

# ----- arithmetic -----

#' Arithmetic on instants
#'
#' `emt_add_days()` moves by whole days at the same time of day; `emt_add_ns()` by
#' nanoseconds (whole numeric up to 2^53, character, or `integer64`);
#' `emt_plus_years()` keeps the day number and time of day `years` week-years on (see
#' [emt_plus_years_fields()] for the leap-week rule). `emt_diff_ns()` is `a - b` in
#' nanoseconds as exact decimal strings; `emt_diff_days()` is the difference of the day
#' numbers. There is no year-length duration unit.
#'
#' @param x,a,b `emt` vectors.
#' @param days,years Whole numbers (may be negative).
#' @param ns Nanoseconds: whole numeric, character or `integer64`.
#' @param overflow `"clamp"` (default) or `"error"`.
#' @return An `emt` vector; `emt_diff_ns()` a character vector, `emt_diff_days()` numeric.
#' @examples
#' x <- emt_parse("2026@346.534")
#' emt_add_days(x, 25)
#' emt_add_ns(x, 250 * 86400000000)   # 250 millidays
#' emt_plus_years(emt_parse("2026@368"), 1)
#' emt_diff_ns(emt_add_days(x, 1), x)
#' @export
emt_add_days <- function(x, days) {
  p <- .pair(x)
  .checked_emt(p$day + .whole(days, "days"), p$ns + 0 * days)
}

#' @rdname emt_add_days
#' @export
emt_add_ns <- function(x, ns) {
  p <- .pair(x)
  d <- .ns_to_pair(ns)
  total <- p$ns + d$ns
  carry <- !is.na(total) & total >= NS_PER_DAY
  .checked_emt(p$day + d$day + carry, total - carry * NS_PER_DAY)
}

#' @rdname emt_add_days
#' @export
emt_plus_years <- function(x, years, overflow = c("clamp", "error")) {
  overflow <- match.arg(overflow)
  r <- emt_plus_years_fields(emt_week_year(x), emt_day(x), years, overflow)
  emt_from_fields(r$week_year, r$day, emt_ns_of_day(x))
}

#' @rdname emt_add_days
#' @export
emt_diff_ns <- function(a, b) {
  a <- .pair(a)
  b <- .pair(b)
  dn <- a$ns - b$ns
  borrow <- !is.na(dn) & dn < 0
  .pair_to_string(a$day - b$day - borrow, dn + borrow * NS_PER_DAY)
}

#' @rdname emt_add_days
#' @export
emt_diff_days <- function(a, b) .pair(a)$day - .pair(b)$day

# ----- parsing (strict) -----

.STAMP_RE <- "\\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\\.([0-9]{1,18}))?\\z"
.MJD_RE <- "\\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\\.([0-9]{1,18}))?\\z"
.TIME_RE <- "\\A([0-9]{3})(?:\\.([0-9]{1,15}))?(?:emt| EMT)\\z"
.DURATION_RE <- "\\A(-?)([0-9]+)(?:\\.([0-9]{1,18}))?(d|dd|cd|md|ud|\u00b5d)\\z"

# Capture groups of a whole-string match as a character matrix; rows of NA where the
# string does not match. Unmatched optional groups are "".
.groups <- function(x, pattern, n) {
  x <- enc2utf8(x)
  x[is.na(x)] <- ""
  hit <- regmatches(x, regexec(pattern, x, perl = TRUE))
  out <- matrix(NA_character_, length(x), n)
  ok <- lengths(hit) == n + 1L
  if (any(ok)) out[ok, ] <- do.call(rbind, hit[ok])[, -1, drop = FALSE]
  out
}

# Fraction digits of a day -> floor(ns), the remainder numerator and its denominator:
# the interval the digits name starts at floor + rem / p nanoseconds and is 864 / p ns
# wide. NS_PER_DAY is 864e11, which keeps everything below 2^53.
.frac_parts <- function(digits) {
  n <- nchar(digits)
  short <- n <= 11
  d <- suppressWarnings(as.numeric(ifelse(short, digits, substr(digits, 1, 11))))
  d[n == 0] <- 0
  floor_ns <- ifelse(short, d * 10^(11 - pmin(n, 11)) * 864, 0)
  rem <- numeric(length(digits))
  p <- rep(1, length(digits))
  long <- !short
  if (any(long)) {
    k <- n[long] - 11
    lo <- as.numeric(substr(digits[long], 12, n[long])) * 864
    p[long] <- 10^k
    floor_ns[long] <- d[long] * 864 + lo %/% p[long]
    rem[long] <- lo %% p[long]
  }
  list(floor = floor_ns, rem = rem, p = p)
}

# The earliest whole nanosecond inside the named interval; if the interval is narrower
# than a nanosecond and holds none, the floor of its start (SPEC section 3).
.frac_to_ns <- function(digits) {
  f <- .frac_parts(digits)
  f$floor + (f$rem != 0 & f$p - f$rem < 864)
}

# The same rule for a negative day count: nanoseconds to go back from -n days.
.frac_to_ns_negative <- function(digits) {
  f <- .frac_parts(digits)
  f$floor + (f$rem >= 864)
}

.parse <- function(x, url) {
  n <- length(x)
  day <- rep(NA_real_, n)
  ns <- rep(NA_real_, n)
  if (url) x <- sub("%40", "@", x, fixed = TRUE)

  g <- .groups(x, .STAMP_RE, 5L)
  ok <- !is.na(g[, 2])
  ok[ok] <- !((nchar(g[ok, 2]) > 4 & startsWith(g[ok, 2], "0")) | (g[ok, 1] == "-" & grepl("^0+$", g[ok, 2]))) &
    nchar(g[ok, 2]) <= 9
  if (any(ok)) {
    wy <- as.numeric(g[ok, 2]) * ifelse(g[ok, 1] == "-", -1, 1)
    d <- as.numeric(g[ok, 4])
    exists <- d < .year_length(wy)
    day[ok] <- ifelse(exists, .year_start(wy) + d, NA)
    ns[ok] <- ifelse(exists, .frac_to_ns(g[ok, 5]), NA)
  }

  g <- .groups(x, .MJD_RE, 3L)
  ok <- !is.na(g[, 2])
  ok[ok] <- !(nchar(g[ok, 2]) > 1 & startsWith(g[ok, 2], "0")) & nchar(g[ok, 2]) <= 15 &
    !(g[ok, 1] == "-" & grepl("^0+$", g[ok, 2]) & grepl("^0*$", g[ok, 3]))
  if (any(ok)) {
    m <- as.numeric(g[ok, 2])
    neg <- g[ok, 1] == "-"
    back <- .frac_to_ns_negative(g[ok, 3])
    d <- ifelse(neg, -m - MJD_UNIX_EPOCH - (back > 0), m - MJD_UNIX_EPOCH)
    t <- ifelse(neg, ifelse(back > 0, NS_PER_DAY - back, 0), .frac_to_ns(g[ok, 3]))
    inside <- d >= .MIN_UNIX_DAY & d <= .MAX_UNIX_DAY
    day[ok] <- ifelse(inside, d, NA)
    ns[ok] <- ifelse(inside, t, NA)
  }
  list(day = day, ns = ns)
}

.strict <- function(result_na, x, strict, what) {
  bad <- result_na & !is.na(x)
  if (strict && any(bad)) {
    first <- x[bad][1]
    bytes <- charToRaw(first)
    if (length(bytes) > 60L) first <- paste0(rawToChar(bytes[1:60]), "...") # never echo a huge hostile string
    stop("not ", what, ": ", encodeString(first, quote = "\""),
      if (sum(bad) > 1) paste0(" (and ", sum(bad) - 1, " more)") else "",
      call. = FALSE
    )
  }
}

#' Parse Earth Metric Time strings
#'
#' `emt_parse()` reads stamps (`2026@346.534`), dates (`2026@346`), the restricted form
#' (`2026emt346.534`) and labelled day counts (`mjd61384.534`, `MJD 61384.534`).
#' `emt_parse_url()` also accepts the URL spelling `2026%40346.534`.
#' `emt_parse_time()` reads a time alone (`534emt`, `534.12emt`, `534 EMT`) and returns
#' nanoseconds since the start of the day. `emt_is_stamp()` says whether each string is
#' a valid stamp or date in the `@` form.
#'
#' Parsing is strict: the whole string must match, with no surrounding white space, no
#' sign on non-negative years, ASCII digits only, and the day must exist in that
#' week-year (`2025@364` is invalid: 2025 is a short year). The short form
#' (`@346.534`), the clock form (`.534`) and a bare number are never parsed.
#'
#' A written value names an interval, and the result is the earliest nanosecond inside
#' it (for up to 11 fraction digits that is exactly the interval's start). So
#' `emt_parse(emt_stamp(x, p))` is `x` for `p >= 14`, and a parsed string formats back
#' to itself.
#'
#' @param x Character vector.
#' @param strict If `TRUE` (default) an invalid string is an error; if `FALSE` it gives `NA`.
#' @return An `emt` vector; for `emt_parse_time()` a numeric vector of nanoseconds; for
#'   `emt_is_stamp()` a logical vector.
#' @examples
#' emt_parse(c("2026@346.534", "mjd61384.534", "2026emt346"))
#' emt_parse(c("2025@364", "@346.534"), strict = FALSE)
#' emt_parse_time("534emt")
#' emt_is_stamp(c("2026@046.534", "2026@example.com"))
#' @export
emt_parse <- function(x, strict = TRUE) {
  x <- as.character(x)
  p <- .parse(x, url = FALSE)
  .strict(is.na(p$day), x, strict, "an Earth Metric Time string")
  .new_emt(p$day, p$ns)
}

#' @rdname emt_parse
#' @export
emt_parse_url <- function(x, strict = TRUE) {
  x <- as.character(x)
  p <- .parse(x, url = TRUE)
  .strict(is.na(p$day), x, strict, "an Earth Metric Time string")
  .new_emt(p$day, p$ns)
}

#' @rdname emt_parse
#' @export
emt_parse_time <- function(x, strict = TRUE) {
  x <- as.character(x)
  g <- .groups(x, .TIME_RE, 2L)
  out <- rep(NA_real_, length(x))
  ok <- !is.na(g[, 1])
  if (any(ok)) out[ok] <- .frac_to_ns(paste0(g[ok, 1], g[ok, 2]))
  .strict(is.na(out), x, strict, "an Earth Metric Time time of day")
  out
}

#' @rdname emt_parse
#' @export
emt_is_stamp <- function(x) {
  x <- as.character(x)
  !is.na(x) & grepl("@", x, fixed = TRUE) & !is.na(.parse(x, url = FALSE)$day)
}

# ----- durations -----

# Minimal exact arithmetic on non-negative decimal strings, for values beyond 2^53.
.big_mul_small <- function(s, m) {
  digits <- rev(as.numeric(strsplit(s, "", fixed = TRUE)[[1]]))
  out <- numeric(0)
  carry <- 0
  for (d in digits) {
    v <- d * m + carry
    out <- c(out, v %% 10)
    carry <- v %/% 10
  }
  while (carry > 0) {
    out <- c(out, carry %% 10)
    carry <- carry %/% 10
  }
  sub("^0+(?=.)", "", paste(rev(out), collapse = ""), perl = TRUE)
}

.big_add <- function(a, b) {
  n <- max(nchar(a), nchar(b)) + 1L
  da <- rev(as.numeric(strsplit(paste0(strrep("0", n - nchar(a)), a), "", fixed = TRUE)[[1]]))
  db <- rev(as.numeric(strsplit(paste0(strrep("0", n - nchar(b)), b), "", fixed = TRUE)[[1]]))
  carry <- 0
  for (k in seq_len(n)) {
    v <- da[k] + db[k] + carry
    da[k] <- v %% 10
    carry <- v %/% 10
  }
  sub("^0+(?=.)", "", paste(rev(da), collapse = ""), perl = TRUE)
}

.UNIT_E <- c(d = 11, dd = 10, cd = 9, md = 8, ud = 5) # nanoseconds per unit are 864 * 10^e

#' Durations in decimal days
#'
#' `emt_format_duration()` writes a number of nanoseconds as decimal days (`0.062d`),
#' decidays (`0.6dd`), centidays (`6.2cd`), millidays (`62.5md`) or microdays
#' (`62500ud`), truncated toward zero; the default output (days, 3 digits) is unchanged. The whole
#' part of the result must stay below 2^53 output units (about 9 x 10^15 days in
#' `"d"`, 9 x 10^12 in `"md"`, 9 x 10^9 in `"ud"`); longer durations are an error
#' (the reference has no bound).
#' `emt_parse_duration()` reads those forms (and the micro-sign spelling of `ud`) strictly: an optional `-`,
#' digits with no leading zeros beyond a single `0`, an optional `.` with 1 to 18
#' digits, then the unit, and no white space. At most 30 digits before the point
#' are accepted (the reference has no limit; nothing that long is a meaningful
#' duration, and refusing it keeps parsing fast on hostile input).
#'
#' Nanosecond counts are exact decimal **character strings** by default, because a
#' double is exact only up to 2^53 ns (104 days). `as = "numeric"` returns doubles and
#' gives `NA` with a warning for any value that a double cannot hold exactly;
#' `as = "integer64"` needs the bit64 package.
#'
#' @param ns Nanoseconds: character, whole numeric (up to 2^53) or `integer64`.
#' @param unit `"d"`, `"dd"`, `"cd"`, `"md"` or `"ud"` (see [EMT_DAY] for their sizes).
#' @param precision Number of fraction digits, 0 to 18.
#' @param x Character vector of durations.
#' @param strict If `TRUE` (default) an invalid string is an error; if `FALSE` it gives `NA`.
#' @param as Type of the result: `"character"` (default), `"numeric"` or `"integer64"`.
#' @return A character vector (or as requested by `as`).
#' @examples
#' emt_format_duration(5400e9, "md", 1)
#' emt_parse_duration(c("62.5md", "0.0625d", "-1.5d", "2cd", "1dd"))
#' emt_format_duration(30 * 60e9, "cd", 2)   # 30 minutes: "2.08cd"
#' emt_parse_duration("62.5md", as = "numeric")
#' @export
emt_format_duration <- function(ns, unit = c("d", "dd", "cd", "md", "ud"), precision = 3) {
  unit <- match.arg(unit)
  precision <- .precision(precision, 0)
  if (inherits(ns, "integer64")) ns <- as.character(ns)
  if (is.numeric(ns)) {
    ns <- .whole(ns, "ns")
    if (any(abs(ns) > 2^53, na.rm = TRUE)) stop("ns above 2^53 cannot be exact in a double; pass a character string", call. = FALSE)
    ns <- sprintf("%.0f", ns)
    ns[ns == "NA"] <- NA_character_
  }
  na <- is.na(ns)
  ns[na] <- "0"
  if (any(!.is_int_string(ns))) stop("ns must be decimal integers", call. = FALSE)
  neg <- startsWith(ns, "-")
  d <- .divmod_day(sub("^-", "", ns))
  per <- 864 * 10^.UNIT_E[[unit]]
  scale <- NS_PER_DAY / per
  if (any(d$q * scale > 2^53)) stop("duration too long to format", call. = FALSE)
  whole <- d$q * scale + d$r %/% per
  frac <- .frac_digits(d$r %% per, per, precision)
  nonzero <- whole != 0 | grepl("[1-9]", frac)
  out <- paste0(ifelse(neg & nonzero, "-", ""), sprintf("%.0f", whole), if (precision > 0) paste0(".", frac) else "", unit)
  out[na] <- NA_character_
  out
}

#' @rdname emt_format_duration
#' @export
emt_parse_duration <- function(x, strict = TRUE, as = c("character", "numeric", "integer64")) {
  as <- match.arg(as)
  x <- as.character(x)
  g <- .groups(x, .DURATION_RE, 4L)
  ok <- !is.na(g[, 2])
  # More than 30 integer digits is far beyond any time range; refusing it up front keeps
  # the digit-by-digit arithmetic below from being a quadratic-time trap on hostile input.
  ok[ok] <- !(nchar(g[ok, 2]) > 1 & startsWith(g[ok, 2], "0")) & nchar(g[ok, 2]) <= 30
  out <- rep(NA_character_, length(x))
  for (i in which(ok)) {
    e <- .UNIT_E[[if (g[i, 4] == "\u00b5d") "ud" else g[i, 4]]]
    f <- g[i, 3]
    len <- nchar(f)
    # |ns| = whole * 864 * 10^e + (frac * 864 * 10^e / 10^len), each part below 2^53.
    part <- if (len == 0) {
      0
    } else if (len <= e) {
      as.numeric(f) * 864 * 10^(e - len)
    } else {
      hi <- if (e > 0) as.numeric(substr(f, 1, e)) else 0
      # The same rule as for instants: the digits name an interval 864 / p ns wide that
      # starts at ... + rem / p; take the smallest whole nanosecond inside it, else the floor.
      p <- 10^(len - e)
      lo <- as.numeric(substr(f, e + 1, len)) * 864
      rem <- lo %% p
      hi * 864 + lo %/% p + (rem != 0 && p - rem < 864)
    }
    mag <- .big_add(paste0(.big_mul_small(g[i, 2], 864), strrep("0", e)), sprintf("%.0f", part))
    out[i] <- if (g[i, 1] == "-" && mag != "0") paste0("-", mag) else mag
  }
  .strict(is.na(out), x, strict, "an Earth Metric Time duration")
  switch(as,
    character = out,
    numeric = {
      num <- suppressWarnings(as.numeric(out))
      inexact <- !is.na(num) & (abs(num) > 2^53 | sprintf("%.0f", num) != out)
      if (any(inexact)) {
        warning("durations above 2^53 ns are not exact as doubles; returning NA for them", call. = FALSE)
        num[inexact] <- NA
      }
      num
    },
    integer64 = {
      if (!requireNamespace("bit64", quietly = TRUE)) stop("as = \"integer64\" needs the bit64 package", call. = FALSE)
      bit64::as.integer64(out)
    }
  )
}
