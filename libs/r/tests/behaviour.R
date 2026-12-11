# Behaviour the vectors do not cover: vector semantics, arithmetic, ranges, guards.
library(earthmetrictime)
fails <- function(expr) inherits(try(expr, silent = TRUE), "try-error")
NS <- 86400000000000

x <- emt_parse(c("2026@346.534", "2027@000", NA, "1970@003"))
stopifnot(
  length(x) == 4, identical(is.na(x), c(FALSE, FALSE, TRUE, FALSE)),
  identical(emt_stamp(x, 3), c("2026@346.534", "2027@000.000", NA, "1970@003.000")),
  identical(emt_unix_ns(x), c("1796906937600000000", "1799020800000000000", NA, "0")),
  identical(as.character(x[c(4, 1)]), c("1970@003.00000", "2026@346.53400")),
  identical(emt_stamp(c(x[1], x[4]), 0), c("2026@346", "1970@003")),
  identical(emt_stamp(rep(x[1], 2), 0), c("2026@346", "2026@346")),
  identical(x == x[1], c(TRUE, FALSE, NA, FALSE)),
  identical(x[1] < x[2], TRUE), identical(x[1] >= "2026@346.534", TRUE),
  identical(emt_stamp(sort(x), 0), c("1970@003", "2026@346", "2027@000")),
  identical(order(x), c(4L, 1L, 2L, 3L)),
  length(unique(c(x, x))) == 4,
  fails(x + 1)
)
df <- data.frame(id = 1:4, at = x)
stopifnot(inherits(df$at, "emt"), nrow(df[order(df$at), ]) == 4, identical(emt_day(df$at[2]), 0))
x[3] <- emt_from_fields(2026, 0)
stopifnot(identical(emt_stamp(x[3], 0), "2026@000"))

t <- emt_parse("2026@346.534")
stopifnot(
  identical(emt_stamp(emt_add_ns(t, 466 * 86400000000)), "2026@347.00000"),
  identical(emt_stamp(emt_add_ns(t, -535 * 86400000000), 3), "2026@345.999"),
  identical(emt_stamp(emt_add_ns(t, "-9223372036854775809"), 0), "1734@239"),
  identical(emt_stamp(emt_add_days(t, c(25, -346)), 3), c("2027@000.534", "2026@000.534")),
  identical(emt_diff_ns(emt_add_days(t, 1), t), "86400000000000"),
  identical(emt_diff_ns(t, emt_add_days(t, 1)), "-86400000000000"),
  identical(emt_diff_ns(emt_add_ns(t, -1), t), "-1"),
  identical(emt_diff_days(emt_add_days(t, -400), t), -400),
  identical(emt_diff_ns(emt_parse("999999999@363.999999999999999999"), emt_parse("-999999999@000")), "63113903968550399999999999"),
  identical(emt_stamp(emt_parse("999999999@363.999999999999999999"), 18), "999999999@363.999999999999988425"),
  fails(emt_add_days(emt_parse("999999999@363"), 1)),
  fails(emt_from_unix_ns(1e17)), # a double this large cannot be exact
  identical(emt_unix_ns(emt_from_unix_ns(2^53)), "9007199254740992"),
  identical(emt_unix_ns(emt_from_unix_ns(-1)), "-1"),
  identical(emt_ns_of_day(emt_from_unix_ns(-1)), NS - 1),
  fails(emt_from_unix_ns("1.5")), fails(emt_from_unix_ns("+5")), fails(emt_from_unix_ns("-0")),
  fails(emt_stamp(t, 19)), fails(emt_time(t, 2)), fails(emt_clock(t, 0)), fails(emt_stamp(t, c(1, 2))),
  fails(emt_parse("1000000000@000")), fails(emt_parse("mjd400000000000")),
  identical(emt_stamp(emt_plus_years(emt_parse("2026@368"), 1), 0), "2027@363"),
  fails(emt_plus_years(emt_parse("2026@368"), 1, overflow = "error")),
  sum(emt_is_long_year(2000:2399)) == 71
)

# 1 January 2027 is in week-year 2026; conversions go through the instant.
ny <- as_emt(as.POSIXct("2027-01-01 00:00:00", tz = "UTC"))
stopifnot(
  identical(emt_date(ny), "2026@368"), emt_week_year(ny) == 2026, emt_leap_week(ny), emt_quarter(ny) == 4,
  identical(emt_date(as_emt(as.Date("2027-01-01"))), "2026@368"),
  identical(format(as.POSIXct(t), "%Y-%m-%d %H:%M"), "2026-12-10 12:48"),
  abs(as.numeric(as.POSIXct(t)) - 1796906937.6) < 1e-6, # the nearest double to the instant
  identical(as_emt(as.POSIXct("2026-12-10 21:48:57.6", tz = "Asia/Tokyo")) == t, TRUE),
  identical(as_emt(as.POSIXlt("2026-12-10 12:48:57.6", tz = "UTC")) == t, TRUE),
  identical(as.Date(t), as.Date("2026-12-10")),
  emt_now() > emt_add_days(t, -400)
)

