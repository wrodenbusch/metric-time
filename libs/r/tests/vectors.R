# Loads the shared test suite vectors.json and checks every section, using the
# package's vectorised functions on whole columns at a time.
#
# Which file: EMT_VECTORS if set; otherwise the repository's vectors/vectors.json when
# the tests run inside a checkout; otherwise the copy shipped in the package as
# tests/vectors.json (that is what CRAN's check farm uses). Whenever both the shipped
# copy and the repository's file are visible they must be byte-identical, so the copy
# cannot drift. Without any file the tests FAIL; they never skip silently.
library(earthmetrictime)

if (!requireNamespace("jsonlite", quietly = TRUE)) {
  # jsonlite is only Suggested, and CRAN checks without Suggested packages too.
  if (nzchar(Sys.getenv("NOT_CRAN"))) stop("the vector tests need the jsonlite package")
  cat("jsonlite is not installed: the shared vectors were NOT tested\n")
  quit(save = "no", status = 0)
}

find_vectors <- function() {
  shipped <- c("vectors.json", file.path("tests", "vectors.json"))
  shipped <- shipped[file.exists(shipped)][1]
  canonical <- Sys.getenv("EMT_VECTORS", "")
  if (nzchar(canonical) && !file.exists(canonical)) stop("EMT_VECTORS names a missing file: ", canonical)
  if (!nzchar(canonical)) {
    dir <- getwd()
    for (k in 1:8) {
      candidate <- file.path(dir, "vectors", "vectors.json")
      if (file.exists(candidate)) {
        canonical <- candidate
        break
      }
      dir <- dirname(dir)
    }
  }
  if (nzchar(canonical) && !is.na(shipped) && unname(tools::md5sum(canonical)) != unname(tools::md5sum(shipped))) {
    stop("tests/vectors.json differs from ", canonical, "; copy the repository's file into libs/r/tests/")
  }
  path <- if (nzchar(canonical)) canonical else shipped
  if (is.na(path)) stop("vectors.json not found; set EMT_VECTORS to its path")
  cat("vectors:", path, if (!is.na(shipped) && nzchar(canonical)) "(shipped copy identical)" else "", "\n")
  path
}
v <- jsonlite::fromJSON(find_vectors(), simplifyDataFrame = TRUE)
if (!identical(v$spec_version, "1.0-draft7")) stop("expected spec_version 1.0-draft7, file has ", v$spec_version)

checks <- 0
same <- function(got, want, what) {
  checks <<- checks + length(want)
  bad <- which(is.na(got) | is.na(want) | got != want)
  if (length(got) != length(want) || length(bad)) {
    stop(sprintf(
      "%s: %d of %d differ; first at %d: got %s, want %s", what, length(bad), length(want), bad[1],
      format(got[bad[1]]), format(want[bad[1]])
    ), call. = FALSE)
  }
}
fails <- function(expr) inherits(try(expr, silent = TRUE), "try-error")
count <- function(x, n, what) if (NROW(x) != n) stop(what, ": expected ", n, " cases, file has ", NROW(x))
NS <- 86400000000000

