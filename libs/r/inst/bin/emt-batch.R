#!/usr/bin/env Rscript
# Answers the batch protocol shared by every language's command-line tool: one
# tab-separated request per line on standard input, one answer per line ("ERR" for any
# error). Used by the cross-language check.
suppressPackageStartupMessages(library(earthmetrictime))

int <- function(s) {
  if (!grepl("^-?[0-9]+$", s)) stop("not an integer")
  s
}
INT64_MAX <- "9223372036854775807"
fits_int64 <- function(s) {
  mag <- sub("^-", "", s)
  nchar(mag) < 19 || (nchar(mag) == 19 && (mag <= INT64_MAX || s == "-9223372036854775808"))
}
request <- function(line) {
  p <- strsplit(line, "\t", fixed = TRUE)[[1]]
  if (endsWith(line, "\t")) p <- c(p, "")
  op <- p[1]
  if (op == "format" && length(p) == 4) {
    x <- emt_from_unix_ns(int(p[4]))
    prec <- as.numeric(int(p[3]))
    if (p[2] == "date") return(emt_date(x))
    return(format(x, precision = prec, form = match.arg(p[2], c("stamp", "restricted", "url", "short", "time", "clock", "mjd"))))
  }
  if (op == "parse" && length(p) == 2) return(emt_unix_ns(emt_parse(p[2])))
  if (op == "parseurl" && length(p) == 2) return(emt_unix_ns(emt_parse_url(p[2])))
  if (op == "time" && length(p) == 2) return(sprintf("%.0f", emt_parse_time(p[2])))
  if (op == "fields" && length(p) == 2) {
    f <- emt_fields(emt_from_unix_ns(int(p[2])))
    return(sprintf("%.0f %.0f %.0f %.0f %.0f %.0f %d %d %.0f", f$week_year, f$day, f$ns_of_day, f$weekday, f$week, f$quarter, f$leap_week, f$long_year, f$mjd_day))
  }
  if (op == "duration" && length(p) == 4) return(emt_format_duration(int(p[4]), match.arg(p[2], c("d", "md", "ud")), as.numeric(int(p[3]))))
  if (op == "parseduration" && length(p) == 2) {
    ns <- emt_parse_duration(p[2])
    if (!fits_int64(ns)) stop("beyond int64") # the shared protocol answers in int64 nanoseconds
    return(ns)
  }
  if (op == "spoken" && length(p) == 2) return(emt_spoken(as.numeric(int(p[2]))))
  if (op == "plusyears" && length(p) == 4) {
    return(emt_unix_ns(emt_plus_years(emt_from_unix_ns(int(p[2])), as.numeric(int(p[3])), overflow = match.arg(p[4], c("clamp", "error")))))
  }
  if (op == "yearinfo" && length(p) == 2) {
    y <- as.numeric(int(p[2]))
    return(sprintf("%.0f %.0f", emt_year_start(y), emt_year_length(y)))
  }
  if (op == "fromfields" && length(p) == 4) {
    return(emt_unix_ns(emt_from_fields(as.numeric(int(p[2])), as.numeric(int(p[3])), as.numeric(int(p[4])))))
  }
  stop("bad request")
}

con <- file("stdin", open = "r", encoding = "UTF-8")
lines <- readLines(con, warn = FALSE)
close(con)
out <- vapply(lines, function(line) tryCatch(request(line), error = function(e) "ERR"), "", USE.NAMES = FALSE)
writeLines(out, useBytes = TRUE)