# SPEC section 4: a stamp must not be classified as an e-mail address, URL or host.
stopifnot(
  all(emt_is_stamp(c("2026@346.534", "2026@046.534", "2026@100.5"))),
  !any(emt_is_stamp(c("user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364", "", "2026@346.534 ", NA))),
  identical(emt_url(emt_parse("2026@046.534"), 3), utils::URLencode("2026@046.534", reserved = TRUE)),
  !grepl("@", emt_url(t, 18), fixed = TRUE), !grepl("@", emt_restricted(t, 18), fixed = TRUE)
)

# Regressions from the 2026-12-10 pre-release review.
same_day <- emt_parse(c("2026@346.100", "2026@346.900", "2026@346.100"))
close <- emt_add_ns(emt_parse("2026@346.534"), c(0, 1)) # 1 ns apart: identical 5-digit stamps
stopifnot(
  identical(duplicated(same_day), c(FALSE, FALSE, TRUE)),
  identical(duplicated(close), c(FALSE, FALSE)),
  anyDuplicated(close) == 0L, anyDuplicated(same_day) == 3L,
  identical(match(close[2], close), 2L), identical(close %in% close[1], c(TRUE, FALSE)),
  length(unique(close)) == 2L
)
mm <- emt_parse(c("2026@346.900", NA, "2026@346.100", "2027@000"))
stopifnot(
  inherits(min(mm, na.rm = TRUE), "emt"), identical(emt_stamp(min(mm, na.rm = TRUE), 3), "2026@346.100"),
  identical(emt_stamp(max(mm, na.rm = TRUE), 3), "2027@000.000"),
  identical(emt_stamp(range(mm, na.rm = TRUE), 3), c("2026@346.100", "2027@000.000")),
  identical(emt_stamp(min(mm[1], mm[3]), 3), "2026@346.100"),
  is.na(min(mm)), length(range(mm)) == 2L, all(is.na(range(mm))),
  fails(sum(mm)), fails(prod(mm)),
  identical(unname(unclass(summary(mm))), c("2026@346.10000", "2027@000.00000", "1"))
)
stopifnot(
  fails(emt_from_fields("2026", "x")), fails(emt_from_fields(2026, "1")), fails(emt_stamp(t, "3")),
  length(emt_from_fields(numeric(0), 1:3)) == 0L, length(emt_from_unix_day(numeric(0))) == 0L,
  identical(is.na(c(t, NA)), c(FALSE, TRUE)), length(as_emt(c(NA, NA))) == 2L, fails(as_emt(TRUE)),
  inherits(as.list(x)[[1]], "emt"), length(as.list(x)) == length(x)
)
# Duration parsing refuses absurdly long integer parts at once, and errors never echo
# a huge input back.
huge <- paste0(strrep("1", 1e6), "d")
took <- system.time(r1 <- emt_parse_duration(huge, strict = FALSE))[["elapsed"]]
msg <- tryCatch(emt_parse_duration(huge), error = conditionMessage)
stopifnot(
  is.na(r1), took < 5, nchar(msg) < 200,
  is.na(emt_parse_duration(paste0(strrep("9", 31), "d"), strict = FALSE))
)
stopifnot(identical(emt_parse_duration("100000000000000000000000000000d"), "8640000000000000000000000000000000000000000"))