# ---------- instants ----------
i <- v$instants
count(i, 6576, "instants")
x <- emt_from_unix_ns(i$unix_ns)
same(emt_unix_ns(x), i$unix_ns, "unix_ns round trip")
same(emt_week_year(x), i$week_year, "week_year")
same(emt_day(x), i$day, "day")
same(sprintf("%.0f", emt_ns_of_day(x)), i$ns_of_day, "ns_of_day")
same(emt_weekday(x), i$weekday, "weekday")
same(emt_week(x), i$week, "week")
same(emt_quarter(x), i$quarter, "quarter")
same(emt_leap_week(x), i$leap_week, "leap_week")
same(emt_long_year(x), i$long_year, "long_year")
same(emt_mjd_day(x), i$mjd_day, "mjd_day")
f <- emt_fields(x)
same(f$week_year, i$week_year, "fields$week_year")
same(f$day, i$day, "fields$day")
same(f$mjd_day, i$mjd_day, "fields$mjd_day")
same(emt_date(x), i$date, "date")
same(emt_stamp(x, 0), i$date, "stamp0")
same(emt_stamp(x, 3), i$stamp3, "stamp3")
same(emt_stamp(x), i$stamp5, "stamp5")
same(as.character(x), i$stamp5, "as.character")
same(format(x), i$stamp5, "format")
same(emt_stamp(x, 9), i$stamp9, "stamp9")
same(emt_restricted(x, 3), i$restricted3, "restricted3")
same(emt_url(x, 3), i$url3, "url3")
same(emt_short(x), i$short3, "short3")
same(emt_time(x), i$time3, "time3")
same(emt_time(x, 5), i$time5, "time5")
same(emt_clock(x), i$clock3, "clock3")
same(emt_clock(x, 5), i$clock5, "clock5")
same(emt_mjd(x, 0), i$mjd0, "mjd0")
same(emt_mjd(x, 3), i$mjd3, "mjd3")
same(emt_mjd(x), i$mjd5, "mjd5")
same(format(x, form = "mjd", precision = 3), i$mjd3, "format(form = 'mjd')")

# Every parseable form names an interval that contains the instant.
inside <- function(text, width, what) {
  p <- emt_parse(text)
  diff <- as.numeric(emt_diff_ns(x, p)) # small, so exact as a double
  same(diff >= 0 & diff < width, rep(TRUE, length(text)), paste("interval of", what))
}
inside(i$date, NS, "date")
inside(i$stamp3, NS / 1e3, "stamp3")
inside(i$stamp5, NS / 1e5, "stamp5")
inside(i$stamp9, NS / 1e9, "stamp9")
inside(i$restricted3, NS / 1e3, "restricted3")
inside(i$mjd0, NS, "mjd0")
inside(i$mjd3, NS / 1e3, "mjd3")
inside(i$mjd5, NS / 1e5, "mjd5")
same(is.na(emt_parse(i$url3, strict = FALSE)), rep(TRUE, nrow(i)), "url form rejected by emt_parse")
same(emt_parse_url(i$url3) == emt_parse(i$stamp3), rep(TRUE, nrow(i)), "emt_parse_url")
same(emt_parse_time(i$time5) <= emt_ns_of_day(x), rep(TRUE, nrow(i)), "emt_parse_time")
same(emt_is_stamp(i$stamp5), rep(TRUE, nrow(i)), "emt_is_stamp(stamp)")
same(emt_is_stamp(c(i$restricted3, i$short3, i$mjd3)), rep(FALSE, 3 * nrow(i)), "emt_is_stamp(other forms)")

# Adapters. R's own calendar is an independent check: %G is the ISO week-year, %V the
# ISO week and %u the ISO weekday. (Rows where the platform's strftime cannot format
# the year are counted, not hidden.)
ct <- as.POSIXct(x)
same(inherits(ct, "POSIXct") && attr(ct, "tzone") == "UTC", TRUE, "as.POSIXct class")
back <- as_emt(ct)
same(emt_unix_day(back) == emt_unix_day(x) | abs(as.numeric(emt_diff_ns(back, x))) < 1e6, rep(TRUE, nrow(i)), "POSIXct round trip (within 1 ms far from 1970)")
near <- abs(emt_unix_day(x)) < 40000 # within about a century of 1970 a double holds microseconds
same(abs(as.numeric(emt_diff_ns(back[near], x[near]))) <= 1000, rep(TRUE, sum(near)), "POSIXct round trip to the microsecond")
d <- as.Date(x)
same(as.numeric(d), emt_unix_day(x), "as.Date")
same(as_emt(d) == emt_from_unix_day(emt_unix_day(x)), rep(TRUE, nrow(i)), "Date round trip")
iso <- suppressWarnings(format(d, "%G %V %u"))
usable <- !is.na(iso) & i$week_year >= 1 & i$week_year <= 9999
got_iso <- do.call(rbind, lapply(strsplit(iso[usable], " ", fixed = TRUE), as.numeric)) # %G is not zero-padded
same(got_iso[, 1], i$week_year[usable], "ISO week-year from format.Date")
same(got_iso[, 2], i$week[usable] + 1, "ISO week from format.Date")
same(got_iso[, 3], i$weekday[usable] + 1, "ISO weekday from format.Date")
cat(sprintf(
  "instants: %d of %d rows pass field-for-field, 0 skipped; %d also agree with R's own %%G %%V %%u (the rest have years outside 0001-9999); %d near 1970 round-trip POSIXct to the microsecond\n",
  nrow(i), nrow(i), sum(usable), sum(near)
))

