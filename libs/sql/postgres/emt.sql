-- Earth Metric Time for PostgreSQL (14 or later).
--
--   psql -v ON_ERROR_STOP=1 -f emt.sql
--
-- Creates the schema "emt". Every function except emt.now() is IMMUTABLE, STRICT and
-- PARALLEL SAFE, uses exact integer / numeric arithmetic only (no floating-point day
-- counts), does not depend on the session time zone, DateStyle or search_path, and can
-- therefore be used in indexes, generated columns and CHECK constraints.
--
-- Two families:
--   emt.xxx(timestamptz, ...)   the native instant type (microsecond resolution)
--   emt.xxx_ns(numeric, ...)    integer nanoseconds since 1970-01-01T00:00:00Z, any size
--
-- The year number is the ISO 8601 week-numbering year, so it is always called week_year.
-- There is deliberately no emt.year(). Days, weeks, weekdays and quarters count from 0.
--
-- The script is idempotent (CREATE OR REPLACE) and runs in one transaction.
-- Implements specification 1.0 draft 5.

BEGIN;

CREATE SCHEMA IF NOT EXISTS emt;

-- helpers of earlier versions of this script
DROP FUNCTION IF EXISTS emt._frac_to_ns(text);
DROP FUNCTION IF EXISTS emt._try_parse_ns(text);