# Draft 6 behaviour beyond the vectors.
stopifnot(
  identical(emt_words(t), "the 11th Thursday of Q4 2026"),
  identical(emt_words(t, "display"), "Thursday \u00b7 week 50 \u00b7 Q4"),
  identical(emt_words(emt_parse("2026@367"), "display"), "Thursday \u00b7 leap week"),
  identical(emt_words(emt_parse(c("2026@094", NA)), "season"), c("the 1st Thursday of Spring 2026", NA)),
  identical(emt_words("2026@346.5", "week"), "Thursday of week 50, 2026"),
  identical(emt_words(emt_parse("-0001@000"), "day"), "-0001 day 000"),
  identical(emt_ordinal(c(1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112, 113)),
    c("1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th", "112th", "113th")),
  identical(emt_parse_words(c("2026 day 346", NA)) == emt_parse("2026@346"), c(TRUE, NA)),
  fails(emt_parse_words("the 1st Thursday of Q1 1000000000")),
  is.na(emt_parse_words("1000000000 day 000", strict = FALSE)),
  fails(emt_parse_words("the 13th Monday of 2026 ")),
  identical(emt_nth_weekday_of_quarter(2026, 1:4, 3, 1), c(14, 105, 196, 287)),
  identical(emt_nth_weekday_of_quarter(2026, 4, -1, 5), emt_nth_weekday_of_quarter(2026, 4, 13, 5)),
  fails(emt_nth_weekday_of_quarter(2026, 5, 1, 1)), fails(emt_nth_weekday_of_quarter(2026, 1, 0, 1)),
  fails(emt_nth_weekday_of_quarter(2026, 1, 14, 1)), fails(emt_nth_weekday_of_quarter(2026, 1, 1, 8)),
  fails(emt_nth_weekday_of_year(2025, 53, 1)), emt_nth_weekday_of_year(2026, 53, 1) == 364,
  emt_nth_weekday_of_year(2025, -1, 7) == 363, fails(emt_nth_weekday_of_year(2026, 0, 1)),
  identical(emt_stamp(emt_next_quarterly(emt_parse(c("2026@287", "2026@286.999", "2026@370.5")), 3, 1), 0),
    c("2027@014", "2026@287", "2027@014")),
  length(emt_next_quarterly(emt_parse(character(0)), 3, 1)) == 0L,
  identical(emt_iso_week(t), 50), identical(emt_iso_weekday(t), 4), identical(emt_quarter_number(t), 4),
  identical(emt_week_of_quarter(t), 11), identical(emt_weekday_name(t), "Thursday"),
  is.na(emt_quarter_number(emt_parse("2026@364"))), is.na(emt_week_of_quarter(emt_parse("2026@364"))),
  fails(emt_labels(2025, 364))
)

# Draft 7 behaviour beyond the vectors.
stopifnot(
  identical(emt_duration_words(30 * 60e9), "2 centi"),
  identical(emt_duration_words(30 * 60e9, style = "formal"), "2 centidays"),
  identical(emt_duration_words(3 * 3600e9), "1 deci"), identical(emt_duration_words(36 * 3600e9), "1 day"),
  identical(emt_duration_words(c(EMT_DAY, NA, -EMT_DAY), "d", precision = 1), c("1.0 days", NA, "-1.0 days")),
  identical(emt_duration_words("-86400000000000"), "-1 day"),
  identical(emt_parse_duration_words(c("2 centi", NA)), c("1728000000000", NA)),
  identical(emt_parse_duration_words("2 centi", as = "numeric"), 2 * EMT_CENTIDAY),
  fails(emt_parse_duration_words("1 days")), fails(emt_duration_words(1, "xd")),
  identical(emt_format_duration(30 * 60e9, "cd", 2), "2.08cd"),
  identical(emt_parse_duration(c("1dd", "2cd")), c("8640000000000", "1728000000000")),
  identical(emt_words(t, "moon"), "moon 13, day 11, 2026"),
  identical(emt_words(emt_parse("2026@094"), "moon"), "moon 4, day 11, 2026"),
  identical(emt_words(emt_parse("2026@367"), "moon"), "leap Thursday 2026"),
  identical(emt_moon(t), 13), identical(emt_day_of_moon(t), 11), is.na(emt_moon(emt_parse("2026@364"))),
  all(emt_weekday_name(emt_from_fields(2026, (0:12) * 28 + 12)) == "Saturday") # the 13th of every moon
)

# Properties on random instants: parse(format) lands in the interval, exactly from 14
# digits, and format(parse(s)) == s.
# The full property run takes over a minute; CRAN asks for short checks, so it runs
# 1000 instants unless NOT_CRAN is set (our own runs and CI set it).
set.seed(20261210)
n <- if (nzchar(Sys.getenv("NOT_CRAN"))) 20000 else 1000
cat("property tests on", n, "random instants\n")
lo <- emt_unix_day(emt_parse("-999999999@000"))
hi <- emt_unix_day(emt_parse("999999999@363"))
day <- c(20000 + floor(runif(n / 4) * 2000), -2600000 + floor(runif(n / 4) * 9200000), -40587 + floor(runif(n / 4) * 7) - 3, lo + floor(runif(n / 4) * (hi - lo)))
ns <- floor(runif(n) * NS)
ns[seq(1, n, by = 7)] <- 0
ns[seq(2, n, by = 7)] <- NS - 1
r <- emt_from_unix_day(day, ns)
stopifnot(all(emt_from_unix_ns(emt_unix_ns(r)) == r), all(emt_from_fields(emt_week_year(r), emt_day(r), emt_ns_of_day(r)) == r))
for (p in 0:18) {
  for (form in c("stamp", "restricted", "mjd")) {
    text <- format(r, precision = p, form = form)
    back <- emt_parse(text)
    diff <- as.numeric(emt_diff_ns(r, back))
    stopifnot(all(diff >= 0), all(diff * 10^p < NS), p < 14 || all(diff == 0), identical(format(back, precision = p, form = form), text))
  }
  if (p >= 3) {
    back <- emt_parse_time(emt_time(r, p))
    stopifnot(all(back <= ns), p < 14 || all(back == ns))
  }
}
cat("behaviour tests passed\n")
