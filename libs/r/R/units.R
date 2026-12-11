# Units of duration and durations in words (SPEC section 3b, draft 7).

#' Units of duration
#'
#' The five named units of SPEC section 3b, as whole numbers of nanoseconds. Each is
#' exact as a double (all are far below 2^53), so they can be passed straight to
#' [emt_add_ns()] or [emt_format_duration()]. `emt_units()` lists them with their
#' symbols and exact decimal strings.
#'
#' | Constant | Symbol | Formal name | Everyday name | Nanoseconds | In old units |
#' |---|---|---|---|---|---|
#' | `EMT_DAY` | `d` | day | day | 86 400 000 000 000 | 24 h |
#' | `EMT_DECIDAY` | `dd` | deciday | deci | 8 640 000 000 000 | 2 h 24 min |
#' | `EMT_CENTIDAY` | `cd` | centiday | centi | 864 000 000 000 | 14 min 24 s |
#' | `EMT_MILLIDAY` | `md` | milliday | milli | 86 400 000 000 | 86.4 s |
#' | `EMT_MICRODAY` | `ud` | microday | micro | 86 400 000 | 0.0864 s |
#'
#' A clock reading is read digit by digit: `.534` is 5 deci, 3 centi, 4 milli.
#'
#' @return `emt_units()`: a data frame with columns `name`, `symbol` and `ns` (exact
#'   decimal strings).
#' @examples
#' EMT_CENTIDAY
#' emt_add_ns(emt_parse("2026@346.534"), 2 * EMT_CENTIDAY)
#' emt_units()
#' @name EMT_DAY
#' @export
EMT_DAY <- 86400000000000

#' @rdname EMT_DAY
#' @export
EMT_DECIDAY <- 8640000000000

#' @rdname EMT_DAY
#' @export
EMT_CENTIDAY <- 864000000000

#' @rdname EMT_DAY
#' @export
EMT_MILLIDAY <- 86400000000

#' @rdname EMT_DAY
#' @export
EMT_MICRODAY <- 86400000

#' @rdname EMT_DAY
#' @export
emt_units <- function() {
  data.frame(
    name = c("DAY", "DECIDAY", "CENTIDAY", "MILLIDAY", "MICRODAY"),
    symbol = c("d", "dd", "cd", "md", "ud"),
    ns = c("86400000000000", "8640000000000", "864000000000", "86400000000", "86400000"),
    stringsAsFactors = FALSE
  )
}

.DW_FORMAL <- list(
  d = c("day", "days"), dd = c("deciday", "decidays"), cd = c("centiday", "centidays"),
  md = c("milliday", "millidays"), ud = c("microday", "microdays")
)
.DW_SHORT <- list(
  d = c("day", "days"), dd = c("deci", "deci"), cd = c("centi", "centi"),
  md = c("milli", "milli"), ud = c("micro", "micro")
)
# word -> unit symbol and the number it needs: "one" (only 1/-1), "many" (never 1/-1), "any".
.DW_WORDS <- local({
  out <- list()
  for (sym in names(.DW_FORMAL)) {
    for (nm in list(.DW_FORMAL[[sym]], .DW_SHORT[[sym]])) {
      if (nm[1] == nm[2]) {
        out[[nm[1]]] <- c(sym, "any")
      } else {
        out[[nm[1]]] <- c(sym, "one")
        out[[nm[2]]] <- c(sym, "many")
      }
    }
  }
  out
})

