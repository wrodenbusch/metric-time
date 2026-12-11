-- SPDX-License-Identifier: MIT OR Apache-2.0
-- emt-sql 0.1.0 -- Earth Metric Time for MySQL 8.0 and MariaDB (tested on 11.4); implements
-- specification 1.0 draft 7. https://earthmetrictime.org  https://github.com/wrodenbusch/metric-time
--
-- Stored functions, installed into the current database. One script for both servers: it uses
-- only what they share (case-sensitive matching through `COLLATE utf8mb4_bin REGEXP`, no
-- REGEXP_LIKE, no capture-group replacement).
--
--   mysql --database=mydb < emt.sql        (or: mariadb --database=mydb < emt.sql)
--
-- MySQL has no schemas inside a database and no function overloading, so every function is
-- prefixed emt_ and takes all its arguments (precision included). All are DETERMINISTIC,
-- NO SQL, SQL SECURITY INVOKER (they keep working if the installing account is later dropped),
-- and use exact DECIMAL / BIGINT arithmetic only: no floating-point day counts.
--
-- The instant is `unix_ns`: integer nanoseconds since 1970-01-01T00:00:00Z as DECIMAL(40,0)
-- (a BIGINT argument converts implicitly; a fractional argument is ROUNDED by the conversion, so
-- pass integers). For the native types use emt_from_utc(DATETIME(6)), which reads the DATETIME
-- as UTC whatever the session time_zone is, and emt_to_utc(unix_ns). For a TIMESTAMP column use
-- emt_from_utc(CONVERT_TZ(ts, @@session.time_zone, '+00:00')), or simply
-- UNIX_TIMESTAMP(ts) * 1000000000 for whole seconds.
--
-- The year number is the ISO 8601 week-numbering year: emt_week_year, never a bare "year".
-- The fields day, week, weekday and quarter count from 0 (weekday 0 = Monday) for arithmetic;
-- the display labels of draft 6 count from 1 (emt_iso_week, emt_iso_weekday, emt_quarter_number,
-- emt_week_of_quarter). Week-years are limited to -999999999 .. 999999999.
-- MySQL's DIV and % truncate toward zero; emt_fdiv / emt_nfdiv are the floor forms.
--
-- Privileges: installing needs CREATE ROUTINE and ALTER ROUTINE on the database, and with binary
-- logging on, SUPER or log_bin_trust_function_creators=1. Calling needs EXECUTE.
--
-- Stored routines remember the sql_mode they were created under, so the script sets a known mode
-- for its own duration and restores the session's mode at the end.

SET @emt_saved_sql_mode = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

DELIMITER //

