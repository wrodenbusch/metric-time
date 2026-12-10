-- Earth Metric Time for MySQL 8.0 and MariaDB 10.6+ (stored functions, installed into the current
-- database). One script for both servers: it uses only what they share (case-sensitive matching
-- through `COLLATE utf8mb4_bin REGEXP`, no REGEXP_LIKE, no capture-group replacement).
--
--   mysql --database=mydb < emt.sql        (or: mariadb --database=mydb < emt.sql)
--
-- MySQL has no schemas inside a database and no function overloading, so every function is
-- prefixed emt_ and takes all its arguments (precision included). All are DETERMINISTIC and
-- use exact DECIMAL / BIGINT arithmetic only: no floating-point day counts.
--
-- The instant is `unix_ns`: integer nanoseconds since 1970-01-01T00:00:00Z as DECIMAL(40,0)
-- (a BIGINT argument converts implicitly). For the native types use emt_from_utc(DATETIME(6)),
-- which reads the DATETIME as UTC whatever the session time_zone is, and emt_to_utc(unix_ns).
-- For a TIMESTAMP column use emt_from_utc(CONVERT_TZ(ts, @@session.time_zone, '+00:00')), or
-- simply UNIX_TIMESTAMP(ts) * 1000000000 for whole seconds.
--
-- The year number is the ISO 8601 week-numbering year: emt_week_year, never "year".
-- Days, weeks, weekdays and quarters count from 0 (weekday 0 = Monday).
-- MySQL's DIV and % truncate toward zero; emt_fdiv / emt_nfdiv are the floor forms.
--
-- If binary logging is on, creating functions needs SUPER or log_bin_trust_function_creators=1.

DELIMITER //