# ---------- parsing ----------
count(v$parse_ok, 29, "parse_ok")
same(emt_unix_ns(emt_parse(v$parse_ok$input)), v$parse_ok$unix_ns, "parse_ok")
same(emt_unix_ns(as_emt(v$parse_ok$input)), v$parse_ok$unix_ns, "as_emt(character)")
count(v$parse_bad, 41, "parse_bad")
same(is.na(emt_parse(v$parse_bad, strict = FALSE)), rep(TRUE, 41), "parse_bad gives NA")
for (s in v$parse_bad) if (!fails(emt_parse(s))) stop("parse_bad accepted: ", encodeString(s, quote = "\""))
checks <- checks + 41
count(v$parse_url_ok, 3, "parse_url_ok")
same(emt_unix_ns(emt_parse_url(v$parse_url_ok$input)), v$parse_url_ok$unix_ns, "parse_url_ok")
count(v$time_ok, 9, "time_ok")
same(sprintf("%.0f", emt_parse_time(v$time_ok$input)), v$time_ok$ns_of_day, "time_ok")
count(v$time_bad, 17, "time_bad")
same(is.na(emt_parse_time(v$time_bad, strict = FALSE)), rep(TRUE, 17), "time_bad gives NA")
for (s in v$time_bad) if (!fails(emt_parse_time(s))) stop("time_bad accepted: ", encodeString(s, quote = "\""))
checks <- checks + 17

# ---------- years ----------
y <- v$years
count(y, 863, "years")
same(emt_year_start(y$week_year), y$start_unix_day, "year_start")
same(emt_year_length(y$week_year), y$length, "year_length")
same(emt_is_long_year(y$week_year), y$length == 371, "is_long_year")
first <- emt_from_fields(y$week_year, 0)
same(emt_unix_day(first), y$start_unix_day, "day 0")
same(emt_weekday(first), rep(0, 863), "day 0 is a Monday")
last <- emt_from_fields(y$week_year, y$length - 1, NS - 1)
same(emt_week_year(last), y$week_year, "last day week_year")
same(emt_day(last), y$length - 1, "last day")
if (!fails(emt_from_fields(2025, 364))) stop("2025@364 accepted")
p <- v$plus_years
count(p, 9, "plus_years")
r <- emt_plus_years_fields(p$week_year, p$day, p$years)
same(r$week_year, p$result_week_year, "plus_years week_year")
same(r$day, p$result_day, "plus_years day")
same(r$clamped, p$clamped, "plus_years clamped")
for (k in seq_len(nrow(p))) {
  strict <- fails(emt_plus_years_fields(p$week_year[k], p$day[k], p$years[k], overflow = "error"))
  if (strict != p$clamped[k]) stop("plus_years overflow = 'error' wrong for row ", k)
  to <- emt_plus_years(emt_from_fields(p$week_year[k], p$day[k], 46137600000000), p$years[k])
  same(c(emt_week_year(to), emt_day(to), emt_ns_of_day(to)), c(p$result_week_year[k], p$result_day[k], 46137600000000), "emt_plus_years")
}

