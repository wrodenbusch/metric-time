# Weeks, quarters and dates in words (SPEC section 3a, draft 6).
#
# Day numbers count from 0 because they measure days elapsed. Weeks, weekdays and
# quarters are labels and, for display, count from 1 like every calendar's labels. The
# 0-based emt_week(), emt_weekday() and emt_quarter() stay for arithmetic.

.WEEKDAYS <- c("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
.SEASONS <- c("Winter", "Spring", "Summer", "Fall")
.MIDDOT <- "\u00b7"

# 1-based labels of 0-based day numbers (already known to exist in their year).
.labels <- function(day) {
  leap <- day >= 364
  data.frame(
    iso_week = day %/% 7 + 1,
    iso_weekday = day %% 7 + 1,
    quarter_number = ifelse(leap, NA_real_, day %/% 91 + 1),
    week_of_quarter = ifelse(leap, NA_real_, (day %% 91) %/% 7 + 1),
    weekday_name = .WEEKDAYS[day %% 7 + 1],
    leap_week = leap,
    moon = ifelse(leap, NA_real_, day %/% 28 + 1),
    day_of_moon = ifelse(leap, NA_real_, day %% 28 + 1),
    stringsAsFactors = FALSE
  )
}

#' Week, weekday and quarter labels for display
#'
#' The 1-based labels of SPEC section 3a, for showing to people:
#' `emt_iso_week()` is 1-53 (the ISO 8601 week number), `emt_iso_weekday()` is
#' 1 = Monday ... 7 = Sunday, `emt_quarter_number()` is 1-4 and
#' `emt_week_of_quarter()` is 1-13. The leap week (days 364-370 of a long year) has
#' no quarter and no week of the quarter: both are `NA` there, and
#' [emt_leap_week()] is `TRUE`. `emt_weekday_name()` is the English weekday name.
#'
#' Moons (draft 7, optional) divide the 364 ordinary days into 13 four-week moons:
#' `emt_moon()` is 1-13 and `emt_day_of_moon()` 1-28. Every moon begins on a Monday;
#' the leap week belongs to no moon (both are `NA` there). Quarters stay the primary
#' division, and moons and quarters never mix in one written date.
#'
#' The 0-based [emt_week()], [emt_weekday()] and [emt_quarter()] remain for
#' arithmetic. `emt_labels()` gives every label for a week-year and day number, as
#' the reference's `labels()` does.
#'
#' @param x An `emt` vector (or something [as_emt()] converts).
#' @param week_year,day Numeric vectors: a week-year and a 0-based day in it.
#' @return A numeric or character vector the length of `x`; `emt_labels()` a data
#'   frame with columns `iso_week`, `iso_weekday`, `quarter_number`,
#'   `week_of_quarter`, `weekday_name`, `leap_week`, `moon` and `day_of_moon`.
#' @examples
#' x <- emt_parse("2026@346.534")
#' emt_iso_week(x); emt_iso_weekday(x); emt_quarter_number(x); emt_week_of_quarter(x)
#' emt_weekday_name(x); emt_moon(x); emt_day_of_moon(x)   # moon 13, day 11
#' emt_labels(2026, c(346, 368))
#' @export
emt_iso_week <- function(x) emt_day(x) %/% 7 + 1

#' @rdname emt_iso_week
#' @export
emt_iso_weekday <- function(x) emt_weekday(x) + 1

#' @rdname emt_iso_week
#' @export
emt_quarter_number <- function(x) .labels(emt_day(x))$quarter_number

#' @rdname emt_iso_week
#' @export
emt_week_of_quarter <- function(x) .labels(emt_day(x))$week_of_quarter

#' @rdname emt_iso_week
#' @export
emt_weekday_name <- function(x) .WEEKDAYS[emt_weekday(x) + 1]

#' @rdname emt_iso_week
#' @export
emt_moon <- function(x) .labels(emt_day(x))$moon

#' @rdname emt_iso_week
#' @export
emt_day_of_moon <- function(x) .labels(emt_day(x))$day_of_moon

#' @rdname emt_iso_week
#' @export
emt_labels <- function(week_year, day) {
  week_year <- .whole(week_year, "week_year")
  day <- .whole(day, "day")
  .check_week_year(week_year)
  if (any(day < 0 | day >= .year_length(week_year), na.rm = TRUE)) stop("no such day in week_year", call. = FALSE)
  if (min(length(week_year), length(day)) == 0L) day <- numeric(0)
  else day <- rep_len(day + 0 * week_year, max(length(week_year), length(day)))
  .labels(day)
}

#' English ordinal numbers
#'
#' `emt_ordinal(c(1, 2, 3, 11, 22))` is `"1st" "2nd" "3rd" "11th" "22nd"`, the suffixes
#' used in dates in words.
#'
#' @param n Whole numbers.
#' @return A character vector.
#' @examples
#' emt_ordinal(1:13)
#' @export
emt_ordinal <- function(n) {
  n <- .whole(n, "n")
  m100 <- n %% 100
  m10 <- n %% 10
  suffix <- ifelse(m100 >= 10 & m100 <= 20, "th",
    ifelse(m10 == 1, "st", ifelse(m10 == 2, "nd", ifelse(m10 == 3, "rd", "th")))
  )
  out <- paste0(sprintf("%.0f", n), suffix)
  out[is.na(n)] <- NA_character_
  out
}

#' Dates in words
#'
#' `emt_words()` writes the day of each instant in the official English wording of
#' SPEC section 3a; the time of day is ignored. For `2026@346`:
#'
#' | `style` | result |
#' |---|---|
#' | `"quarter"` (default) | `the 11th Thursday of Q4 2026` |
#' | `"season"` | `the 11th Thursday of Fall 2026` |
#' | `"year"` | `the 50th Thursday of 2026` |
#' | `"week"` | `Thursday of week 50, 2026` |
#' | `"day"` | `2026 day 346` |
#' | `"moon"` | `moon 13, day 11, 2026` (2026@094 is `moon 4, day 11, 2026`) |
#' | `"display"` | `Thursday · week 50 · Q4` (a display line, not parsed back) |
#'
#' In the leap week the `"quarter"`, `"season"` and `"moon"` styles give `leap Thursday 2026`,
#' and `"display"` gives `Thursday · leap week`. Seasons are names for quarters
#' (Q1 Winter ... Q4 Fall), not astronomical seasons; use quarters in contracts,
#' schedules and software.
#'
#' `emt_parse_words()` reads exactly those forms back (all but `"display"`), and
#' `Autumn` as well as `Fall`. It is strict: casing, single spaces and the correct
#' ordinal suffix are required (`the 11st Thursday ...` is refused), a quarter has 13
#' weeks, a year 13 moons of 28 days, and the day must exist in that week-year (`leap Thursday 2025` is refused:
#' 2025 has no leap week). The result is the start (00:00 UTC) of that day.
#' Free-form natural language is not read.
#'
#' @param x For `emt_words()`, an `emt` vector (or something [as_emt()] converts);
#'   for `emt_parse_words()`, a character vector.
#' @param style One of `"quarter"`, `"season"`, `"year"`, `"week"`, `"day"`, `"moon"`, `"display"`.
#' @param strict If `TRUE` (default) an invalid string is an error; if `FALSE` it gives `NA`.
#' @return `emt_words()` a character vector; `emt_parse_words()` an `emt` vector.
#' @examples
#' x <- emt_parse("2026@346.534")
#' emt_words(x)
#' emt_words(x, "season"); emt_words(x, "week"); emt_words(x, "moon"); emt_words(x, "display")
#' emt_words(emt_parse("2026@367"))
#' emt_parse_words(c("the 1st Thursday of Spring 2026", "Thursday of week 50, 2026"))
#' emt_parse_words("the 11st Thursday of Q4 2026", strict = FALSE)
#' @export
emt_words <- function(x, style = c("quarter", "season", "year", "week", "day", "moon", "display")) {
  style <- match.arg(style)
  day <- emt_day(x)
  L <- .labels(day)
  y <- .fmt_year(emt_week_year(x))
  wd <- L$weekday_name
  leap <- L$leap_week
  num <- function(v) sprintf("%.0f", v)
  out <- switch(style,
    day = paste0(y, " day ", sprintf("%03.0f", day)),
    display = ifelse(leap, paste0(wd, " ", .MIDDOT, " leap week"),
      paste0(wd, " ", .MIDDOT, " week ", num(L$iso_week), " ", .MIDDOT, " Q", num(L$quarter_number))
    ),
    quarter = ifelse(leap, paste0("leap ", wd, " ", y),
      paste0("the ", emt_ordinal(L$week_of_quarter), " ", wd, " of Q", num(L$quarter_number), " ", y)
    ),
    season = ifelse(leap, paste0("leap ", wd, " ", y),
      paste0("the ", emt_ordinal(L$week_of_quarter), " ", wd, " of ", .SEASONS[L$quarter_number], " ", y)
    ),
    moon = ifelse(leap, paste0("leap ", wd, " ", y),
      paste0("moon ", num(L$moon), ", day ", num(L$day_of_moon), ", ", y)
    ),
    year = paste0("the ", emt_ordinal(L$iso_week), " ", wd, " of ", y),
    week = paste0(wd, " of week ", num(L$iso_week), ", ", y)
  )
  out[is.na(day)] <- NA_character_
  out
}

.W_YEAR <- "(-?[0-9]{4,})"
.W_WD <- paste0("(", paste(.WEEKDAYS, collapse = "|"), ")")
.W_ORD <- "([1-9][0-9]?)(st|nd|rd|th)"
.W_RE <- list(
  day = paste0("\\A", .W_YEAR, " day ([0-9]{3})\\z"),
  quarter = paste0("\\Athe ", .W_ORD, " ", .W_WD, " of Q([1-4]) ", .W_YEAR, "\\z"),
  season = paste0("\\Athe ", .W_ORD, " ", .W_WD, " of (Winter|Spring|Summer|Fall|Autumn) ", .W_YEAR, "\\z"),
  year = paste0("\\Athe ", .W_ORD, " ", .W_WD, " of ", .W_YEAR, "\\z"),
  week = paste0("\\A", .W_WD, " of week ([1-9][0-9]?), ", .W_YEAR, "\\z"),
  leap = paste0("\\Aleap ", .W_WD, " ", .W_YEAR, "\\z"),
  moon = paste0("\\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), ", .W_YEAR, "\\z")
)

# Canonical year text -> number, or NA: no "-0000", no leading zero beyond four digits,
# and within the supported range (at most nine digits).
.words_year <- function(s) {
  mag <- sub("^-", "", s)
  bad <- (startsWith(s, "-") & grepl("^0+$", mag)) | (nchar(mag) > 4 & startsWith(mag, "0")) | nchar(mag) > 9
  y <- suppressWarnings(as.numeric(s))
  y[bad] <- NA
  y
}

#' @rdname emt_words
#' @export
emt_parse_words <- function(x, strict = TRUE) {
  x <- as.character(x)
  wy <- rep(NA_real_, length(x))
  day <- rep(NA_real_, length(x))
  wd_index <- function(name) match(name, .WEEKDAYS) - 1
  for (kind in names(.W_RE)) {
    n_groups <- c(day = 2L, quarter = 5L, season = 5L, year = 4L, week = 3L, leap = 2L, moon = 3L)[[kind]]
    g <- .groups(x, .W_RE[[kind]], n_groups)
    hit <- which(!is.na(g[, 1]))
    if (!length(hit)) next
    g <- g[hit, , drop = FALSE]
    if (kind == "day") {
      y <- .words_year(g[, 1])
      d <- as.numeric(g[, 2])
    } else if (kind == "leap") {
      y <- .words_year(g[, 2])
      d <- 364 + wd_index(g[, 1])
    } else if (kind == "moon") {
      mo <- as.numeric(g[, 1])
      dm <- as.numeric(g[, 2])
      y <- .words_year(g[, 3])
      d <- ifelse(mo >= 1 & mo <= 13 & dm >= 1 & dm <= 28, (mo - 1) * 28 + dm - 1, NA) # 13 moons of 28 days
    } else if (kind == "week") {
      y <- .words_year(g[, 3])
      d <- (as.numeric(g[, 2]) - 1) * 7 + wd_index(g[, 1])
    } else {
      n <- as.numeric(g[, 1])
      w <- wd_index(g[, 3])
      if (kind == "year") {
        y <- .words_year(g[, 4])
        d <- (n - 1) * 7 + w
      } else {
        q <- if (kind == "quarter") as.numeric(g[, 4]) - 1 else match(g[, 4], c("Winter", "Spring", "Summer", "Fall", "Autumn")) - 1
        q[q == 4] <- 3 # Autumn is Fall
        y <- .words_year(g[, 5])
        d <- ifelse(n > 13, NA, q * 91 + (n - 1) * 7 + w) # a quarter has 13 weeks
      }
      d[emt_ordinal(n) != paste0(g[, 1], g[, 2])] <- NA # wrong ordinal suffix
    }
    ok <- !is.na(y) & !is.na(d)
    ok[ok] <- d[ok] >= 0 & d[ok] < .year_length(y[ok])
    wy[hit[ok]] <- y[ok]
    day[hit[ok]] <- d[ok]
  }
  .strict(is.na(day), x, strict, "an Earth Metric Time date in words")
  ok <- !is.na(day)
  unix_day <- rep(NA_real_, length(x))
  unix_day[ok] <- .year_start(wy[ok]) + day[ok]
  .new_emt(unix_day, ifelse(ok, 0, NA_real_))
}

#' Recurring days: the nth weekday of a quarter or a week-year
#'
#' `emt_nth_weekday_of_quarter()` gives the day number (0-based) of the `n`th given
#' weekday of a quarter: `n` is 1-13, or -1 to -13 counting from the end (the last
#' Friday of a quarter is its 13th). Because every quarter is exactly 13 weeks, the
#' answer does not depend on the week-year: "every third Monday of the quarter" is
#' days 014, 105, 196 and 287 in every year.
#'
#' `emt_nth_weekday_of_year()` gives the day number of the `n`th given weekday of a
#' week-year: `n` is 1-52 (1-53 in a long year) or negative from the end; `n` equals
#' the ISO week.
#'
#' `emt_next_quarterly()` gives the start (00:00 UTC) of the next `n`th-weekday-of-the-
#' quarter strictly after each instant.
#'
#' Weekdays are 1-based here (`iso_weekday`, 1 = Monday ... 7 = Sunday), as in the
#' written forms. Arguments are recycled; anything out of range is an error.
#'
#' @param week_year Week-year(s).
#' @param quarter_number Quarter(s), 1-4.
#' @param n Ordinal(s), as above; never 0.
#' @param iso_weekday Weekday(s), 1 = Monday ... 7 = Sunday.
#' @param x An `emt` vector (or something [as_emt()] converts).
#' @return Day numbers (numeric); `emt_next_quarterly()` an `emt` vector.
#' @examples
#' emt_nth_weekday_of_quarter(2026, 4, 11, 4)    # 346: the 11th Thursday of Q4
#' emt_nth_weekday_of_quarter(2026, 1:4, 3, 1)   # every third Monday of the quarter
#' emt_nth_weekday_of_quarter(2026, 4, -1, 5)    # the last Friday of Q4
#' emt_nth_weekday_of_year(2026, 50, 4)          # 346
#' emt_next_quarterly(emt_parse("2026@346.534"), 3, 1)
#' @export
emt_nth_weekday_of_quarter <- function(week_year, quarter_number, n, iso_weekday) {
  week_year <- .whole(week_year, "week_year")
  quarter_number <- .whole(quarter_number, "quarter_number")
  n <- .whole(n, "n")
  iso_weekday <- .whole(iso_weekday, "iso_weekday")
  .check_week_year(week_year)
  bad <- quarter_number < 1 | quarter_number > 4 | iso_weekday < 1 | iso_weekday > 7
  if (any(bad, na.rm = TRUE) || any(n == 0 | n < -13 | n > 13, na.rm = TRUE)) {
    stop("out of range: quarter_number 1-4, n 1-13 or -1 to -13, iso_weekday 1-7", call. = FALSE)
  }
  len <- c(length(week_year), length(quarter_number), length(n), length(iso_weekday))
  if (min(len) == 0L) return(numeric(0))
  week <- ifelse(n > 0, n - 1, 13 + n)
  rep_len((quarter_number - 1) * 91 + week * 7 + iso_weekday - 1 + 0 * week_year, max(len))
}

#' @rdname emt_nth_weekday_of_quarter
#' @export
emt_nth_weekday_of_year <- function(week_year, n, iso_weekday) {
  week_year <- .whole(week_year, "week_year")
  n <- .whole(n, "n")
  iso_weekday <- .whole(iso_weekday, "iso_weekday")
  .check_week_year(week_year)
  len <- c(length(week_year), length(n), length(iso_weekday))
  if (min(len) == 0L) return(numeric(0))
  week_year <- rep_len(week_year, max(len))
  n <- rep_len(n, max(len))
  iso_weekday <- rep_len(iso_weekday, max(len))
  weeks <- .year_length(week_year) %/% 7
  if (any(iso_weekday < 1 | iso_weekday > 7 | n == 0 | n < -weeks | n > weeks, na.rm = TRUE)) {
    stop("out of range: n 1-52 (53 in a long year) or negative from the end, iso_weekday 1-7", call. = FALSE)
  }
  week <- ifelse(n > 0, n - 1, weeks + n)
  week * 7 + iso_weekday - 1
}

#' @rdname emt_nth_weekday_of_quarter
#' @export
emt_next_quarterly <- function(x, n, iso_weekday) {
  p <- .pair(x)
  len <- c(length(p$day), length(n), length(iso_weekday))
  if (min(len) == 0L) return(.new_emt(numeric(0), numeric(0)))
  # Day number of the nth weekday is the same in every quarter of every year.
  offset <- emt_nth_weekday_of_quarter(2026, 1, n, iso_weekday)
  day <- rep_len(p$day, max(len))
  offset <- rep_len(offset, max(len))
  wy <- emt_week_year(.new_emt(day, 0 * day))
  out <- rep(NA_real_, length(day))
  # Candidates in time order: the four quarters of this week-year, then of the next.
  # A day start is after the instant exactly when its day number is greater.
  for (dy in 0:1) {
    start <- .year_start(wy + dy)
    for (q in 0:3) {
      cand <- start + q * 91 + offset
      take <- is.na(out) & !is.na(cand) & cand > day
      out[take] <- cand[take]
    }
  }
  .checked_emt(out, ifelse(is.na(out), NA_real_, 0))
}
