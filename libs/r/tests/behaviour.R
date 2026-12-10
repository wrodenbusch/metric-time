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

# Properties on random instants: parse(format) lands in the interval, exactly from 14
# digits, and format(parse(s)) == s.
set.seed(20261210)
n <- 20000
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