#' Durations in words
#'
#' `emt_duration_words()` writes a duration as a number and a unit name: `"2 centi"`
#' (style `"short"`, the everyday form) or `"2 centidays"` (style `"formal"`). The
#' number is exactly what [emt_format_duration()] writes (truncated toward zero,
#' `precision` decimals); the name is singular only when that number is exactly `1`
#' or `-1` (`"1.0 days"`, `"0.5 days"`). Short names other than `day` have no plural.
#' Unit `"auto"` picks the largest unit of which the duration holds at least one
#' whole: 30 minutes is `"2 centi"`, 3 hours `"1 deci"`, 36 hours `"1 day"`.
#'
#' `emt_parse_duration_words()` reads both styles back strictly (lower case, one
#' space, singular only with 1 or -1, plural never with 1 or -1) and returns the
#' earliest nanosecond of the interval, as [emt_parse_duration()] does.
#'
#' @param ns Nanoseconds: character, whole numeric (up to 2^53) or `integer64`.
#' @param unit `"auto"` (default), `"d"`, `"dd"`, `"cd"`, `"md"` or `"ud"`.
#' @param style `"short"` (default) or `"formal"`.
#' @param precision Number of decimals, 0 (default) to 18.
#' @param x Character vector of durations in words.
#' @param strict If `TRUE` (default) an invalid string is an error; if `FALSE` it gives `NA`.
#' @param as Type of the result: `"character"` (default), `"numeric"` or `"integer64"`.
#' @return A character vector (or as requested by `as`).
#' @examples
#' emt_duration_words(30 * 60e9)                       # "2 centi"
#' emt_duration_words(30 * 60e9, style = "formal")     # "2 centidays"
#' emt_duration_words(EMT_DAY / 2, "d", precision = 1) # "0.5 days"
#' emt_parse_duration_words(c("2 centi", "1 deciday", "0.5 days"))
#' @export
emt_duration_words <- function(ns, unit = c("auto", "d", "dd", "cd", "md", "ud"),
                               style = c("short", "formal"), precision = 0) {
  unit <- match.arg(unit)
  style <- match.arg(style)
  precision <- .precision(precision, 0)
  if (inherits(ns, "integer64")) ns <- as.character(ns)
  if (is.numeric(ns) || is.logical(ns)) {
    ns <- .whole(ns, "ns")
    if (any(abs(ns) > 2^53, na.rm = TRUE)) stop("ns above 2^53 cannot be exact in a double; pass a character string", call. = FALSE)
    ns <- ifelse(is.na(ns), NA_character_, sprintf("%.0f", ns))
  }
  if (!is.character(ns)) stop("ns must be character, numeric or integer64", call. = FALSE)
  na <- is.na(ns)
  if (any(!.is_int_string(ns[!na]))) stop("ns must be decimal integers", call. = FALSE)
  units <- rep(unit, length(ns))
  if (unit == "auto") {
    d <- .divmod_day(sub("^-", "", ifelse(na, "0", ns)))
    units <- ifelse(d$q >= 1, "d", ifelse(d$r >= EMT_DECIDAY, "dd", ifelse(d$r >= EMT_CENTIDAY, "cd",
      ifelse(d$r >= EMT_MILLIDAY, "md", "ud")
    )))
  }
  table <- if (style == "short") .DW_SHORT else .DW_FORMAL
  out <- rep(NA_character_, length(ns))
  for (u in unique(units[!na])) {
    k <- which(units == u & !na)
    text <- emt_format_duration(ns[k], u, precision)
    num <- substr(text, 1, nchar(text) - nchar(u))
    one <- sub("^-", "", num) == "1"
    out[k] <- paste(num, ifelse(one, table[[u]][1], table[[u]][2]))
  }
  out
}

#' @rdname emt_duration_words
#' @export
emt_parse_duration_words <- function(x, strict = TRUE, as = c("character", "numeric", "integer64")) {
  as <- match.arg(as)
  x <- as.character(x)
  g <- .groups(x, "\\A(-?[0-9]+(?:\\.[0-9]{1,18})?) ([a-z]+)\\z", 2L)
  text <- rep(NA_character_, length(x))
  ok <- !is.na(g[, 1]) & g[, 2] %in% names(.DW_WORDS)
  for (k in which(ok)) {
    rule <- .DW_WORDS[[g[k, 2]]]
    one <- sub("^-", "", g[k, 1]) == "1"
    if ((rule[2] == "one" && !one) || (rule[2] == "many" && one)) next
    text[k] <- paste0(g[k, 1], rule[1])
  }
  out <- emt_parse_duration(text, strict = FALSE)
  .strict(is.na(out), x, strict, "an Earth Metric Time duration in words")
  if (as == "character") out else emt_parse_duration(text, as = as)
}