DROP FUNCTION IF EXISTS emt_fdiv //
CREATE FUNCTION emt_fdiv(a BIGINT, b BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE r BIGINT DEFAULT a % b;
    IF r < 0 THEN SET r = r + b; END IF;
    RETURN (a - r) DIV b;
END //

DROP FUNCTION IF EXISTS emt_fmod //
CREATE FUNCTION emt_fmod(a BIGINT, b BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN ((a % b) + b) % b //

-- floor(a / b) for big integers, b > 0; exact (the division performed is always exact)
DROP FUNCTION IF EXISTS emt_nfdiv //
CREATE FUNCTION emt_nfdiv(a DECIMAL(65,0), b DECIMAL(65,0)) RETURNS DECIMAL(65,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE r DECIMAL(65,0) DEFAULT MOD(a, b);
    IF r < 0 THEN SET r = r + b; END IF;
    RETURN (a - r) / b;
END //

DROP FUNCTION IF EXISTS emt_pow10 //
CREATE FUNCTION emt_pow10(p INT) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN CAST(CONCAT('1', REPEAT('0', p)) AS DECIMAL(40,0)) //

DROP FUNCTION IF EXISTS emt_check_precision //
CREATE FUNCTION emt_check_precision(p INT, min_p INT) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    IF p IS NULL THEN RETURN NULL; END IF;     -- a NULL precision gives NULL, like a NULL instant
    IF p < min_p OR p > 18 THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: precision out of range (at most 18 digits)';
    END IF;
    RETURN p;
END //

-- ---------- calendar ----------

DROP FUNCTION IF EXISTS emt_unix_day //
CREATE FUNCTION emt_unix_day(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_nfdiv(unix_ns, 86400000000000) //

DROP FUNCTION IF EXISTS emt_ns_of_day //
CREATE FUNCTION emt_ns_of_day(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN unix_ns - emt_nfdiv(unix_ns, 86400000000000) * 86400000000000 //

DROP FUNCTION IF EXISTS emt_civil_year //
CREATE FUNCTION emt_civil_year(unix_day BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE z BIGINT DEFAULT unix_day + 719468;
    DECLARE era BIGINT DEFAULT emt_fdiv(z, 146097);
    DECLARE doe BIGINT DEFAULT z - era * 146097;
    DECLARE yoe BIGINT DEFAULT (doe - doe DIV 1460 + doe DIV 36524 - doe DIV 146096) DIV 365;
    DECLARE doy BIGINT DEFAULT doe - (365 * yoe + yoe DIV 4 - yoe DIV 100);
    RETURN yoe + era * 400 + IF((5 * doy + 2) DIV 153 >= 10, 1, 0);
END //

-- Week-years are limited to -999999999 .. 999999999, as in the PostgreSQL and SQL Server scripts.
DROP FUNCTION IF EXISTS emt_check_year //
CREATE FUNCTION emt_check_year(week_year BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    IF week_year > 999999999 OR week_year < -999999999 THEN
        SIGNAL SQLSTATE '22008' SET MESSAGE_TEXT = 'emt: week_year out of range (at most nine digits)';
    END IF;
    RETURN week_year;
END //

-- Unix day of day 0 of a week-year, unchecked (internal; the year after the last valid one is needed).
DROP FUNCTION IF EXISTS emt_year_start_raw //
CREATE FUNCTION emt_year_start_raw(week_year BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE yy BIGINT DEFAULT week_year - 1;
    DECLARE era BIGINT DEFAULT emt_fdiv(yy, 400);
    DECLARE yoe BIGINT DEFAULT yy - era * 400;
    DECLARE jan4 BIGINT DEFAULT era * 146097 + yoe * 365 + yoe DIV 4 - yoe DIV 100 + 309 - 719468;
    RETURN jan4 - emt_fmod(jan4 + 3, 7);
END //

-- Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
DROP FUNCTION IF EXISTS emt_year_start //
CREATE FUNCTION emt_year_start(week_year BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_year_start_raw(emt_check_year(week_year)) //

DROP FUNCTION IF EXISTS emt_year_length //
CREATE FUNCTION emt_year_length(week_year BIGINT) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_year_start_raw(emt_check_year(week_year) + 1) - emt_year_start_raw(week_year) //

DROP FUNCTION IF EXISTS emt_is_long_year //
CREATE FUNCTION emt_is_long_year(week_year BIGINT) RETURNS BOOLEAN DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_year_length(week_year) = 371 //

DROP FUNCTION IF EXISTS emt_weekday //
CREATE FUNCTION emt_weekday(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_fmod(emt_unix_day(unix_ns) + 3, 7) //

DROP FUNCTION IF EXISTS emt_week_year //
CREATE FUNCTION emt_week_year(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d BIGINT DEFAULT emt_unix_day(unix_ns);
    RETURN emt_civil_year(d - emt_fmod(d + 3, 7) + 3);    -- the year of this week's Thursday
END //

DROP FUNCTION IF EXISTS emt_day //
CREATE FUNCTION emt_day(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d BIGINT DEFAULT emt_unix_day(unix_ns);
    RETURN d - emt_year_start(emt_civil_year(d - emt_fmod(d + 3, 7) + 3));
END //

DROP FUNCTION IF EXISTS emt_week //
CREATE FUNCTION emt_week(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_day(unix_ns) DIV 7 //

DROP FUNCTION IF EXISTS emt_quarter //
CREATE FUNCTION emt_quarter(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_day(unix_ns) DIV 91 //

DROP FUNCTION IF EXISTS emt_leap_week //
CREATE FUNCTION emt_leap_week(unix_ns DECIMAL(40,0)) RETURNS BOOLEAN DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_day(unix_ns) >= 364 //

DROP FUNCTION IF EXISTS emt_long_year //
CREATE FUNCTION emt_long_year(unix_ns DECIMAL(40,0)) RETURNS BOOLEAN DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_year_length(emt_week_year(unix_ns)) = 371 //

DROP FUNCTION IF EXISTS emt_mjd_day //
CREATE FUNCTION emt_mjd_day(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_unix_day(unix_ns) + 40587 //

DROP FUNCTION IF EXISTS emt_make //
CREATE FUNCTION emt_make(week_year BIGINT, day INT, ns_of_day BIGINT) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    IF day < 0 OR day >= emt_year_length(week_year) THEN
        SIGNAL SQLSTATE '22008' SET MESSAGE_TEXT = 'emt: that day does not exist in that week-year';
    END IF;
    IF ns_of_day < 0 OR ns_of_day >= 86400000000000 THEN
        SIGNAL SQLSTATE '22008' SET MESSAGE_TEXT = 'emt: time of day out of range';
    END IF;
    RETURN CAST(emt_year_start(week_year) + day AS DECIMAL(40,0)) * 86400000000000 + ns_of_day;
END //

-- Same day number n week-years on. A leap-week day (364-370) landing in a short year clamps
-- to day 363, or raises when strict_mode is true.
DROP FUNCTION IF EXISTS emt_plus_years //
CREATE FUNCTION emt_plus_years(unix_ns DECIMAL(40,0), n INT, strict_mode BOOLEAN) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE y BIGINT DEFAULT emt_week_year(unix_ns) + n;
    DECLARE d INT DEFAULT emt_day(unix_ns);
    IF d >= emt_year_length(y) THEN
        IF strict_mode THEN
            SIGNAL SQLSTATE '22008' SET MESSAGE_TEXT = 'emt: that day does not exist in the target week-year';
        END IF;
        SET d = 363;
    END IF;
    RETURN CAST(emt_year_start(y) + d AS DECIMAL(40,0)) * 86400000000000 + emt_ns_of_day(unix_ns);
END //

-- ---------- formatting (fractions are TRUNCATED, never rounded) ----------

DROP FUNCTION IF EXISTS emt_frac_digits //
CREATE FUNCTION emt_frac_digits(ns_of_day BIGINT, p INT) RETURNS VARCHAR(32) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN IF(p = 0, '', LPAD(CAST(emt_nfdiv(CAST(ns_of_day AS DECIMAL(65,0)) * emt_pow10(p), 86400000000000) AS CHAR), p, '0')) //

DROP FUNCTION IF EXISTS emt_fmt_year //
CREATE FUNCTION emt_fmt_year(y BIGINT) RETURNS VARCHAR(32) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN CONCAT(IF(y < 0, '-', ''), LPAD(CAST(ABS(y) AS CHAR), GREATEST(4, CHAR_LENGTH(CAST(ABS(y) AS CHAR))), '0')) //

DROP FUNCTION IF EXISTS emt_stamp_sep //
CREATE FUNCTION emt_stamp_sep(unix_ns DECIMAL(40,0), p INT, sep VARCHAR(8)) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    IF p IS NULL THEN RETURN NULL; END IF;
    RETURN CONCAT(emt_fmt_year(emt_week_year(unix_ns)), sep, LPAD(emt_day(unix_ns), 3, '0'),
                  IF(p > 0, CONCAT('.', emt_frac_digits(emt_ns_of_day(unix_ns), p)), ''));
END //

-- '2026@346.53412'; precision 0 gives the date alone
DROP FUNCTION IF EXISTS emt_stamp //
CREATE FUNCTION emt_stamp(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_stamp_sep(unix_ns, p, '@') //

DROP FUNCTION IF EXISTS emt_date //
CREATE FUNCTION emt_date(unix_ns DECIMAL(40,0)) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_stamp_sep(unix_ns, 0, '@') //

-- '2026emt346.53412': the one fallback where '@' is not allowed
DROP FUNCTION IF EXISTS emt_restricted //
CREATE FUNCTION emt_restricted(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_stamp_sep(unix_ns, p, 'emt') //

-- '2026%40346.53412': inside a URL path or query
DROP FUNCTION IF EXISTS emt_url //
CREATE FUNCTION emt_url(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_stamp_sep(unix_ns, p, '%40') //

-- '@346.534': DISPLAY ONLY. Never store it; it cannot be parsed.
DROP FUNCTION IF EXISTS emt_short //
CREATE FUNCTION emt_short(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    IF p IS NULL THEN RETURN NULL; END IF;
    RETURN CONCAT('@', LPAD(emt_day(unix_ns), 3, '0'), IF(p > 0, CONCAT('.', emt_frac_digits(emt_ns_of_day(unix_ns), p)), ''));
END //

-- '534emt' / '534.12emt' (precision >= 3)
DROP FUNCTION IF EXISTS emt_time //
CREATE FUNCTION emt_time(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 3);
    DECLARE d VARCHAR(32) DEFAULT emt_frac_digits(emt_ns_of_day(unix_ns), p);
    RETURN CONCAT(SUBSTRING(d, 1, 3), IF(p > 3, CONCAT('.', SUBSTRING(d, 4)), ''), 'emt');
END //

-- '.534': clock faces only
DROP FUNCTION IF EXISTS emt_clock //
CREATE FUNCTION emt_clock(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN CONCAT('.', emt_frac_digits(emt_ns_of_day(unix_ns), emt_check_precision(p, 1))) //

-- 'mjd61384.53412': the true Modified Julian Date, truncated toward minus infinity
DROP FUNCTION IF EXISTS emt_mjd //
CREATE FUNCTION emt_mjd(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(80) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    DECLARE pw DECIMAL(40,0) DEFAULT emt_pow10(p);
    DECLARE units DECIMAL(65,0) DEFAULT emt_nfdiv((CAST(unix_ns AS DECIMAL(65,0)) + 3506716800000000000) * pw, 86400000000000);
    DECLARE a DECIMAL(65,0) DEFAULT ABS(units);
    DECLARE frac DECIMAL(65,0) DEFAULT MOD(a, pw);
    RETURN CONCAT('mjd', IF(units < 0, '-', ''), CAST((a - frac) / pw AS DECIMAL(65,0)),
                  IF(p > 0, CONCAT('.', LPAD(CAST(frac AS CHAR), p, '0')), ''));
END //

-- Decimal days ('0.062d'), decidays ('dd'), centidays ('2.000cd'), millidays ('62.5md') or microdays ('ud');
-- truncated toward zero.
DROP FUNCTION IF EXISTS emt_duration //
CREATE FUNCTION emt_duration(ns DECIMAL(40,0), unit VARCHAR(8) CHARACTER SET utf8mb4, p INT) RETURNS VARCHAR(80) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    DECLARE scale DECIMAL(10,0) DEFAULT CASE CAST(unit AS BINARY) WHEN 'd' THEN 1 WHEN 'dd' THEN 10 WHEN 'cd' THEN 100 WHEN 'md' THEN 1000 WHEN 'ud' THEN 1000000
                                             WHEN CAST(_utf8mb4 0xC2B564 AS BINARY) THEN 1000000 END;
    DECLARE pw DECIMAL(40,0) DEFAULT emt_pow10(p);
    DECLARE units DECIMAL(65,0);
    DECLARE frac DECIMAL(65,0);
    IF scale IS NULL THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: unknown duration unit (use d, dd, cd, md or ud)';
    END IF;
    SET units = emt_nfdiv(CAST(ABS(ns) AS DECIMAL(65,0)) * scale * pw, 86400000000000);
    SET frac = MOD(units, pw);
    RETURN CONCAT(IF(ns < 0 AND units <> 0, '-', ''), CAST((units - frac) / pw AS DECIMAL(65,0)),
                  IF(p > 0, CONCAT('.', LPAD(CAST(frac AS CHAR), p, '0')), ''),
                  IF(scale = 1000000, 'ud', CAST(unit AS CHAR CHARACTER SET ascii)));
END //

-- ---------- parsing (strict) ----------

-- Case-sensitive match with ASCII digit classes, portable across MySQL (ICU) and MariaDB (PCRE).
-- The pattern is anchored at the end of the string with \z (appended here, not $: $ also matches
-- before a final line terminator). No pattern in this file contains a backslash: the one \z is
-- built from CHAR(92), and a literal point is written [.], so that the functions behave the same
-- whatever sql_mode (NO_BACKSLASH_ESCAPES included) they were created under.
DROP FUNCTION IF EXISTS emt_match //
CREATE FUNCTION emt_match(s VARCHAR(1024) CHARACTER SET utf8mb4, pat VARCHAR(255) CHARACTER SET utf8mb4) RETURNS BOOLEAN DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN s COLLATE utf8mb4_bin REGEXP CONCAT(pat, CHAR(92 USING utf8mb4), 'z') COLLATE utf8mb4_bin //

-- The earliest whole unit inside the interval [units/scale, (units+1)/scale) days, where a day
-- holds per_day units (86400000000000 for nanoseconds, 86400000000 for microseconds); if the
-- interval is narrower than one unit and contains none, the floor of its start (SPEC section 3).
DROP FUNCTION IF EXISTS emt_earliest //
CREATE FUNCTION emt_earliest(units DECIMAL(65,0), scale DECIMAL(40,0), per_day DECIMAL(20,0)) RETURNS DECIMAL(65,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE c DECIMAL(65,0) DEFAULT -emt_nfdiv(-units * per_day, scale);    -- ceiling of the interval start
    IF c * scale < (units + 1) * per_day THEN RETURN c; END IF;
    RETURN emt_nfdiv(units * per_day, scale);
END //

DROP FUNCTION IF EXISTS emt_frac_to_ns //
DROP FUNCTION IF EXISTS emt_frac_to_units //
CREATE FUNCTION emt_frac_to_units(digits VARCHAR(32), per_day DECIMAL(20,0)) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN IF(digits IS NULL OR digits = '', 0,
              emt_earliest(CAST(digits AS DECIMAL(65,0)), emt_pow10(CHAR_LENGTH(digits)), per_day)) //

-- The parser proper, at a chosen resolution (per_day units in a day): units since the Unix
-- epoch, or NULL when the string is not valid.
DROP FUNCTION IF EXISTS emt_try_parse_res //
CREATE FUNCTION emt_try_parse_res(s VARCHAR(1024) CHARACTER SET utf8mb4, per_day DECIMAL(20,0)) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE body VARCHAR(1024) CHARACTER SET utf8mb4;
    DECLARE rest VARCHAR(1024) CHARACTER SET utf8mb4;
    DECLARE neg BOOLEAN;
    DECLARE n VARCHAR(1024);
    DECLARE f VARCHAR(32);
    DECLARE y BIGINT;
    DECLARE dd INT;
    DECLARE units DECIMAL(65,0);
    IF s IS NULL THEN RETURN NULL; END IF;
    -- The regular expression validates the whole string; the pieces are then cut out by position.
    IF emt_match(s, '^-?[0-9]{4,}(@|emt)[0-9]{3}([.][0-9]{1,18})?') THEN
        SET neg  = LEFT(s, 1) = '-';
        SET body = IF(neg, SUBSTRING(s, 2), s);
        IF LOCATE('@', body) > 0 THEN
            SET n = SUBSTRING_INDEX(body, '@', 1), rest = SUBSTRING(body, LOCATE('@', body) + 1);
        ELSE
            SET n = SUBSTRING_INDEX(body, 'emt', 1), rest = SUBSTRING(body, LOCATE('emt', body) + 3);
        END IF;
        SET dd = CAST(LEFT(rest, 3) AS SIGNED), f = SUBSTRING(rest, 5);
        IF (CHAR_LENGTH(n) > 4 AND LEFT(n, 1) = '0') OR CHAR_LENGTH(n) > 9 THEN RETURN NULL; END IF;
        SET y = CAST(n AS SIGNED);
        IF neg THEN
            IF y = 0 THEN RETURN NULL; END IF;       -- no negative zero
            SET y = -y;
        END IF;
        IF dd >= emt_year_length(y) THEN RETURN NULL; END IF;   -- the day must exist
        RETURN CAST(emt_year_start(y) + dd AS DECIMAL(40,0)) * per_day + emt_frac_to_units(f, per_day);
    END IF;
    IF emt_match(s, '^(mjd|MJD ?)-?[0-9]+([.][0-9]{1,18})?') THEN
        SET body = SUBSTRING(s, IF(SUBSTRING(s, 4, 1) = ' ', 5, 4));
        SET neg  = LEFT(body, 1) = '-';
        SET body = IF(neg, SUBSTRING(body, 2), body);
        SET n = SUBSTRING_INDEX(body, '.', 1);
        SET f = IF(LOCATE('.', body) > 0, SUBSTRING(body, LOCATE('.', body) + 1), '');
        IF (CHAR_LENGTH(n) > 1 AND LEFT(n, 1) = '0') OR CHAR_LENGTH(n) > 12 THEN RETURN NULL; END IF;
        SET units = CAST(CONCAT(n, f) AS DECIMAL(65,0));
        IF neg THEN
            IF units = 0 THEN RETURN NULL; END IF;   -- no negative zero
            SET units = -units;
        END IF;
        RETURN emt_earliest(units, emt_pow10(CHAR_LENGTH(f)), per_day) - 40587 * per_day;
    END IF;
    RETURN NULL;
END //

-- NULL instead of an error when the string is not valid.
DROP FUNCTION IF EXISTS emt_try_parse //
CREATE FUNCTION emt_try_parse(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_try_parse_res(s, 86400000000000) //

-- Stamp ('2026@346.534'), restricted form ('2026emt346.534') or day count ('mjd61384.534',
-- 'MJD 61384.534') -> unix_ns: the EARLIEST nanosecond inside the interval the string names
-- (the floor of its start if the interval holds no whole nanosecond). Raises otherwise.
DROP FUNCTION IF EXISTS emt_parse //
CREATE FUNCTION emt_parse(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE r DECIMAL(40,0) DEFAULT emt_try_parse(s);
    IF s IS NOT NULL AND r IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not a valid Earth Metric Time string';
    END IF;
    RETURN r;
END //

-- As emt_parse, also accepting the '%40' spelling used inside URLs (first occurrence only).
DROP FUNCTION IF EXISTS emt_parse_url //
CREATE FUNCTION emt_parse_url(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_parse(IF(LOCATE('%40', s) > 0, INSERT(s, LOCATE('%40', s), 3, '@'), s)) //

DROP FUNCTION IF EXISTS emt_is_valid //
CREATE FUNCTION emt_is_valid(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BOOLEAN DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_try_parse(s) IS NOT NULL //

-- True when the whole string has the SHAPE of a stamp (SPEC section 4: keep stamps away from
-- e-mail / user@host handling).
DROP FUNCTION IF EXISTS emt_is_stamp //
CREATE FUNCTION emt_is_stamp(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BOOLEAN DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_match(s, '^-?[0-9]{4,}@[0-9]{3}([.][0-9]{1,18})?') //

-- '534emt', '534.12emt', '534 EMT' -> nanoseconds of day
DROP FUNCTION IF EXISTS emt_parse_time //
CREATE FUNCTION emt_parse_time(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    IF s IS NULL THEN RETURN NULL; END IF;
    IF NOT emt_match(s, '^[0-9]{3}([.][0-9]{1,15})?(emt| EMT)') THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not an Earth Metric Time time of day';
    END IF;
    -- the three milliday digits, then any further digits, without the point and the suffix
    RETURN emt_frac_to_units(REPLACE(LEFT(s, CHAR_LENGTH(s) - IF(SUBSTRING(s, CHAR_LENGTH(s) - 3, 1) = ' ', 4, 3)), '.', ''), 86400000000000);
END //

-- '0.0625d', '2cd', '1dd', '62.5md', '10ud', '-1.5d' -> signed nanoseconds. Strict. The same rule as for instants on the
-- magnitude (smallest magnitude inside the written interval, else truncated toward zero), then the sign.
DROP FUNCTION IF EXISTS emt_parse_duration //
CREATE FUNCTION emt_parse_duration(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE body VARCHAR(1024) CHARACTER SET utf8mb4;
    DECLARE n VARCHAR(1024);
    DECLARE f VARCHAR(32);
    DECLARE shift INT;
    DECLARE ns DECIMAL(65,0);
    IF s IS NULL THEN RETURN NULL; END IF;
    IF NOT emt_match(s, CONCAT('^-?[0-9]+([.][0-9]{1,18})?(d|dd|cd|md|ud|', _utf8mb4 0xC2B5, 'd)')) THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not an Earth Metric Time duration';
    END IF;
    -- the unit is 'd' alone when a digit precedes it; otherwise two characters: dd, cd, md or a micro unit
    SET body  = IF(LEFT(s, 1) = '-', SUBSTRING(s, 2), s);
    SET shift = CASE WHEN emt_match(body, '[0-9]d') THEN 0 WHEN emt_match(body, 'dd') THEN 1 WHEN emt_match(body, 'cd') THEN 2
                     WHEN emt_match(body, 'md') THEN 3 ELSE 6 END;
    SET body  = LEFT(body, CHAR_LENGTH(body) - IF(shift = 0, 1, 2));
    SET n = SUBSTRING_INDEX(body, '.', 1);
    SET f = IF(LOCATE('.', body) > 0, SUBSTRING(body, LOCATE('.', body) + 1), '');
    IF CHAR_LENGTH(n) > 1 AND LEFT(n, 1) = '0' THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: non-canonical duration';
    END IF;
    IF CHAR_LENGTH(n) > 30 THEN
        SIGNAL SQLSTATE '22008' SET MESSAGE_TEXT = 'emt: duration out of range';
    END IF;
    SET ns = emt_earliest(CAST(CONCAT(n, f) AS DECIMAL(65,0)), emt_pow10(CHAR_LENGTH(f) + shift), 86400000000000);
    RETURN IF(LEFT(s, 1) = '-', -ns, ns);
END //

-- English spoken form of a three-digit time: 534 -> 'five thirty-four E M T' (millidays 0-999).
DROP FUNCTION IF EXISTS emt_spoken //
CREATE FUNCTION emt_spoken(millidays INT) RETURNS VARCHAR(40) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE h INT;
    DECLARE r INT;
    IF millidays IS NULL THEN RETURN NULL; END IF;
    IF millidays < 0 OR millidays > 999 THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: millidays out of range';
    END IF;
    SET h = millidays DIV 100, r = millidays % 100;
    RETURN CONCAT(
        ELT(h + 1, 'zero','one','two','three','four','five','six','seven','eight','nine'), ' ',
        CASE WHEN r = 0 THEN 'hundred'
             WHEN r < 10 THEN CONCAT('oh ', ELT(r, 'one','two','three','four','five','six','seven','eight','nine'))
             WHEN r < 20 THEN ELT(r - 9, 'ten','eleven','twelve','thirteen','fourteen','fifteen','sixteen','seventeen','eighteen','nineteen')
             ELSE CONCAT(ELT(r DIV 10 - 1, 'twenty','thirty','forty','fifty','sixty','seventy','eighty','ninety'),
                         IF(r % 10 > 0, CONCAT('-', ELT(r % 10, 'one','two','three','four','five','six','seven','eight','nine')), ''))
        END, ' E M T');
END //

-- ---------- weeks, quarters and dates in words (SPEC section 3a, draft 6) ----------
-- Display labels count from 1; the 0-based fields above stay for arithmetic. The leap week
-- (days 364-370) has no quarter number and no week of the quarter: those give NULL there.

-- ISO 8601 week number, 1-53
DROP FUNCTION IF EXISTS emt_iso_week //
CREATE FUNCTION emt_iso_week(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_day(unix_ns) DIV 7 + 1 //

-- 1 = Monday ... 7 = Sunday
DROP FUNCTION IF EXISTS emt_iso_weekday //
CREATE FUNCTION emt_iso_weekday(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN emt_weekday(unix_ns) + 1 //

-- 1-4, NULL in the leap week
DROP FUNCTION IF EXISTS emt_quarter_number //
CREATE FUNCTION emt_quarter_number(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d INT DEFAULT emt_day(unix_ns);
    RETURN IF(d >= 364, NULL, d DIV 91 + 1);
END //

-- 1-13, NULL in the leap week
DROP FUNCTION IF EXISTS emt_week_of_quarter //
CREATE FUNCTION emt_week_of_quarter(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d INT DEFAULT emt_day(unix_ns);
    RETURN IF(d >= 364, NULL, (d % 91) DIV 7 + 1);
END //

-- draft 7: four-week moons. Moon 1-13 and day of the moon 1-28; NULL in the leap week.
DROP FUNCTION IF EXISTS emt_moon //
CREATE FUNCTION emt_moon(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d INT DEFAULT emt_day(unix_ns);
    RETURN IF(d >= 364, NULL, d DIV 28 + 1);
END //

DROP FUNCTION IF EXISTS emt_day_of_moon //
CREATE FUNCTION emt_day_of_moon(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d INT DEFAULT emt_day(unix_ns);
    RETURN IF(d >= 364, NULL, d % 28 + 1);
END //

DROP FUNCTION IF EXISTS emt_weekday_name //
CREATE FUNCTION emt_weekday_name(unix_ns DECIMAL(40,0)) RETURNS VARCHAR(9) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN ELT(emt_weekday(unix_ns) + 1, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday') //

-- 1 -> '1st', 2 -> '2nd', 11 -> '11th', 23 -> '23rd'
DROP FUNCTION IF EXISTS emt_ordinal //
CREATE FUNCTION emt_ordinal(n BIGINT) RETURNS VARCHAR(32) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN CONCAT(n, CASE WHEN emt_fmod(n, 100) BETWEEN 10 AND 20 THEN 'th'
                          WHEN emt_fmod(n, 10) = 1 THEN 'st' WHEN emt_fmod(n, 10) = 2 THEN 'nd'
                          WHEN emt_fmod(n, 10) = 3 THEN 'rd' ELSE 'th' END) //

-- English written-out form of the day an instant falls on. style (exact, lower case):
--   'day'      2026 day 346
--   'quarter'  the 11th Thursday of Q4 2026      (leap week: leap Thursday 2026)
--   'season'   the 11th Thursday of Fall 2026    (leap week: leap Thursday 2026)
--   'year'     the 50th Thursday of 2026
--   'week'     Thursday of week 50, 2026
--   'display'  Thursday · week 50 · Q4           (leap week: Thursday · leap week)
--   'moon'     moon 13, day 11, 2026             (leap week: leap Thursday 2026)
DROP FUNCTION IF EXISTS emt_words //
CREATE FUNCTION emt_words(unix_ns DECIMAL(40,0), style VARCHAR(16) CHARACTER SET utf8mb4) RETURNS VARCHAR(128) CHARACTER SET utf8mb4 DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d INT;
    DECLARE y VARCHAR(32) CHARACTER SET ascii;
    DECLARE wd VARCHAR(9) CHARACTER SET ascii;
    DECLARE st VARBINARY(16) DEFAULT CAST(style AS BINARY);
    DECLARE dot VARCHAR(3) CHARACTER SET utf8mb4 DEFAULT CONCAT(' ', _utf8mb4 0xC2B7, ' ');
    IF unix_ns IS NULL OR style IS NULL THEN RETURN NULL; END IF;
    IF st NOT IN ('day', 'quarter', 'season', 'year', 'week', 'display', 'moon') THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: unknown style (use day, quarter, season, year, week, display or moon)';
    END IF;
    SET d = emt_day(unix_ns), y = emt_fmt_year(emt_week_year(unix_ns)), wd = emt_weekday_name(unix_ns);
    IF st = 'day' THEN RETURN CONCAT(y, ' day ', LPAD(d, 3, '0')); END IF;
    IF st = 'display' THEN
        RETURN IF(d >= 364, CONCAT(wd, dot, 'leap week'), CONCAT(wd, dot, 'week ', d DIV 7 + 1, dot, 'Q', d DIV 91 + 1));
    END IF;
    IF d >= 364 AND st IN ('quarter', 'season', 'moon') THEN RETURN CONCAT('leap ', wd, ' ', y); END IF;
    IF st = 'quarter' THEN RETURN CONCAT('the ', emt_ordinal((d % 91) DIV 7 + 1), ' ', wd, ' of Q', d DIV 91 + 1, ' ', y); END IF;
    IF st = 'season' THEN
        RETURN CONCAT('the ', emt_ordinal((d % 91) DIV 7 + 1), ' ', wd, ' of ',
                      ELT(d DIV 91 + 1, 'Winter', 'Spring', 'Summer', 'Fall'), ' ', y);
    END IF;
    IF st = 'year' THEN RETURN CONCAT('the ', emt_ordinal(d DIV 7 + 1), ' ', wd, ' of ', y); END IF;
    IF st = 'moon' THEN RETURN CONCAT('moon ', d DIV 28 + 1, ', day ', d % 28 + 1, ', ', y); END IF;
    RETURN CONCAT(wd, ' of week ', d DIV 7 + 1, ', ', y);
END //

-- The k-th space-separated token of a string (internal)
DROP FUNCTION IF EXISTS emt_token //
CREATE FUNCTION emt_token(s VARCHAR(1024) CHARACTER SET utf8mb4, k INT) RETURNS VARCHAR(1024) CHARACTER SET utf8mb4 DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN SUBSTRING_INDEX(SUBSTRING_INDEX(s, ' ', k), ' ', -1) //

-- A week-year written in words -> its number, or NULL if not canonical (no -0000, no leading
-- zero beyond four digits) or beyond nine digits (internal)
DROP FUNCTION IF EXISTS emt_words_year //
CREATE FUNCTION emt_words_year(t VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BIGINT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE neg BOOLEAN DEFAULT LEFT(t, 1) = '-';
    DECLARE n VARCHAR(1024) DEFAULT IF(LEFT(t, 1) = '-', SUBSTRING(t, 2), t);
    IF (CHAR_LENGTH(n) > 4 AND LEFT(n, 1) = '0') OR CHAR_LENGTH(n) > 9 THEN RETURN NULL; END IF;
    IF neg AND CAST(n AS SIGNED) = 0 THEN RETURN NULL; END IF;
    RETURN IF(neg, -CAST(n AS SIGNED), CAST(n AS SIGNED));
END //

-- Strict reading of exactly the forms emt_words writes ('Autumn' accepted as well as 'Fall'):
-- unix_ns of 00:00 UTC of the day named, or NULL when the string is not one of those forms.
DROP FUNCTION IF EXISTS emt_try_parse_words //
CREATE FUNCTION emt_try_parse_words(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE wds VARCHAR(80) DEFAULT '(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)';
    DECLARE ord VARCHAR(40) DEFAULT '[1-9][0-9]?(st|nd|rd|th)';
    DECLARE yr  VARCHAR(20) DEFAULT '-?[0-9]{4,}';
    DECLARE y BIGINT;
    DECLARE d INT;
    DECLARE n INT;
    DECLARE q INT;
    DECLARE o VARCHAR(1024) CHARACTER SET utf8mb4;
    IF s IS NULL THEN RETURN NULL; END IF;
    IF emt_match(s, CONCAT('^', yr, ' day [0-9]{3}')) THEN
        SET y = emt_words_year(emt_token(s, 1)), d = CAST(emt_token(s, 3) AS SIGNED);
    ELSEIF emt_match(s, CONCAT('^leap ', wds, ' ', yr)) THEN
        SET y = emt_words_year(emt_token(s, 3)), d = 363 + FIELD(emt_token(s, 2), 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday');
    ELSEIF emt_match(s, CONCAT('^moon [1-9][0-9]?, day [1-9][0-9]?, ', yr)) THEN   -- draft 7: 'moon 13, day 11, 2026'
        SET n = CAST(TRIM(TRAILING ',' FROM emt_token(s, 2)) AS SIGNED), q = CAST(TRIM(TRAILING ',' FROM emt_token(s, 4)) AS SIGNED);
        IF n > 13 OR q > 28 THEN RETURN NULL; END IF;              -- 13 moons of 28 days
        SET y = emt_words_year(emt_token(s, 5)), d = (n - 1) * 28 + q - 1;
    ELSEIF emt_match(s, CONCAT('^', wds, ' of week [1-9][0-9]?, ', yr)) THEN
        SET y = emt_words_year(emt_token(s, 5)),
            d = (CAST(TRIM(TRAILING ',' FROM emt_token(s, 4)) AS SIGNED) - 1) * 7
                + FIELD(emt_token(s, 1), 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday') - 1;
    ELSEIF emt_match(s, CONCAT('^the ', ord, ' ', wds, ' of ((Q[1-4]|Winter|Spring|Summer|Fall|Autumn) )?', yr)) THEN
        SET o = emt_token(s, 2);
        SET n = CAST(LEFT(o, CHAR_LENGTH(o) - 2) AS SIGNED);
        IF CAST(emt_ordinal(n) AS BINARY) <> CAST(o AS BINARY) THEN RETURN NULL; END IF;   -- '11st', '2th'
        SET d = (n - 1) * 7 + FIELD(emt_token(s, 3), 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday') - 1;
        IF NOT emt_match(emt_token(s, 5), '^(Q[1-4]|Winter|Spring|Summer|Fall|Autumn)') THEN   -- 'the 50th Thursday of 2026'
            SET y = emt_words_year(emt_token(s, 5));
        ELSE                                                       -- a quarter, by number or by season
            IF n > 13 THEN RETURN NULL; END IF;                    -- a quarter has 13 weeks
            SET q = CASE CAST(emt_token(s, 5) AS BINARY) WHEN 'Q1' THEN 0 WHEN 'Winter' THEN 0 WHEN 'Q2' THEN 1 WHEN 'Spring' THEN 1
                                                        WHEN 'Q3' THEN 2 WHEN 'Summer' THEN 2 ELSE 3 END;
            SET y = emt_words_year(emt_token(s, 6)), d = d + q * 91;
        END IF;
    ELSE
        RETURN NULL;
    END IF;
    IF y IS NULL OR d >= emt_year_length(y) THEN RETURN NULL; END IF;   -- the day must exist in that year
    RETURN CAST(emt_year_start(y) + d AS DECIMAL(40,0)) * 86400000000000;
END //

-- As emt_try_parse_words, but raises (SQLSTATE 22007) on anything else.
DROP FUNCTION IF EXISTS emt_parse_words //
CREATE FUNCTION emt_parse_words(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE r DECIMAL(40,0) DEFAULT emt_try_parse_words(s);
    IF s IS NOT NULL AND r IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not an Earth Metric Time date in words';
    END IF;
    RETURN r;
END //

-- ---------- units of duration and durations in words (SPEC section 3b, draft 7) ----------

-- The five named units in integer nanoseconds, by symbol or by constant name (case-sensitive):
--   'd'  / 'DAY'       86400000000000        'md' / 'MILLIDAY'   86400000000
--   'dd' / 'DECIDAY'    8640000000000        'ud' / 'MICRODAY'      86400000   ('µd' also accepted)
--   'cd' / 'CENTIDAY'    864000000000
DROP FUNCTION IF EXISTS emt_unit_ns //
CREATE FUNCTION emt_unit_ns(u VARCHAR(16) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE r DECIMAL(40,0) DEFAULT CASE CAST(u AS BINARY)
        WHEN 'd' THEN 86400000000000 WHEN 'DAY' THEN 86400000000000
        WHEN 'dd' THEN 8640000000000 WHEN 'DECIDAY' THEN 8640000000000
        WHEN 'cd' THEN 864000000000 WHEN 'CENTIDAY' THEN 864000000000
        WHEN 'md' THEN 86400000000 WHEN 'MILLIDAY' THEN 86400000000
        WHEN 'ud' THEN 86400000 WHEN 'MICRODAY' THEN 86400000
        WHEN CAST(_utf8mb4 0xC2B564 AS BINARY) THEN 86400000 END;
    IF u IS NULL THEN RETURN NULL; END IF;
    IF r IS NULL THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: unknown unit (use d, dd, cd, md, ud or DAY, DECIDAY, CENTIDAY, MILLIDAY, MICRODAY)';
    END IF;
    RETURN r;
END //

-- A duration in words: style 'short' ('2 centi', '0.5 days') or 'formal' ('2 centidays'); unit 'auto'
-- (the largest unit holding at least one whole, microdays below that) or a symbol. The number is
-- exactly emt_duration's (truncated toward zero, p decimals); the name is singular only when that
-- number is exactly '1' or '-1'. Short names: day/days, deci, centi, milli, micro (plural unchanged).
DROP FUNCTION IF EXISTS emt_duration_words //
CREATE FUNCTION emt_duration_words(ns DECIMAL(40,0), unit VARCHAR(8) CHARACTER SET utf8mb4, style VARCHAR(16) CHARACTER SET utf8mb4, p INT) RETURNS VARCHAR(100) CHARACTER SET ascii DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE u VARCHAR(4) CHARACTER SET ascii;
    DECLARE num VARCHAR(80) CHARACTER SET ascii;
    DECLARE one BOOLEAN;
    DECLARE st VARBINARY(16) DEFAULT CAST(style AS BINARY);
    IF ns IS NULL OR unit IS NULL OR style IS NULL OR p IS NULL THEN RETURN NULL; END IF;
    IF st NOT IN ('short', 'formal') THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: unknown style (use short or formal)';
    END IF;
    IF CAST(unit AS BINARY) = 'auto' THEN
        SET u = CASE WHEN ABS(ns) >= 86400000000000 THEN 'd' WHEN ABS(ns) >= 8640000000000 THEN 'dd'
                     WHEN ABS(ns) >= 864000000000 THEN 'cd' WHEN ABS(ns) >= 86400000000 THEN 'md' ELSE 'ud' END;
    ELSEIF CAST(unit AS BINARY) = CAST(_utf8mb4 0xC2B564 AS BINARY) THEN
        SET u = 'ud';
    ELSEIF CAST(unit AS BINARY) IN ('d', 'dd', 'cd', 'md', 'ud') THEN
        SET u = CAST(unit AS CHAR CHARACTER SET ascii);
    ELSE
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: unknown duration unit (use auto, d, dd, cd, md or ud)';
    END IF;
    SET num = emt_duration(ns, u, p);
    SET num = LEFT(num, CHAR_LENGTH(num) - CHAR_LENGTH(u));
    SET one = num IN ('1', '-1');
    RETURN CONCAT(num, ' ', CASE
        WHEN u = 'd' THEN IF(one, 'day', 'days')
        WHEN st = 'formal' THEN CONCAT(ELT(FIELD(u, 'dd', 'cd', 'md', 'ud'), 'deciday', 'centiday', 'milliday', 'microday'), IF(one, '', 's'))
        ELSE ELT(FIELD(u, 'dd', 'cd', 'md', 'ud'), 'deci', 'centi', 'milli', 'micro') END);
END //

-- Strict inverse of emt_duration_words ('2 centi', '1 deciday', '0.5 days') -> signed nanoseconds by
-- the same rule as emt_parse_duration, or NULL when the string is not exactly such a form. A
-- singular name ('day', 'deciday') needs the number exactly 1 or -1; a plural one ('days',
-- 'decidays') must not have it; the short names (deci, centi, milli, micro) go with any number.
DROP FUNCTION IF EXISTS emt_try_parse_duration_words //
CREATE FUNCTION emt_try_parse_duration_words(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE num VARCHAR(1024) CHARACTER SET utf8mb4;
    DECLARE w VARBINARY(32);
    DECLARE n VARCHAR(1024);
    DECLARE one BOOLEAN;
    DECLARE sym VARCHAR(4);
    DECLARE kind CHAR(4);                 -- 'one', 'many' or 'any'
    IF s IS NULL THEN RETURN NULL; END IF;
    IF NOT emt_match(s, '^-?[0-9]+([.][0-9]{1,18})? [a-z]+') THEN RETURN NULL; END IF;
    SET num = SUBSTRING_INDEX(s, ' ', 1), w = CAST(SUBSTRING_INDEX(s, ' ', -1) AS BINARY);
    SET sym = CASE w WHEN 'day' THEN 'd' WHEN 'days' THEN 'd'
                     WHEN 'deciday' THEN 'dd' WHEN 'decidays' THEN 'dd' WHEN 'deci' THEN 'dd'
                     WHEN 'centiday' THEN 'cd' WHEN 'centidays' THEN 'cd' WHEN 'centi' THEN 'cd'
                     WHEN 'milliday' THEN 'md' WHEN 'millidays' THEN 'md' WHEN 'milli' THEN 'md'
                     WHEN 'microday' THEN 'ud' WHEN 'microdays' THEN 'ud' WHEN 'micro' THEN 'ud' END;
    IF sym IS NULL THEN RETURN NULL; END IF;
    SET kind = CASE WHEN w IN ('deci', 'centi', 'milli', 'micro') THEN 'any'
                    WHEN RIGHT(w, 1) = 's' THEN 'many' ELSE 'one' END;
    SET one = num IN ('1', '-1');
    IF (kind = 'one' AND NOT one) OR (kind = 'many' AND one) THEN RETURN NULL; END IF;
    SET n = SUBSTRING_INDEX(IF(LEFT(num, 1) = '-', SUBSTRING(num, 2), num), '.', 1);
    IF (CHAR_LENGTH(n) > 1 AND LEFT(n, 1) = '0') OR CHAR_LENGTH(n) > 30 THEN RETURN NULL; END IF;
    RETURN emt_parse_duration(CONCAT(num, sym));
END //

-- As emt_try_parse_duration_words, but raises (SQLSTATE 22007) on anything else.
DROP FUNCTION IF EXISTS emt_parse_duration_words //
CREATE FUNCTION emt_parse_duration_words(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE r DECIMAL(40,0) DEFAULT emt_try_parse_duration_words(s);
    IF s IS NOT NULL AND r IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not an Earth Metric Time duration in words';
    END IF;
    RETURN r;
END //

-- ---------- recurrences (SPEC section 3a) ----------

-- Day number of the nth (1..13, or -1..-13 counting from the end) given weekday (1 = Monday) of
-- a quarter (1-4). The same every year: every third Monday of the quarter is day 14, 105, 196, 287.
DROP FUNCTION IF EXISTS emt_nth_weekday_of_quarter //
CREATE FUNCTION emt_nth_weekday_of_quarter(week_year BIGINT, quarter_number INT, n INT, iso_weekday INT) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    IF week_year IS NULL OR quarter_number IS NULL OR n IS NULL OR iso_weekday IS NULL THEN RETURN NULL; END IF;
    IF quarter_number NOT BETWEEN 1 AND 4 OR iso_weekday NOT BETWEEN 1 AND 7 OR n = 0 OR n NOT BETWEEN -13 AND 13 THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: out of range (quarter 1-4, n 1..13 or -1..-13, weekday 1-7)';
    END IF;
    RETURN (quarter_number - 1) * 91 + IF(n > 0, n - 1, 13 + n) * 7 + iso_weekday - 1;
END //

-- Day number of the nth (1..52 or 53, or negative from the end) given weekday of a week-year.
DROP FUNCTION IF EXISTS emt_nth_weekday_of_year //
CREATE FUNCTION emt_nth_weekday_of_year(week_year BIGINT, n INT, iso_weekday INT) RETURNS INT DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE weeks INT;
    IF week_year IS NULL OR n IS NULL OR iso_weekday IS NULL THEN RETURN NULL; END IF;
    SET weeks = emt_year_length(week_year) DIV 7;
    IF iso_weekday NOT BETWEEN 1 AND 7 OR n = 0 OR n NOT BETWEEN -weeks AND weeks THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: out of range (n 1..weeks in the year or negative, weekday 1-7)';
    END IF;
    RETURN IF(n > 0, n - 1, weeks + n) * 7 + iso_weekday - 1;
END //

-- Start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant -> unix_ns.
DROP FUNCTION IF EXISTS emt_next_quarterly //
CREATE FUNCTION emt_next_quarterly(after_unix_ns DECIMAL(40,0), n INT, iso_weekday INT) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE y BIGINT;
    DECLARE q INT DEFAULT 1;
    DECLARE t DECIMAL(40,0);
    IF after_unix_ns IS NULL OR n IS NULL OR iso_weekday IS NULL THEN RETURN NULL; END IF;
    SET y = emt_week_year(after_unix_ns);
    WHILE q <= 8 DO
        SET t = CAST(emt_year_start(y + (q - 1) DIV 4) + emt_nth_weekday_of_quarter(y, (q - 1) % 4 + 1, n, iso_weekday) AS DECIMAL(40,0)) * 86400000000000;
        IF t > after_unix_ns THEN RETURN t; END IF;
        SET q = q + 1;
    END WHILE;
    RETURN NULL;   -- unreachable: the first such day of the next week-year is always later
END //

-- ---------- native types ----------

-- A DATETIME read as UTC -> unix_ns. Pure arithmetic: the session time_zone plays no part.
DROP FUNCTION IF EXISTS emt_from_utc //
CREATE FUNCTION emt_from_utc(utc DATETIME(6)) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL SQL SECURITY INVOKER
    RETURN CAST(TIMESTAMPDIFF(MICROSECOND, '1970-01-01 00:00:00', utc) AS DECIMAL(40,0)) * 1000 //

-- unix_ns -> UTC DATETIME(6), FLOORED to the microsecond. NULL outside 0001-01-01 .. 9999-12-31.
DROP FUNCTION IF EXISTS emt_to_utc //
CREATE FUNCTION emt_to_utc(unix_ns DECIMAL(40,0)) RETURNS DATETIME(6) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE d BIGINT DEFAULT emt_unix_day(unix_ns);
    IF d < -719162 OR d > 2932896 THEN RETURN NULL; END IF;
    RETURN CAST('1970-01-01 00:00:00' AS DATETIME(6)) + INTERVAL d DAY + INTERVAL (emt_ns_of_day(unix_ns) DIV 1000) MICROSECOND;
END //

-- Parse straight to a UTC DATETIME(6), applying the rule at the type's own resolution: the
-- earliest MICROSECOND inside the interval the string names, or the floor of its start if the
-- interval holds none. (emt_to_utc(emt_parse(s)) would instead floor the nanosecond result.)
-- NULL outside 0001-01-01 .. 9999-12-31.
DROP FUNCTION IF EXISTS emt_parse_utc //
CREATE FUNCTION emt_parse_utc(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DATETIME(6) DETERMINISTIC NO SQL SQL SECURITY INVOKER
BEGIN
    DECLARE us DECIMAL(40,0) DEFAULT emt_try_parse_res(s, 86400000000);
    IF s IS NOT NULL AND us IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not a valid Earth Metric Time string';
    END IF;
    RETURN emt_to_utc(us * 1000);
END //

DELIMITER ;

SET SESSION sql_mode = @emt_saved_sql_mode;