# ---------- durations ----------
d <- v$durations
count(d, 9, "durations")
same(emt_format_duration(d$ns), d$d3, "d3")
same(emt_format_duration(d$ns, "d", 6), d$d6, "d6")
same(emt_format_duration(d$ns, "md", 1), d$md1, "md1")
same(emt_format_duration(d$ns, "md", 0), d$md0, "md0")
same(emt_format_duration(d$ns, "ud", 0), d$ud0, "ud0")
same(emt_format_duration(as.numeric(d$ns), "md", 1), d$md1, "md1 from doubles")
count(v$duration_ok, 27, "duration_ok")
same(emt_parse_duration(v$duration_ok$input), v$duration_ok$ns, "duration_ok")
count(v$duration_bad, 26, "duration_bad")
same(is.na(emt_parse_duration(v$duration_bad, strict = FALSE)), rep(TRUE, 26), "duration_bad gives NA")
for (s in v$duration_bad) if (!fails(emt_parse_duration(s))) stop("duration_bad accepted: ", encodeString(s, quote = "\""))
checks <- checks + 26
small <- nchar(v$duration_ok$ns) <= 15
same(emt_parse_duration(v$duration_ok$input[small], as = "numeric"), as.numeric(v$duration_ok$ns[small]), "duration_ok as numeric")
big <- suppressWarnings(emt_parse_duration("123456789.123456789d", as = "numeric"))
same(is.na(big), TRUE, "a duration beyond 2^53 ns is NA as a double, not a rounded number")
if (requireNamespace("bit64", quietly = TRUE)) {
  ok64 <- nchar(v$duration_ok$ns) <= 18
  same(as.character(emt_parse_duration(v$duration_ok$input[ok64], as = "integer64")), v$duration_ok$ns[ok64], "duration_ok as integer64")
  mag <- sub("-", "", i$unix_ns)
  in64 <- nchar(mag) < 19 | (nchar(mag) == 19 & mag <= "9223372036854775807")
  x64 <- emt_from_unix_ns(bit64::as.integer64(i$unix_ns[in64]))
  same(emt_unix_ns(x64), i$unix_ns[in64], "integer64 unix_ns")
  cat(sprintf("bit64: %d instants and %d durations passed through integer64\n", sum(in64), sum(ok64)))
} else {
  cat("bit64 is not installed: the integer64 paths were NOT tested\n")
}

# ---------- duration_roundtrip ----------
dr <- v$duration_roundtrip
count(dr, 200, "duration_roundtrip")
for (f in list(list("d18", "d", 18), list("d14", "d", 14), list("md15", "md", 15), list("ud12", "ud", 12), list("d6", "d", 6))) {
  text <- dr[[f[[1]]]]
  want <- dr[[paste0("parsed_", f[[1]])]]
  same(emt_format_duration(dr$ns, f[[2]], f[[3]]), text, paste("format", f[[1]]))
  same(emt_parse_duration(text), want, paste("parse", f[[1]]))
  again <- emt_format_duration(want, f[[2]], f[[3]])
  same(again == text | paste0("-", again) == text, rep(TRUE, 200), paste("format(parse(s)) == s for", f[[1]]))
  if (f[[1]] != "d6") same(want, dr$ns, paste(f[[1]], "carries the duration exactly"))
}

# ---------- roundtrip ----------
rt <- v$roundtrip
count(rt, 407, "roundtrip")
x <- emt_from_unix_ns(rt$unix_ns)
for (digits in c(12, 14, 18)) {
  stamp <- rt[[paste0("stamp", digits)]]
  mjd <- rt[[paste0("mjd", digits)]]
  want <- rt[[paste0("parsed", digits)]]
  same(emt_stamp(x, digits), stamp, paste0("stamp", digits))
  same(emt_mjd(x, digits), mjd, paste0("mjd", digits))
  same(emt_unix_ns(emt_parse(stamp)), want, paste0("parse(stamp", digits, ")"))
  same(emt_unix_ns(emt_parse(mjd)), want, paste0("parse(mjd", digits, ")"))
  same(emt_stamp(emt_parse(stamp), digits), stamp, "format(parse(s)) == s")
  same(emt_mjd(emt_parse(mjd), digits), mjd, "format(parse(s)) == s for MJD")
  if (digits >= 14) same(want, rt$unix_ns, paste(digits, "digits carry the instant exactly"))
}
same(emt_time(x, 18), rt$time18, "time18")
same(emt_parse_time(rt$time18), emt_ns_of_day(x), "parse(time18)")