-- ---------------------------------------------------------------------------
-- integer helpers: FLOOR division (PostgreSQL's / and % truncate toward zero)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION emt._fdiv(a bigint, b bigint) RETURNS bigint
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT a / b - CASE WHEN a % b <> 0 AND ((a < 0) <> (b < 0)) THEN 1 ELSE 0 END
$$;

CREATE OR REPLACE FUNCTION emt._fmod(a bigint, b bigint) RETURNS bigint
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT ((a % b) + b) % b
$$;

-- floor(a / b) for numeric integers, b > 0. (floor(a / b) itself is not safe: numeric
-- division rounds to a limited scale.)
CREATE OR REPLACE FUNCTION emt._nfdiv(a numeric, b numeric) RETURNS numeric
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT div(a, b) - CASE WHEN a - div(a, b) * b < 0 THEN 1 ELSE 0 END
$$;

CREATE OR REPLACE FUNCTION emt._pow10(p integer) RETURNS numeric
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT ('1' || repeat('0', p))::numeric
$$;

CREATE OR REPLACE FUNCTION emt._precision(p integer, min_p integer) RETURNS integer
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
BEGIN
    IF p < min_p OR p > 18 THEN
        RAISE EXCEPTION 'emt: precision must be between % and 18, not %', min_p, p
            USING ERRCODE = 'invalid_parameter_value';
    END IF;
    RETURN p;
END
$$;

-- integer nanoseconds -> (unix day, nanoseconds of day), floored
CREATE OR REPLACE FUNCTION emt._split(unix_ns numeric, OUT unix_day bigint, OUT ns_of_day bigint)
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    q numeric;
BEGIN
    IF unix_ns IN ('NaN', 'Infinity', '-Infinity') OR unix_ns <> trunc(unix_ns) THEN
        RAISE EXCEPTION 'emt: unix_ns must be a finite integer, not %', unix_ns
            USING ERRCODE = 'invalid_parameter_value';
    END IF;
    IF abs(unix_ns) >= 1e32 THEN
        RAISE EXCEPTION 'emt: instant out of range' USING ERRCODE = 'datetime_field_overflow';
    END IF;
    q := emt._nfdiv(unix_ns, 86400000000000);
    unix_day := q;
    ns_of_day := unix_ns - q * 86400000000000;
END
$$;

-- ---------------------------------------------------------------------------
-- calendar
-- ---------------------------------------------------------------------------

-- Proleptic Gregorian year containing a Unix day.
CREATE OR REPLACE FUNCTION emt._civil_year(unix_day bigint) RETURNS bigint
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    z   bigint := unix_day + 719468;
    era bigint := emt._fdiv(z, 146097);
    doe bigint := z - era * 146097;
    yoe bigint := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    doy bigint := doe - (365 * yoe + yoe / 4 - yoe / 100);
    mp  bigint := (5 * doy + 2) / 153;
BEGIN
    RETURN yoe + era * 400 + CASE WHEN mp >= 10 THEN 1 ELSE 0 END;   -- month <= 2
END
$$;

CREATE OR REPLACE FUNCTION emt._check_year(week_year bigint) RETURNS bigint
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
BEGIN
    IF week_year > 999999999 OR week_year < -999999999 THEN
        RAISE EXCEPTION 'emt: week_year out of range: %', week_year USING ERRCODE = 'datetime_field_overflow';
    END IF;
    RETURN week_year;
END
$$;

CREATE OR REPLACE FUNCTION emt._year_start(week_year bigint) RETURNS bigint
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    yy   bigint := week_year - 1;                -- January belongs to the previous March-based year
    era  bigint := emt._fdiv(yy, 400);
    yoe  bigint := yy - era * 400;
    jan4 bigint := era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + 309 - 719468;
BEGIN
    RETURN jan4 - emt._fmod(jan4 + 3, 7);
END
$$;

-- Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
CREATE OR REPLACE FUNCTION emt.year_start(week_year bigint) RETURNS bigint
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt._year_start(emt._check_year(week_year))
$$;

-- 364 or 371
CREATE OR REPLACE FUNCTION emt.year_length(week_year bigint) RETURNS integer
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT (emt._year_start(emt._check_year(week_year) + 1) - emt._year_start(week_year))::integer
$$;

CREATE OR REPLACE FUNCTION emt.is_long_year(week_year bigint) RETURNS boolean
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt.year_length(week_year) = 371
$$;

-- Every field of an instant.
CREATE OR REPLACE FUNCTION emt.fields_ns(
    unix_ns numeric,
    OUT week_year integer, OUT day integer, OUT ns_of_day bigint, OUT weekday integer,
    OUT week integer, OUT quarter integer, OUT leap_week boolean, OUT long_year boolean,
    OUT mjd_day bigint, OUT unix_day bigint)
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    wy bigint;
    ys bigint;
BEGIN
    SELECT s.unix_day, s.ns_of_day INTO unix_day, ns_of_day FROM emt._split(unix_ns) s;
    weekday   := emt._fmod(unix_day + 3, 7);            -- 0 = Monday
    wy        := emt._civil_year(unix_day - weekday + 3);   -- the year of this week's Thursday
    ys        := emt._year_start(wy);
    week_year := wy;
    day       := unix_day - ys;
    week      := day / 7;
    quarter   := day / 91;
    leap_week := day >= 364;
    long_year := emt._year_start(wy + 1) - ys = 371;
    mjd_day   := unix_day + 40587;
END
$$;

-- (week_year, day, ns_of_day) -> integer nanoseconds since the Unix epoch
CREATE OR REPLACE FUNCTION emt.make_ns(week_year integer, day integer, ns_of_day bigint DEFAULT 0) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
BEGIN
    IF day < 0 OR day >= emt.year_length(week_year) THEN
        RAISE EXCEPTION 'emt: day % does not exist in week-year %', day, week_year
            USING ERRCODE = 'datetime_field_overflow';
    END IF;
    IF ns_of_day < 0 OR ns_of_day >= 86400000000000 THEN
        RAISE EXCEPTION 'emt: time of day out of range' USING ERRCODE = 'datetime_field_overflow';
    END IF;
    RETURN (emt.year_start(week_year) + day)::numeric * 86400000000000 + ns_of_day;
END
$$;

-- Same day number n week-years on. A leap-week day (364-370) landing in a short year
-- clamps to day 363, or raises when strict is true.
CREATE OR REPLACE FUNCTION emt.plus_years_ns(unix_ns numeric, n integer, strict boolean DEFAULT false) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    f record;
    y bigint;
    d integer;
BEGIN
    f := emt.fields_ns(unix_ns);
    y := f.week_year::bigint + n;
    d := f.day;
    IF d >= emt.year_length(y) THEN
        IF strict THEN
            RAISE EXCEPTION 'emt: day % does not exist in week-year %', d, y
                USING ERRCODE = 'datetime_field_overflow';
        END IF;
        d := 363;
    END IF;
    RETURN (emt.year_start(y) + d)::numeric * 86400000000000 + f.ns_of_day;
END
$$;

-- ---------------------------------------------------------------------------
-- formatting (fractions are TRUNCATED, never rounded)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION emt._frac_digits(ns_of_day bigint, p integer) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT CASE WHEN p = 0 THEN ''
                ELSE lpad(div(ns_of_day::numeric * emt._pow10(p), 86400000000000)::text, p, '0') END
$$;

CREATE OR REPLACE FUNCTION emt._fmt_year(y bigint) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT CASE WHEN y < 0 THEN '-' ELSE '' END
        || lpad(abs(y)::text, greatest(4, length(abs(y)::text)), '0')
$$;

CREATE OR REPLACE FUNCTION emt._stamp(unix_ns numeric, p integer, sep text) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    f record;
BEGIN
    PERFORM emt._precision(p, 0);
    f := emt.fields_ns(unix_ns);
    RETURN emt._fmt_year(f.week_year) || sep || lpad(f.day::text, 3, '0')
        || CASE WHEN p > 0 THEN '.' || emt._frac_digits(f.ns_of_day, p) ELSE '' END;
END
$$;

-- '2026@346.53412'; precision 0 gives the date alone
CREATE OR REPLACE FUNCTION emt.stamp_ns(unix_ns numeric, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(unix_ns, digits, '@') $$;

-- '2026@346'
CREATE OR REPLACE FUNCTION emt.date_ns(unix_ns numeric) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(unix_ns, 0, '@') $$;

-- '2026emt346.53412': the one fallback where '@' is not allowed
CREATE OR REPLACE FUNCTION emt.restricted_ns(unix_ns numeric, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(unix_ns, digits, 'emt') $$;

-- '2026%40346.53412': inside a URL path or query
CREATE OR REPLACE FUNCTION emt.url_ns(unix_ns numeric, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(unix_ns, digits, '%40') $$;

-- '@346.534': DISPLAY ONLY (week-year implied). Never store it; it cannot be parsed.
CREATE OR REPLACE FUNCTION emt.short_ns(unix_ns numeric, digits integer DEFAULT 3) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    f record;
BEGIN
    PERFORM emt._precision(digits, 0);
    f := emt.fields_ns(unix_ns);
    RETURN '@' || lpad(f.day::text, 3, '0')
        || CASE WHEN digits > 0 THEN '.' || emt._frac_digits(f.ns_of_day, digits) ELSE '' END;
END
$$;

-- nanoseconds of day -> '534emt' / '534.12emt' (precision >= 3)
CREATE OR REPLACE FUNCTION emt.format_time_of_day(ns_of_day bigint, digits integer DEFAULT 3) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    d text;
BEGIN
    PERFORM emt._precision(digits, 3);
    IF ns_of_day < 0 OR ns_of_day >= 86400000000000 THEN
        RAISE EXCEPTION 'emt: time of day out of range' USING ERRCODE = 'datetime_field_overflow';
    END IF;
    d := emt._frac_digits(ns_of_day, digits);
    RETURN substr(d, 1, 3) || CASE WHEN digits > 3 THEN '.' || substr(d, 4) ELSE '' END || 'emt';
END
$$;

CREATE OR REPLACE FUNCTION emt.time_ns(unix_ns numeric, digits integer DEFAULT 3) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt.format_time_of_day((emt._split(unix_ns)).ns_of_day, digits)
$$;

-- '.534': clock faces only
CREATE OR REPLACE FUNCTION emt.clock_ns(unix_ns numeric, digits integer DEFAULT 3) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT '.' || emt._frac_digits((emt._split(unix_ns)).ns_of_day, emt._precision(digits, 1))
$$;

-- 'mjd61384.53412': the true Modified Julian Date, truncated toward minus infinity
CREATE OR REPLACE FUNCTION emt.mjd_ns(unix_ns numeric, digits integer DEFAULT 5) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    pw    numeric;
    units numeric;
    a     numeric;
    whole numeric;
BEGIN
    PERFORM emt._precision(digits, 0);
    PERFORM emt._split(unix_ns);    -- validates
    pw    := emt._pow10(digits);
    units := emt._nfdiv((unix_ns + 40587::numeric * 86400000000000) * pw, 86400000000000);
    a     := abs(units);
    whole := div(a, pw);
    RETURN 'mjd' || CASE WHEN units < 0 THEN '-' ELSE '' END || whole::text
        || CASE WHEN digits > 0 THEN '.' || lpad((a - whole * pw)::text, digits, '0') ELSE '' END;
END
$$;

-- Decimal days ('0.062d'), millidays ('62.500md') or microdays ('ud'); truncated toward zero.
CREATE OR REPLACE FUNCTION emt.duration_ns(ns numeric, unit text DEFAULT 'd', digits integer DEFAULT 3) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    scale numeric;
    pw    numeric;
    units numeric;
    whole numeric;
BEGIN
    PERFORM emt._precision(digits, 0);
    IF ns IN ('NaN', 'Infinity', '-Infinity') OR ns <> trunc(ns) THEN
        RAISE EXCEPTION 'emt: a duration is an integer count of nanoseconds' USING ERRCODE = 'invalid_parameter_value';
    END IF;
    scale := CASE unit WHEN 'd' THEN 1 WHEN 'md' THEN 1000 WHEN 'ud' THEN 1000000 WHEN U&'\00B5d' THEN 1000000 END;
    IF scale IS NULL THEN
        RAISE EXCEPTION 'emt: unknown duration unit "%" (use d, md or ud)', unit USING ERRCODE = 'invalid_parameter_value';
    END IF;
    pw    := emt._pow10(digits);
    units := div(abs(ns) * scale * pw, 86400000000000);
    whole := div(units, pw);
    RETURN CASE WHEN ns < 0 AND units <> 0 THEN '-' ELSE '' END || whole::text
        || CASE WHEN digits > 0 THEN '.' || lpad((units - whole * pw)::text, digits, '0') ELSE '' END
        || CASE WHEN scale = 1000000 THEN 'ud' ELSE unit END;
END
$$;

-- ---------------------------------------------------------------------------
-- parsing (strict)
-- ---------------------------------------------------------------------------

-- The earliest whole unit inside the interval [units/scale, (units+1)/scale) days, where a day
-- holds per_day units (86400000000000 for nanoseconds, 86400000000 for microseconds). If the
-- interval is narrower than one unit and contains none, the floor of its start. This gives
-- format(parse(s), p) = s, and parse(format(t, p)) = t once p >= 14 (SPEC section 3).
CREATE OR REPLACE FUNCTION emt._earliest(units numeric, scale numeric, per_day numeric) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    c numeric := -emt._nfdiv(-units * per_day, scale);    -- ceiling of the interval start
BEGIN
    IF c * scale < (units + 1) * per_day THEN
        RETURN c;
    END IF;
    RETURN emt._nfdiv(units * per_day, scale);
END
$$;

-- fraction digits of a day -> units of the day (earliest inside the named interval)
CREATE OR REPLACE FUNCTION emt._frac_to_units(digits text, per_day numeric) RETURNS numeric
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE WHEN digits IS NULL OR digits = '' THEN 0::numeric
                ELSE emt._earliest(digits::numeric, emt._pow10(length(digits)), per_day) END
$$;

-- The parser proper, at a chosen resolution: units since the Unix epoch (per_day of them in a
-- day), or NULL when the string is not valid. It never raises, so that emt.is_valid needs no
-- exception block and stays parallel safe.
CREATE OR REPLACE FUNCTION emt._try_parse(s text, per_day numeric) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    m     text[];
    y     bigint;
    d     integer;
    f     text;
    units numeric;
BEGIN
    m := regexp_match(s, '^(-?)([0-9]{4,})(?:@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?$');
    IF m IS NOT NULL THEN
        IF (length(m[2]) > 4 AND left(m[2], 1) = '0')    -- more than four digits: no leading zero
           OR length(m[2]) > 9                           -- week-years are limited to nine digits
           OR (m[1] = '-' AND m[2]::bigint = 0) THEN     -- no negative zero
            RETURN NULL;
        END IF;
        y := CASE WHEN m[1] = '-' THEN -(m[2]::bigint) ELSE m[2]::bigint END;
        d := m[3]::integer;
        IF d >= emt._year_start(y + 1) - emt._year_start(y) THEN    -- the day must exist in that year
            RETURN NULL;
        END IF;
        RETURN (emt._year_start(y) + d)::numeric * per_day + emt._frac_to_units(m[4], per_day);
    END IF;
    m := regexp_match(s, '^(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?$');
    IF m IS NOT NULL THEN
        f := coalesce(m[3], '');
        IF (length(m[2]) > 1 AND left(m[2], 1) = '0') OR length(m[2]) > 12 THEN
            RETURN NULL;
        END IF;
        units := (m[2] || f)::numeric;
        IF m[1] = '-' THEN
            IF units = 0 THEN
                RETURN NULL;                             -- no negative zero
            END IF;
            units := -units;
        END IF;
        RETURN emt._earliest(units, emt._pow10(length(f)), per_day) - 40587::numeric * per_day;
    END IF;
    RETURN NULL;
END
$$;

-- Stamp ('2026@346.534'), restricted form ('2026emt346.534') or day count ('mjd61384.534',
-- 'MJD 61384.534') -> integer nanoseconds: the EARLIEST nanosecond inside the interval the
-- string names (the floor of its start if the interval holds no whole nanosecond).
-- Strict: raises invalid_datetime_format on anything else.
CREATE OR REPLACE FUNCTION emt.parse_ns(s text) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    r numeric := emt._try_parse(s, 86400000000000);
BEGIN
    IF r IS NULL THEN
        RAISE EXCEPTION 'emt: not a valid Earth Metric Time string: "%"', s USING ERRCODE = 'invalid_datetime_format';
    END IF;
    RETURN r;
END
$$;

-- As parse_ns, also accepting the '%40' spelling used inside URLs.
CREATE OR REPLACE FUNCTION emt.parse_url_ns(s text) RETURNS numeric
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt.parse_ns(regexp_replace(s, '%40', '@'))    -- first occurrence only
$$;

-- '534emt', '534.12emt', '534 EMT' -> nanoseconds of day (a time alone is not an instant)
CREATE OR REPLACE FUNCTION emt.parse_time(s text) RETURNS bigint
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    m text[];
BEGIN
    m := regexp_match(s, '^([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)$');
    IF m IS NULL THEN
        RAISE EXCEPTION 'emt: not an Earth Metric Time time of day: "%"', s USING ERRCODE = 'invalid_datetime_format';
    END IF;
    RETURN emt._frac_to_units(m[1] || coalesce(m[2], ''), 86400000000000)::bigint;
END
$$;

-- True when emt.parse_ns would accept the string. For CHECK constraints.
CREATE OR REPLACE FUNCTION emt.is_valid(s text) RETURNS boolean
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt._try_parse(s, 86400000000000) IS NOT NULL
$$;

-- True when the whole string has the SHAPE of a stamp. Use it to keep stamps away from
-- e-mail / user@host handling (SPEC section 4); it does not check that the day exists.
CREATE OR REPLACE FUNCTION emt.is_stamp(s text) RETURNS boolean
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT s ~ '^-?[0-9]{4,}@[0-9]{3}(\.[0-9]{1,18})?$'
$$;

-- ---------------------------------------------------------------------------
-- timestamptz: the native instant type (microseconds)
-- ---------------------------------------------------------------------------

-- timestamptz -> integer nanoseconds since the Unix epoch (always a multiple of 1000).
-- Built only from immutable operations: the session time zone plays no part.
-- 'infinity' and '-infinity' are not instants and give NULL.
CREATE OR REPLACE FUNCTION emt.unix_ns(ts timestamptz) RETURNS numeric
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    -- whole days by date subtraction plus the time of day: subtracting timestamps would build a
    -- 64-bit-microsecond interval, which overflows for instants after 294247-01-10
    SELECT CASE WHEN isfinite(ts) THEN
        ((ts AT TIME ZONE 'UTC')::date - date '1970-01-01')::numeric * 86400000000000
        + trunc(extract(epoch FROM (ts AT TIME ZONE 'UTC')::time) * 1000000) * 1000
    END
$$;

-- integer nanoseconds -> timestamptz, FLOORED to the microsecond (never rounded).
-- Raises outside the range of timestamptz (4713 BC to 294276 AD).
CREATE OR REPLACE FUNCTION emt.to_timestamptz(unix_ns numeric) RETURNS timestamptz
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    s  record;
    us bigint;
BEGIN
    s := emt._split(unix_ns);
    IF s.unix_day > 2147483647 OR s.unix_day < -2147483648 THEN
        RAISE EXCEPTION 'emt: instant out of range for timestamptz' USING ERRCODE = 'datetime_field_overflow';
    END IF;
    us := s.ns_of_day / 1000;
    -- whole seconds and microseconds are added separately so that each is exact
    RETURN (timestamp '1970-01-01 00:00:00'
            + make_interval(days => s.unix_day::integer, secs => (us / 1000000)::double precision)
            + make_interval(secs => (us % 1000000)::double precision / 1000000)
           ) AT TIME ZONE 'UTC';
END
$$;

CREATE OR REPLACE FUNCTION emt.fields(
    ts timestamptz,
    OUT week_year integer, OUT day integer, OUT ns_of_day bigint, OUT weekday integer,
    OUT week integer, OUT quarter integer, OUT leap_week boolean, OUT long_year boolean,
    OUT mjd_day bigint, OUT unix_day bigint)
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT * FROM emt.fields_ns(emt.unix_ns(ts))
$$;

CREATE OR REPLACE FUNCTION emt.week_year(ts timestamptz) RETURNS integer
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).week_year $$;
CREATE OR REPLACE FUNCTION emt.day(ts timestamptz) RETURNS integer
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).day $$;
CREATE OR REPLACE FUNCTION emt.ns_of_day(ts timestamptz) RETURNS bigint
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt._split(emt.unix_ns(ts))).ns_of_day $$;
CREATE OR REPLACE FUNCTION emt.weekday(ts timestamptz) RETURNS integer
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).weekday $$;
CREATE OR REPLACE FUNCTION emt.week(ts timestamptz) RETURNS integer
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).week $$;
CREATE OR REPLACE FUNCTION emt.quarter(ts timestamptz) RETURNS integer
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).quarter $$;
CREATE OR REPLACE FUNCTION emt.leap_week(ts timestamptz) RETURNS boolean
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).leap_week $$;
CREATE OR REPLACE FUNCTION emt.long_year(ts timestamptz) RETURNS boolean
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt.fields_ns(emt.unix_ns(ts))).long_year $$;
CREATE OR REPLACE FUNCTION emt.mjd_day(ts timestamptz) RETURNS bigint
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT (emt._split(emt.unix_ns(ts))).unix_day + 40587 $$;