DROP FUNCTION IF EXISTS emt_fdiv //
CREATE FUNCTION emt_fdiv(a BIGINT, b BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL
BEGIN
    DECLARE r BIGINT DEFAULT a % b;
    IF r < 0 THEN SET r = r + b; END IF;
    RETURN (a - r) DIV b;
END //

DROP FUNCTION IF EXISTS emt_fmod //
CREATE FUNCTION emt_fmod(a BIGINT, b BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL
    RETURN ((a % b) + b) % b //

-- floor(a / b) for big integers, b > 0; exact (the division performed is always exact)
DROP FUNCTION IF EXISTS emt_nfdiv //
CREATE FUNCTION emt_nfdiv(a DECIMAL(65,0), b DECIMAL(65,0)) RETURNS DECIMAL(65,0) DETERMINISTIC NO SQL
BEGIN
    DECLARE r DECIMAL(65,0) DEFAULT MOD(a, b);
    IF r < 0 THEN SET r = r + b; END IF;
    RETURN (a - r) / b;
END //

DROP FUNCTION IF EXISTS emt_pow10 //
CREATE FUNCTION emt_pow10(p INT) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
    RETURN CAST(CONCAT('1', REPEAT('0', p)) AS DECIMAL(40,0)) //

DROP FUNCTION IF EXISTS emt_check_precision //
CREATE FUNCTION emt_check_precision(p INT, min_p INT) RETURNS INT DETERMINISTIC NO SQL
BEGIN
    IF p IS NULL OR p < min_p OR p > 18 THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: precision out of range (at most 18 digits)';
    END IF;
    RETURN p;
END //

-- ---------- calendar ----------

DROP FUNCTION IF EXISTS emt_unix_day //
CREATE FUNCTION emt_unix_day(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL
    RETURN emt_nfdiv(unix_ns, 86400000000000) //

DROP FUNCTION IF EXISTS emt_ns_of_day //
CREATE FUNCTION emt_ns_of_day(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL
    RETURN unix_ns - emt_nfdiv(unix_ns, 86400000000000) * 86400000000000 //

DROP FUNCTION IF EXISTS emt_civil_year //
CREATE FUNCTION emt_civil_year(unix_day BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL
BEGIN
    DECLARE z BIGINT DEFAULT unix_day + 719468;
    DECLARE era BIGINT DEFAULT emt_fdiv(z, 146097);
    DECLARE doe BIGINT DEFAULT z - era * 146097;
    DECLARE yoe BIGINT DEFAULT (doe - doe DIV 1460 + doe DIV 36524 - doe DIV 146096) DIV 365;
    DECLARE doy BIGINT DEFAULT doe - (365 * yoe + yoe DIV 4 - yoe DIV 100);
    RETURN yoe + era * 400 + IF((5 * doy + 2) DIV 153 >= 10, 1, 0);
END //

-- Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
DROP FUNCTION IF EXISTS emt_year_start //
CREATE FUNCTION emt_year_start(week_year BIGINT) RETURNS BIGINT DETERMINISTIC NO SQL
BEGIN
    DECLARE yy BIGINT DEFAULT week_year - 1;
    DECLARE era BIGINT;
    DECLARE yoe BIGINT;
    DECLARE jan4 BIGINT;
    IF week_year > 1000000000 OR week_year < -1000000000 THEN
        SIGNAL SQLSTATE '22008' SET MESSAGE_TEXT = 'emt: week_year out of range';
    END IF;
    SET era = emt_fdiv(yy, 400);
    SET yoe = yy - era * 400;
    SET jan4 = era * 146097 + yoe * 365 + yoe DIV 4 - yoe DIV 100 + 309 - 719468;
    RETURN jan4 - emt_fmod(jan4 + 3, 7);
END //

DROP FUNCTION IF EXISTS emt_year_length //
CREATE FUNCTION emt_year_length(week_year BIGINT) RETURNS INT DETERMINISTIC NO SQL
    RETURN emt_year_start(week_year + 1) - emt_year_start(week_year) //

DROP FUNCTION IF EXISTS emt_is_long_year //
CREATE FUNCTION emt_is_long_year(week_year BIGINT) RETURNS BOOLEAN DETERMINISTIC NO SQL
    RETURN emt_year_length(week_year) = 371 //

DROP FUNCTION IF EXISTS emt_weekday //
CREATE FUNCTION emt_weekday(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL
    RETURN emt_fmod(emt_unix_day(unix_ns) + 3, 7) //

DROP FUNCTION IF EXISTS emt_week_year //
CREATE FUNCTION emt_week_year(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL
BEGIN
    DECLARE d BIGINT DEFAULT emt_unix_day(unix_ns);
    RETURN emt_civil_year(d - emt_fmod(d + 3, 7) + 3);    -- the year of this week's Thursday
END //

DROP FUNCTION IF EXISTS emt_day //
CREATE FUNCTION emt_day(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL
BEGIN
    DECLARE d BIGINT DEFAULT emt_unix_day(unix_ns);
    RETURN d - emt_year_start(emt_civil_year(d - emt_fmod(d + 3, 7) + 3));
END //

DROP FUNCTION IF EXISTS emt_week //
CREATE FUNCTION emt_week(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL
    RETURN emt_day(unix_ns) DIV 7 //

DROP FUNCTION IF EXISTS emt_quarter //
CREATE FUNCTION emt_quarter(unix_ns DECIMAL(40,0)) RETURNS INT DETERMINISTIC NO SQL
    RETURN emt_day(unix_ns) DIV 91 //

DROP FUNCTION IF EXISTS emt_leap_week //
CREATE FUNCTION emt_leap_week(unix_ns DECIMAL(40,0)) RETURNS BOOLEAN DETERMINISTIC NO SQL
    RETURN emt_day(unix_ns) >= 364 //

DROP FUNCTION IF EXISTS emt_long_year //
CREATE FUNCTION emt_long_year(unix_ns DECIMAL(40,0)) RETURNS BOOLEAN DETERMINISTIC NO SQL
    RETURN emt_year_length(emt_week_year(unix_ns)) = 371 //

DROP FUNCTION IF EXISTS emt_mjd_day //
CREATE FUNCTION emt_mjd_day(unix_ns DECIMAL(40,0)) RETURNS BIGINT DETERMINISTIC NO SQL
    RETURN emt_unix_day(unix_ns) + 40587 //

DROP FUNCTION IF EXISTS emt_make //
CREATE FUNCTION emt_make(week_year BIGINT, day INT, ns_of_day BIGINT) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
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
CREATE FUNCTION emt_plus_years(unix_ns DECIMAL(40,0), n INT, strict_mode BOOLEAN) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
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
CREATE FUNCTION emt_frac_digits(ns_of_day BIGINT, p INT) RETURNS VARCHAR(32) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN IF(p = 0, '', LPAD(CAST(emt_nfdiv(CAST(ns_of_day AS DECIMAL(65,0)) * emt_pow10(p), 86400000000000) AS CHAR), p, '0')) //

DROP FUNCTION IF EXISTS emt_fmt_year //
CREATE FUNCTION emt_fmt_year(y BIGINT) RETURNS VARCHAR(32) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN CONCAT(IF(y < 0, '-', ''), LPAD(CAST(ABS(y) AS CHAR), GREATEST(4, CHAR_LENGTH(CAST(ABS(y) AS CHAR))), '0')) //

DROP FUNCTION IF EXISTS emt_stamp_sep //
CREATE FUNCTION emt_stamp_sep(unix_ns DECIMAL(40,0), p INT, sep VARCHAR(8)) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    RETURN CONCAT(emt_fmt_year(emt_week_year(unix_ns)), sep, LPAD(emt_day(unix_ns), 3, '0'),
                  IF(p > 0, CONCAT('.', emt_frac_digits(emt_ns_of_day(unix_ns), p)), ''));
END //

-- '2026@346.53412'; precision 0 gives the date alone
DROP FUNCTION IF EXISTS emt_stamp //
CREATE FUNCTION emt_stamp(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN emt_stamp_sep(unix_ns, p, '@') //

DROP FUNCTION IF EXISTS emt_date //
CREATE FUNCTION emt_date(unix_ns DECIMAL(40,0)) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN emt_stamp_sep(unix_ns, 0, '@') //

-- '2026emt346.53412': the one fallback where '@' is not allowed
DROP FUNCTION IF EXISTS emt_restricted //
CREATE FUNCTION emt_restricted(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN emt_stamp_sep(unix_ns, p, 'emt') //

-- '2026%40346.53412': inside a URL path or query
DROP FUNCTION IF EXISTS emt_url //
CREATE FUNCTION emt_url(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN emt_stamp_sep(unix_ns, p, '%40') //

-- '@346.534': DISPLAY ONLY. Never store it; it cannot be parsed.
DROP FUNCTION IF EXISTS emt_short //
CREATE FUNCTION emt_short(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    RETURN CONCAT('@', LPAD(emt_day(unix_ns), 3, '0'), IF(p > 0, CONCAT('.', emt_frac_digits(emt_ns_of_day(unix_ns), p)), ''));
END //

-- '534emt' / '534.12emt' (precision >= 3)
DROP FUNCTION IF EXISTS emt_time //
CREATE FUNCTION emt_time(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 3);
    DECLARE d VARCHAR(32) DEFAULT emt_frac_digits(emt_ns_of_day(unix_ns), p);
    RETURN CONCAT(SUBSTRING(d, 1, 3), IF(p > 3, CONCAT('.', SUBSTRING(d, 4)), ''), 'emt');
END //

-- '.534': clock faces only
DROP FUNCTION IF EXISTS emt_clock //
CREATE FUNCTION emt_clock(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(64) CHARACTER SET ascii DETERMINISTIC NO SQL
    RETURN CONCAT('.', emt_frac_digits(emt_ns_of_day(unix_ns), emt_check_precision(p, 1))) //

-- 'mjd61384.53412': the true Modified Julian Date, truncated toward minus infinity
DROP FUNCTION IF EXISTS emt_mjd //
CREATE FUNCTION emt_mjd(unix_ns DECIMAL(40,0), p INT) RETURNS VARCHAR(80) CHARACTER SET ascii DETERMINISTIC NO SQL
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    DECLARE pw DECIMAL(40,0) DEFAULT emt_pow10(p);
    DECLARE units DECIMAL(65,0) DEFAULT emt_nfdiv((CAST(unix_ns AS DECIMAL(65,0)) + 3506716800000000000) * pw, 86400000000000);
    DECLARE a DECIMAL(65,0) DEFAULT ABS(units);
    DECLARE frac DECIMAL(65,0) DEFAULT MOD(a, pw);
    RETURN CONCAT('mjd', IF(units < 0, '-', ''), CAST((a - frac) / pw AS DECIMAL(65,0)),
                  IF(p > 0, CONCAT('.', LPAD(CAST(frac AS CHAR), p, '0')), ''));
END //

-- Decimal days ('0.062d'), millidays ('62.5md') or microdays ('ud'); truncated toward zero.
DROP FUNCTION IF EXISTS emt_duration //
CREATE FUNCTION emt_duration(ns DECIMAL(40,0), unit VARCHAR(8) CHARACTER SET utf8mb4, p INT) RETURNS VARCHAR(80) CHARACTER SET ascii DETERMINISTIC NO SQL
BEGIN
    DECLARE ok INT DEFAULT emt_check_precision(p, 0);
    DECLARE scale DECIMAL(10,0) DEFAULT CASE CAST(unit AS BINARY) WHEN 'd' THEN 1 WHEN 'md' THEN 1000 WHEN 'ud' THEN 1000000
                                             WHEN CAST(_utf8mb4 0xC2B564 AS BINARY) THEN 1000000 END;
    DECLARE pw DECIMAL(40,0) DEFAULT emt_pow10(p);
    DECLARE units DECIMAL(65,0);
    DECLARE frac DECIMAL(65,0);
    IF scale IS NULL THEN
        SIGNAL SQLSTATE '22023' SET MESSAGE_TEXT = 'emt: unknown duration unit (use d, md or ud)';
    END IF;
    SET units = emt_nfdiv(CAST(ABS(ns) AS DECIMAL(65,0)) * scale * pw, 86400000000000);
    SET frac = MOD(units, pw);
    RETURN CONCAT(IF(ns < 0 AND units <> 0, '-', ''), CAST((units - frac) / pw AS DECIMAL(65,0)),
                  IF(p > 0, CONCAT('.', LPAD(CAST(frac AS CHAR), p, '0')), ''),
                  IF(scale = 1000000, 'ud', CAST(unit AS CHAR CHARACTER SET ascii)));
END //

-- ---------- parsing (strict) ----------

-- Case-sensitive whole-string match with ASCII digit classes, portable across MySQL (ICU) and
-- MariaDB (PCRE). Patterns end in \z, not $: $ also matches before a final line terminator.
DROP FUNCTION IF EXISTS emt_match //
CREATE FUNCTION emt_match(s VARCHAR(1024) CHARACTER SET utf8mb4, pat VARCHAR(255) CHARACTER SET utf8mb4) RETURNS BOOLEAN DETERMINISTIC NO SQL
    RETURN s COLLATE utf8mb4_bin REGEXP pat COLLATE utf8mb4_bin //

-- The earliest whole unit inside the interval [units/scale, (units+1)/scale) days, where a day
-- holds per_day units (86400000000000 for nanoseconds, 86400000000 for microseconds); if the
-- interval is narrower than one unit and contains none, the floor of its start (SPEC section 3).
DROP FUNCTION IF EXISTS emt_earliest //
CREATE FUNCTION emt_earliest(units DECIMAL(65,0), scale DECIMAL(40,0), per_day DECIMAL(20,0)) RETURNS DECIMAL(65,0) DETERMINISTIC NO SQL
BEGIN
    DECLARE c DECIMAL(65,0) DEFAULT -emt_nfdiv(-units * per_day, scale);    -- ceiling of the interval start
    IF c * scale < (units + 1) * per_day THEN RETURN c; END IF;
    RETURN emt_nfdiv(units * per_day, scale);
END //

DROP FUNCTION IF EXISTS emt_frac_to_ns //
DROP FUNCTION IF EXISTS emt_frac_to_units //
CREATE FUNCTION emt_frac_to_units(digits VARCHAR(32), per_day DECIMAL(20,0)) RETURNS BIGINT DETERMINISTIC NO SQL
    RETURN IF(digits IS NULL OR digits = '', 0,
              emt_earliest(CAST(digits AS DECIMAL(65,0)), emt_pow10(CHAR_LENGTH(digits)), per_day)) //

-- The parser proper, at a chosen resolution (per_day units in a day): units since the Unix
-- epoch, or NULL when the string is not valid.
DROP FUNCTION IF EXISTS emt_try_parse_res //
CREATE FUNCTION emt_try_parse_res(s VARCHAR(1024) CHARACTER SET utf8mb4, per_day DECIMAL(20,0)) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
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
    IF emt_match(s, '^-?[0-9]{4,}(@|emt)[0-9]{3}(\\.[0-9]{1,18})?\\z') THEN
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
    IF emt_match(s, '^(mjd|MJD ?)-?[0-9]+(\\.[0-9]{1,18})?\\z') THEN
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
CREATE FUNCTION emt_try_parse(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
    RETURN emt_try_parse_res(s, 86400000000000) //

-- Stamp ('2026@346.534'), restricted form ('2026emt346.534') or day count ('mjd61384.534',
-- 'MJD 61384.534') -> unix_ns: the EARLIEST nanosecond inside the interval the string names
-- (the floor of its start if the interval holds no whole nanosecond). Raises otherwise.
DROP FUNCTION IF EXISTS emt_parse //
CREATE FUNCTION emt_parse(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
BEGIN
    DECLARE r DECIMAL(40,0) DEFAULT emt_try_parse(s);
    IF s IS NOT NULL AND r IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not a valid Earth Metric Time string';
    END IF;
    RETURN r;
END //

-- As emt_parse, also accepting the '%40' spelling used inside URLs (first occurrence only).
DROP FUNCTION IF EXISTS emt_parse_url //
CREATE FUNCTION emt_parse_url(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
    RETURN emt_parse(IF(LOCATE('%40', s) > 0, INSERT(s, LOCATE('%40', s), 3, '@'), s)) //

DROP FUNCTION IF EXISTS emt_is_valid //
CREATE FUNCTION emt_is_valid(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BOOLEAN DETERMINISTIC NO SQL
    RETURN emt_try_parse(s) IS NOT NULL //

-- True when the whole string has the SHAPE of a stamp (SPEC section 4: keep stamps away from
-- e-mail / user@host handling).
DROP FUNCTION IF EXISTS emt_is_stamp //
CREATE FUNCTION emt_is_stamp(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BOOLEAN DETERMINISTIC NO SQL
    RETURN emt_match(s, '^-?[0-9]{4,}@[0-9]{3}(\\.[0-9]{1,18})?\\z') //

-- '534emt', '534.12emt', '534 EMT' -> nanoseconds of day
DROP FUNCTION IF EXISTS emt_parse_time //
CREATE FUNCTION emt_parse_time(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS BIGINT DETERMINISTIC NO SQL
BEGIN
    IF s IS NULL THEN RETURN NULL; END IF;
    IF NOT emt_match(s, '^[0-9]{3}(\\.[0-9]{1,15})?(emt| EMT)\\z') THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not an Earth Metric Time time of day';
    END IF;
    -- the three milliday digits, then any further digits, without the point and the suffix
    RETURN emt_frac_to_units(REPLACE(LEFT(s, CHAR_LENGTH(s) - IF(SUBSTRING(s, CHAR_LENGTH(s) - 3, 1) = ' ', 4, 3)), '.', ''), 86400000000000);
END //

-- '0.0625d', '62.5md', '10ud', '-1.5d' -> signed nanoseconds. Strict. The same rule as for instants on the
-- magnitude (smallest magnitude inside the written interval, else truncated toward zero), then the sign.
DROP FUNCTION IF EXISTS emt_parse_duration //
CREATE FUNCTION emt_parse_duration(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
BEGIN
    DECLARE body VARCHAR(1024) CHARACTER SET utf8mb4;
    DECLARE n VARCHAR(1024);
    DECLARE f VARCHAR(32);
    DECLARE shift INT;
    DECLARE ns DECIMAL(65,0);
    IF s IS NULL THEN RETURN NULL; END IF;
    IF NOT emt_match(s, CONCAT('^-?[0-9]+(\\.[0-9]{1,18})?(d|md|ud|', _utf8mb4 0xC2B5, 'd)\\z')) THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not an Earth Metric Time duration';
    END IF;
    -- the unit is 'd' alone when a digit precedes it; otherwise two characters, 'md' or a micro unit
    SET body  = IF(LEFT(s, 1) = '-', SUBSTRING(s, 2), s);
    SET shift = CASE WHEN emt_match(body, '[0-9]d\\z') THEN 0 WHEN emt_match(body, 'md\\z') THEN 3 ELSE 6 END;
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
CREATE FUNCTION emt_spoken(millidays INT) RETURNS VARCHAR(40) CHARACTER SET ascii DETERMINISTIC NO SQL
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

-- ---------- native types ----------

-- A DATETIME read as UTC -> unix_ns. Pure arithmetic: the session time_zone plays no part.
DROP FUNCTION IF EXISTS emt_from_utc //
CREATE FUNCTION emt_from_utc(utc DATETIME(6)) RETURNS DECIMAL(40,0) DETERMINISTIC NO SQL
    RETURN CAST(TIMESTAMPDIFF(MICROSECOND, '1970-01-01 00:00:00', utc) AS DECIMAL(40,0)) * 1000 //

-- unix_ns -> UTC DATETIME(6), FLOORED to the microsecond. NULL outside 0001-01-01 .. 9999-12-31.
DROP FUNCTION IF EXISTS emt_to_utc //
CREATE FUNCTION emt_to_utc(unix_ns DECIMAL(40,0)) RETURNS DATETIME(6) DETERMINISTIC NO SQL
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
CREATE FUNCTION emt_parse_utc(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS DATETIME(6) DETERMINISTIC NO SQL
BEGIN
    DECLARE us DECIMAL(40,0) DEFAULT emt_try_parse_res(s, 86400000000);
    IF s IS NOT NULL AND us IS NULL THEN
        SIGNAL SQLSTATE '22007' SET MESSAGE_TEXT = 'emt: not a valid Earth Metric Time string';
    END IF;
    RETURN emt_to_utc(us * 1000);
END //

DELIMITER ;