# ---------- spoken ----------
s <- v$spoken
count(s, 1000, "spoken")
same(emt_spoken(s$millidays), s$text, "spoken")
same(emt_spoken(emt_from_unix_day(20000, s$millidays * 86400000000 + 86399999999)), s$text, "spoken(emt)")
if (!fails(emt_spoken(1000)) || !fails(emt_spoken(-1))) stop("spoken out of range accepted")

# ---------- words, labels and recurrences (SPEC 3a, draft 6) ----------
same_na <- function(got, want, what) {
  checks <<- checks + length(want)
  if (length(got) != length(want) || !identical(is.na(got), is.na(want)) || any(got != want, na.rm = TRUE)) {
    stop(what, ": differs", call. = FALSE)
  }
}
w <- v$words
count(w, 377, "words")
wday <- as.numeric(sub("^.* day ", "", w$day))
x <- emt_from_fields(w$week_year, wday, 46137600000000) # the time of day must not matter
L <- emt_labels(w$week_year, wday)
for (col in c("iso_week", "iso_weekday", "quarter_number", "week_of_quarter", "weekday_name", "leap_week")) {
  same_na(L[[col]], w[[col]], paste("labels", col))
}
same(emt_iso_week(x), w$iso_week, "emt_iso_week")
same(emt_iso_weekday(x), w$iso_weekday, "emt_iso_weekday")
same_na(emt_quarter_number(x), w$quarter_number, "emt_quarter_number")
same_na(emt_week_of_quarter(x), w$week_of_quarter, "emt_week_of_quarter")
same(emt_weekday_name(x), w$weekday_name, "emt_weekday_name")
same(emt_leap_week(x), w$leap_week, "emt_leap_week (words)")
f <- emt_fields(x)
same_na(f$quarter_number, w$quarter_number, "fields$quarter_number")
same(f$iso_week, w$iso_week, "fields$iso_week")
start <- emt_from_fields(w$week_year, wday)
for (style in c("day", "quarter", "season", "year", "week", "display")) {
  same(emt_words(x, style), w[[style]], paste("words", style))
  if (style != "display") {
    same(emt_unix_ns(emt_parse_words(w[[style]])), emt_unix_ns(start), paste("parse_words", style))
  }
}
same(emt_words(x), w$quarter, "words default style is quarter")
autumn <- sub(" of Fall ", " of Autumn ", w$season, fixed = TRUE)
same(emt_parse_words(autumn) == start, rep(TRUE, nrow(w)), "parse_words Autumn")
count(v$words_bad, 17, "words_bad")
same(is.na(emt_parse_words(v$words_bad, strict = FALSE)), rep(TRUE, 17), "words_bad gives NA")
for (s in v$words_bad) if (!fails(emt_parse_words(s))) stop("words_bad accepted: ", encodeString(s, quote = "\""))
checks <- checks + 17

rq <- v$recur_quarter
count(rq, 60, "recur_quarter")
same(emt_nth_weekday_of_quarter(rq$week_year, rq$quarter_number, rq$n, rq$iso_weekday), rq$day, "recur_quarter")
ry <- v$recur_year
count(ry, 25, "recur_year")
same(emt_nth_weekday_of_year(ry$week_year, ry$n, ry$iso_weekday), ry$day, "recur_year")
nq <- v$next_quarterly
count(nq, 60, "next_quarterly")
same(emt_unix_ns(emt_next_quarterly(emt_from_unix_ns(nq$after_unix_ns), nq$n, nq$iso_weekday)), nq$next_unix_ns, "next_quarterly")
cat(sprintf("draft 6: %d words rows x 6 styles, %d words_bad, %d recur_quarter, %d recur_year, %d next_quarterly\n",
  nrow(w), length(v$words_bad), nrow(rq), nrow(ry), nrow(nq)))