CREATE OR REPLACE FUNCTION emt.stamp(ts timestamptz, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(emt.unix_ns(ts), digits, '@') $$;
CREATE OR REPLACE FUNCTION emt.date(ts timestamptz) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(emt.unix_ns(ts), 0, '@') $$;
CREATE OR REPLACE FUNCTION emt.restricted(ts timestamptz, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(emt.unix_ns(ts), digits, 'emt') $$;
CREATE OR REPLACE FUNCTION emt.url(ts timestamptz, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt._stamp(emt.unix_ns(ts), digits, '%40') $$;
CREATE OR REPLACE FUNCTION emt.short(ts timestamptz, digits integer DEFAULT 3) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt.short_ns(emt.unix_ns(ts), digits) $$;
CREATE OR REPLACE FUNCTION emt.time(ts timestamptz, digits integer DEFAULT 3) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt.time_ns(emt.unix_ns(ts), digits) $$;
CREATE OR REPLACE FUNCTION emt.clock(ts timestamptz, digits integer DEFAULT 3) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt.clock_ns(emt.unix_ns(ts), digits) $$;
CREATE OR REPLACE FUNCTION emt.mjd(ts timestamptz, digits integer DEFAULT 5) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt.mjd_ns(emt.unix_ns(ts), digits) $$;

-- Parsers returning timestamptz. The same rule at the type's own resolution: the earliest
-- MICROSECOND inside the interval the string names, or the floor of its start if the interval
-- holds none (13 or more digits). So emt.stamp(emt.parse(s), p) = s whenever p <= 10, and
-- emt.parse(emt.stamp(ts, 11)) = ts exactly for every timestamptz.
CREATE OR REPLACE FUNCTION emt.parse(s text) RETURNS timestamptz
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    us numeric := emt._try_parse(s, 86400000000);
BEGIN
    IF us IS NULL THEN
        RAISE EXCEPTION 'emt: not a valid Earth Metric Time string: "%"', s USING ERRCODE = 'invalid_datetime_format';
    END IF;
    RETURN emt.to_timestamptz(us * 1000);
END
$$;
CREATE OR REPLACE FUNCTION emt.parse_url(s text) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt.parse(regexp_replace(s, '%40', '@')) $$;

CREATE OR REPLACE FUNCTION emt.make(week_year integer, day integer, ns_of_day bigint DEFAULT 0) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$ SELECT emt.to_timestamptz(emt.make_ns(week_year, day, ns_of_day)) $$;

CREATE OR REPLACE FUNCTION emt.plus_years(ts timestamptz, n integer, strict boolean DEFAULT false) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt.to_timestamptz(emt.plus_years_ns(emt.unix_ns(ts), n, strict))
$$;

-- An interval as a duration. Days count as exactly 86 400 s; an interval with months or
-- years has no fixed length and is refused.
CREATE OR REPLACE FUNCTION emt.duration(d interval, unit text DEFAULT 'd', digits integer DEFAULT 3) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
BEGIN
    IF NOT isfinite(d) OR extract(year FROM d) <> 0 OR extract(month FROM d) <> 0 THEN
        RAISE EXCEPTION 'emt: an interval with months or years has no fixed length' USING ERRCODE = 'invalid_parameter_value';
    END IF;
    RETURN emt.duration_ns(trunc(extract(epoch FROM d) * 1000000) * 1000, unit, digits);
END
$$;

-- Written durations. The parser proper: the magnitude in units of which a day holds per_day,
-- by the same rule as for instants (smallest magnitude inside the written interval, else
-- truncated toward zero), then the sign. NULL when the string is not a valid duration.
CREATE OR REPLACE FUNCTION emt._try_parse_duration(s text, per_day numeric) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    m text[];
    f text;
    r numeric;
BEGIN
    m := regexp_match(s, U&'^(-?)([0-9]+)(?:\\.([0-9]{1,18}))?(d|md|ud|\00B5d)$');
    IF m IS NULL OR (length(m[2]) > 1 AND left(m[2], 1) = '0') THEN
        RETURN NULL;
    END IF;
    f := coalesce(m[3], '');
    r := emt._earliest((m[2] || f)::numeric,
                       emt._pow10(length(f) + CASE m[4] WHEN 'd' THEN 0 WHEN 'md' THEN 3 ELSE 6 END), per_day);
    RETURN CASE WHEN m[1] = '-' THEN -r ELSE r END;
END
$$;

-- '0.0625d', '62.5md', '10ud', '-1.5d' -> signed integer nanoseconds. Strict: no whitespace, no
-- leading zeros beyond a single 0, at most 18 fraction digits. emt.duration_ns(emt.parse_duration_ns(s))
-- gives s back, and 14 fraction digits of a day carry a nanosecond duration exactly.
CREATE OR REPLACE FUNCTION emt.parse_duration_ns(s text) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    r numeric := emt._try_parse_duration(s, 86400000000000);
BEGIN
    IF r IS NULL THEN
        RAISE EXCEPTION 'emt: not an Earth Metric Time duration: "%"', s USING ERRCODE = 'invalid_datetime_format';
    END IF;
    RETURN r;
END
$$;

-- A written duration as an interval of hours, minutes and seconds only (no days or months, so
-- adding it to a timestamptz never depends on the time zone). The same rule at the type's own
-- resolution: the smallest MICROSECOND magnitude inside the written interval, else truncated
-- toward zero. Use emt.parse_duration_ns for the exact nanoseconds.
CREATE OR REPLACE FUNCTION emt.parse_duration(s text) RETURNS interval
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    us numeric := emt._try_parse_duration(s, 86400000000);
    h  numeric;
BEGIN
    IF us IS NULL THEN
        RAISE EXCEPTION 'emt: not an Earth Metric Time duration: "%"', s USING ERRCODE = 'invalid_datetime_format';
    END IF;
    h := trunc(us / 3600000000);
    IF abs(h) > 2147483647 THEN
        RAISE EXCEPTION 'emt: duration out of range for interval: "%"', s USING ERRCODE = 'datetime_field_overflow';
    END IF;
    -- hours and the remainder are added separately so that each is exact in double precision
    RETURN make_interval(hours => h::integer)
         + make_interval(secs => (trunc((us - h * 3600000000) / 1000000))::double precision)
         + make_interval(secs => ((us - h * 3600000000) % 1000000)::double precision / 1000000);
END
$$;

-- English spoken form of a three-digit time: 534 -> 'five thirty-four E M T' (optional in the
-- specification). emt.spoken takes millidays 0-999; emt.spoken_time speaks a timestamptz.
CREATE OR REPLACE FUNCTION emt.spoken(millidays integer) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE AS $$
DECLARE
    ones constant text[] := ARRAY['zero','one','two','three','four','five','six','seven','eight','nine','ten','eleven',
                                  'twelve','thirteen','fourteen','fifteen','sixteen','seventeen','eighteen','nineteen'];
    tens constant text[] := ARRAY['', '', 'twenty','thirty','forty','fifty','sixty','seventy','eighty','ninety'];
    h integer;
    r integer;
BEGIN
    IF millidays < 0 OR millidays > 999 THEN
        RAISE EXCEPTION 'emt: millidays out of range: %', millidays USING ERRCODE = 'invalid_parameter_value';
    END IF;
    h := millidays / 100;
    r := millidays % 100;
    RETURN ones[h + 1] || ' ' ||
        CASE WHEN r = 0  THEN 'hundred'
             WHEN r < 10 THEN 'oh ' || ones[r + 1]
             WHEN r < 20 THEN ones[r + 1]
             ELSE tens[r / 10 + 1] || CASE WHEN r % 10 > 0 THEN '-' || ones[r % 10 + 1] ELSE '' END
        END || ' E M T';
END
$$;

CREATE OR REPLACE FUNCTION emt.spoken_time(ts timestamptz) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
    SELECT emt.spoken(((emt._split(emt.unix_ns(ts))).ns_of_day / 86400000000)::integer)
$$;

-- The current transaction time as a stamp. STABLE, not immutable: it reads the clock.
CREATE OR REPLACE FUNCTION emt.now(digits integer DEFAULT 5) RETURNS text
LANGUAGE sql STABLE STRICT PARALLEL SAFE AS $$ SELECT emt.stamp(transaction_timestamp(), digits) $$;

COMMENT ON SCHEMA emt IS 'Earth Metric Time 1.0-draft5: https://earthmetrictime.com';

COMMIT;