# ---------- units of duration, durations in words, moons (SPEC 3b and 3a, draft 7) ----------
u <- v$units
count(u, 5, "units")
same(emt_units()$name, u$name, "units name")
same(emt_units()$symbol, u$symbol, "units symbol")
same(emt_units()$ns, u$ns, "units ns")
same(sprintf("%.0f", c(EMT_DAY, EMT_DECIDAY, EMT_CENTIDAY, EMT_MILLIDAY, EMT_MICRODAY)), u$ns, "unit constants")
du <- v$duration_units
count(du, 52, "duration_units")
for (f in list(list("dd0", "dd", 0), list("dd3", "dd", 3), list("dd13", "dd", 13), list("cd0", "cd", 0), list("cd2", "cd", 2), list("cd12", "cd", 12))) {
  same(emt_format_duration(du$ns, f[[2]], f[[3]]), du[[f[[1]]]], paste("format", f[[1]]))
  same(emt_parse_duration(du[[f[[1]]]]), du[[paste0("parsed_", f[[1]])]], paste("parse", f[[1]]))
}
dw <- v$duration_words
count(dw, 50, "duration_words")
same(emt_duration_words(dw$ns), dw$auto_short, "duration_words auto short")
same(emt_duration_words(dw$ns, style = "formal"), dw$auto_formal, "duration_words auto formal")
for (col in setdiff(names(dw), c("ns", "auto_short", "auto_formal"))) {
  parts <- regmatches(col, regexec("^(short|formal)_([a-z]+)([0-9]+)$", col))[[1]]
  same(emt_duration_words(dw$ns, parts[3], parts[2], as.numeric(parts[4])), dw[[col]], paste("duration_words", col))
  back <- emt_parse_duration_words(dw[[col]])
  same(emt_duration_words(back, parts[3], parts[2], as.numeric(parts[4])), dw[[col]], paste("format(parse(s)) == s for", col))
}
same(emt_parse_duration_words(dw$auto_short), emt_parse_duration_words(dw$auto_formal), "short and formal read the same")
count(v$duration_words_ok, 19, "duration_words_ok")
same(emt_parse_duration_words(v$duration_words_ok$input), v$duration_words_ok$ns, "duration_words_ok")
count(v$duration_words_bad, 24, "duration_words_bad")
same(is.na(emt_parse_duration_words(v$duration_words_bad, strict = FALSE)), rep(TRUE, 24), "duration_words_bad gives NA")
for (s in v$duration_words_bad) if (!fails(emt_parse_duration_words(s))) stop("duration_words_bad accepted: ", encodeString(s, quote = "\""))
checks <- checks + 24
mo <- v$moons
count(mo, 377, "moons")
xm <- emt_from_fields(mo$week_year, mo$day, 46137600000000)
same_na(emt_moon(xm), mo$moon, "emt_moon")
same_na(emt_day_of_moon(xm), mo$day_of_moon, "emt_day_of_moon")
lm <- emt_labels(mo$week_year, mo$day)
same_na(lm$moon, mo$moon, "labels moon")
same_na(lm$day_of_moon, mo$day_of_moon, "labels day_of_moon")
same_na(emt_fields(xm)$moon, mo$moon, "fields$moon")
same(emt_words(xm, "moon"), mo$words, "words moon")
same(emt_unix_ns(emt_parse_words(mo$words)), emt_unix_ns(emt_from_fields(mo$week_year, mo$day)), "parse_words moon")
count(v$moons_bad, 14, "moons_bad")
same(is.na(emt_parse_words(v$moons_bad, strict = FALSE)), rep(TRUE, 14), "moons_bad gives NA")
for (s in v$moons_bad) if (!fails(emt_parse_words(s))) stop("moons_bad accepted: ", encodeString(s, quote = "\""))
checks <- checks + 14
cat(sprintf("draft 7: %d units, %d duration_units x 6 forms, %d duration_words x 14 forms, %d/%d duration_words ok/bad, %d moons, %d moons_bad\n",
  nrow(u), nrow(du), nrow(dw), nrow(v$duration_words_ok), length(v$duration_words_bad), nrow(mo), length(v$moons_bad)))

cat(checks, "vector checks passed\n")
