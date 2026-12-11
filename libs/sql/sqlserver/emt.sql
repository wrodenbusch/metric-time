-- SPDX-License-Identifier: MIT OR Apache-2.0
-- emt-sql 0.1.0 -- Earth Metric Time for Microsoft SQL Server (2016 or later; tested on 2022).
-- Implements specification 1.0 draft 7. https://earthmetrictime.org
--
--   sqlcmd -b -I -d mydb -i emt.sql
--
-- Creates the schema [emt] (if it does not exist) with scalar functions.
--
-- * Every function except emt.now() is deterministic, precise and WITH SCHEMABINDING, so it can
--   be used in PERSISTED computed columns, indexes on them and CHECK constraints.
-- * Exact integer arithmetic only (bigint and decimal(38,0)); no float anywhere.
-- * Two families:
--     emt.xxx(datetimeoffset(7), ...)  the native instant type, 100 ns resolution. A datetime2
--                                      argument converts implicitly and is READ AS UTC.
--     emt.xxx_ns(decimal(38,0), ...)   integer nanoseconds since 1970-01-01T00:00:00Z.
-- * The year number is the ISO 8601 week-numbering year, so it is always called week_year.
--   There is deliberately no emt.year(). Days, weeks, weekdays and quarters count from 0 in the
--   arithmetic fields (week, weekday, quarter); the display labels of SPEC section 3a count from 1
--   (iso_week, iso_weekday, quarter_number, week_of_quarter).
-- * T-SQL has no default arguments worth using and no overloading: pass the number of digits.
-- * Invalid input: scalar functions cannot THROW, so the strict functions (emt.parse_ns, ...)
--   fail with error 245, "Conversion failed when converting the nvarchar value
--   'emt: <reason>' to data type int". Outside TRY...CATCH that error aborts the whole batch,
--   not just the statement. Every strict parser has a try_ twin that returns NULL.
-- * NULL in, NULL out.
-- * Draft 7: durations also in decidays (dd) and centidays (cd); the unit sizes as
--   emt.unit_ns('cd' or 'CENTIDAY') and the table emt.units(); durations in words
--   (emt.duration_words_ns: '2 centi', '2 centidays'; emt.parse_duration_words_ns); moons
--   (emt.moon, emt.day_of_moon, words style 'moon': 'moon 13, day 11, 2026').
--
-- Re-running the script drops and recreates its own functions -- only the names in the list
-- below; anything else in schema emt is left alone (SQL Server does not allow altering a
-- function that other schema-bound functions reference). If a computed column, index,
-- constraint or function of yours depends on them, the script stops with a clear message
-- and drops nothing more; remove the dependency first.
--
-- Privileges: installing needs CREATE FUNCTION in the database and ALTER on schema emt (or
-- CREATE SCHEMA the first time); callers need EXECUTE, e.g. GRANT EXECUTE ON SCHEMA::emt TO role.

SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
IF SCHEMA_ID(N'emt') IS NULL EXEC (N'CREATE SCHEMA emt');
GO
-- the functions this script creates; nothing else in schema emt is ever dropped
DECLARE @own TABLE (name sysname COLLATE Latin1_General_BIN2 PRIMARY KEY);
INSERT @own (name) VALUES
    (N'_fail'),
    (N'_fdiv'),
    (N'_fmod'),
    (N'_pow10'),
    (N'_check_digits'),
    (N'_unix_day'),
    (N'_ns_of_day'),
    (N'_frac_digits'),
    (N'_civil_year'),
    (N'_year_start'),
    (N'_check_year'),
    (N'year_start'),
    (N'year_length'),
    (N'is_long_year'),
    (N'_week_year_of_day'),
    (N'unix_day_ns'),
    (N'ns_of_day_ns'),
    (N'mjd_day_ns'),
    (N'weekday_ns'),
    (N'week_year_ns'),
    (N'day_ns'),
    (N'week_ns'),
    (N'quarter_ns'),
    (N'leap_week_ns'),
    (N'long_year_ns'),
    (N'make_ns'),
    (N'plus_years_ns'),
    (N'_fmt_year'),
    (N'_stamp'),
    (N'stamp_ns'),
    (N'date_ns'),
    (N'restricted_ns'),
    (N'url_ns'),
    (N'short_ns'),
    (N'format_time_of_day'),
    (N'time_ns'),
    (N'clock_ns'),
    (N'mjd_ns'),
    (N'duration_ns'),
    (N'spoken'),
    (N'_ndigits'),
    (N'_frac_units'),
    (N'_try_parse'),
    (N'try_parse_ns'),
    (N'parse_ns'),
    (N'_unurl'),
    (N'try_parse_url_ns'),
    (N'parse_url_ns'),
    (N'is_valid'),
    (N'is_stamp'),
    (N'try_parse_time'),
    (N'parse_time'),
    (N'try_parse_duration_ns'),
    (N'parse_duration_ns'),
    (N'unix_ns'),
    (N'try_to_datetimeoffset'),
    (N'to_datetimeoffset'),
    (N'week_year'),
    (N'day'),
    (N'ns_of_day'),
    (N'weekday'),
    (N'week'),
    (N'quarter'),
    (N'leap_week'),
    (N'long_year'),
    (N'mjd_day'),
    (N'stamp'),
    (N'date'),
    (N'restricted'),
    (N'url'),
    (N'short'),
    (N'time'),
    (N'clock'),
    (N'mjd'),
    (N'spoken_time'),
    (N'try_parse'),
    (N'parse'),
    (N'try_parse_url'),
    (N'parse_url'),
    (N'make'),
    (N'plus_years'),
    (N'_is'),
    (N'_lit'),
    (N'_weekday_name'),
    (N'ordinal'),
    (N'iso_week_ns'),
    (N'iso_weekday_ns'),
    (N'quarter_number_ns'),
    (N'week_of_quarter_ns'),
    (N'weekday_name_ns'),
    (N'_words'),
    (N'words_ns'),
    (N'_weekday_at'),
    (N'_year_tail'),
    (N'_try_parse_words'),
    (N'try_parse_words_ns'),
    (N'parse_words_ns'),
    (N'nth_weekday_of_quarter'),
    (N'nth_weekday_of_year'),
    (N'next_quarterly_ns'),
    (N'iso_week'),
    (N'iso_weekday'),
    (N'quarter_number'),
    (N'week_of_quarter'),
    (N'weekday_name'),
    (N'words'),
    (N'try_parse_words'),
    (N'parse_words'),
    (N'next_quarterly'),
    (N'moon_ns'),
    (N'day_of_moon_ns'),
    (N'moon'),
    (N'day_of_moon'),
    (N'unit_ns'),
    (N'units'),
    (N'duration_words_ns'),
    (N'try_parse_duration_words_ns'),
    (N'parse_duration_words_ns'),
    (N'now');
-- refuse before dropping anything if an object that is not one of these functions depends on one
-- (a computed column, CHECK constraint, view or function of yours)
DECLARE @dependent nvarchar(600) = (
    SELECT TOP (1) QUOTENAME(OBJECT_SCHEMA_NAME(d.referencing_id)) + N'.' + QUOTENAME(OBJECT_NAME(d.referencing_id))
    FROM sys.sql_expression_dependencies d
    JOIN sys.objects o ON o.object_id = d.referenced_id AND o.schema_id = SCHEMA_ID(N'emt')
    JOIN @own w ON w.name = o.name COLLATE Latin1_General_BIN2
    WHERE NOT (OBJECT_SCHEMA_NAME(d.referencing_id) = N'emt'
               AND OBJECT_NAME(d.referencing_id) COLLATE Latin1_General_BIN2 IN (SELECT name FROM @own)));
IF @dependent IS NOT NULL
BEGIN
    SET @dependent = N'emt: nothing was changed: ' + @dependent + N' depends on the emt functions (a computed column, constraint or function of yours). Drop it first, then run this script again.';
    THROW 50000, @dependent, 1;
END;
DECLARE @pass int = 0, @name sysname, @sql nvarchar(400);
WHILE @pass < 60 AND EXISTS (SELECT 1 FROM sys.objects o JOIN @own w ON w.name = o.name COLLATE Latin1_General_BIN2
                             WHERE o.schema_id = SCHEMA_ID(N'emt') AND o.type IN ('FN', 'IF', 'TF'))
BEGIN
    SET @pass += 1;
    DECLARE c CURSOR LOCAL STATIC FOR
        SELECT o.name FROM sys.objects o JOIN @own w ON w.name = o.name COLLATE Latin1_General_BIN2
        WHERE o.schema_id = SCHEMA_ID(N'emt') AND o.type IN ('FN', 'IF', 'TF');
    OPEN c;
    FETCH NEXT FROM c INTO @name;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        BEGIN TRY
            SET @sql = N'DROP FUNCTION emt.' + QUOTENAME(@name);
            EXEC (@sql);
        END TRY
        BEGIN CATCH
            SET @sql = NULL;    -- still referenced by another emt function: a later pass removes it
        END CATCH;
        FETCH NEXT FROM c INTO @name;
    END;
    CLOSE c;
    DEALLOCATE c;
END;
IF EXISTS (SELECT 1 FROM sys.objects o JOIN @own w ON w.name = o.name COLLATE Latin1_General_BIN2
           WHERE o.schema_id = SCHEMA_ID(N'emt') AND o.type IN ('FN', 'IF', 'TF'))
    THROW 50000, 'emt: cannot replace the existing emt functions: a computed column, index, constraint or function of yours still depends on them. Drop those first, then run this script again.', 1;
IF EXISTS (SELECT 1 FROM sys.objects o JOIN @own w ON w.name = o.name COLLATE Latin1_General_BIN2
           WHERE o.schema_id = SCHEMA_ID(N'emt'))
    THROW 50000, 'emt: schema emt already holds an object (not a function) with the name of one of these functions; rename or drop it, then run this script again.', 1;
GO

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------

-- Scalar functions cannot THROW. This stops the statement with error 245 and the message inside.
CREATE FUNCTION emt._fail(@message nvarchar(400)) RETURNS int
WITH SCHEMABINDING AS
BEGIN
    RETURN CAST(@message AS int);
END;
GO

-- FLOOR division and modulo (T-SQL's / and % truncate toward zero); @b > 0
CREATE FUNCTION emt._fdiv(@a bigint, @b bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r bigint = @a % @b;
    IF @r < 0 SET @r += @b;
    RETURN (@a - @r) / @b;
END;
GO
CREATE FUNCTION emt._fmod(@a bigint, @b bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r bigint = @a % @b;
    IF @r < 0 SET @r += @b;
    RETURN @r;
END;
GO

-- 10^p as a decimal, built from text so that no floating point is involved (p <= 37)
CREATE FUNCTION emt._pow10(@p int) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CAST('1' + REPLICATE('0', @p) AS decimal(38, 0));
END;
GO

CREATE FUNCTION emt._check_digits(@digits int, @min int) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    IF @digits < @min OR @digits > 18
        RETURN emt._fail(N'emt: the number of fraction digits must be between ' + CAST(@min AS nvarchar(4)) + N' and 18, not ' + CAST(@digits AS nvarchar(12)));
    RETURN @digits;
END;
GO

-- nanoseconds -> unix day and nanoseconds of day (floor division by 86 400 000 000 000)
CREATE FUNCTION emt._unix_day(@unix_ns decimal(38, 0)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day decimal(38, 0) = 86400000000000;
    DECLARE @r decimal(38, 0) = @unix_ns % @per_day;
    IF @r < 0 SET @r += @per_day;
    IF ABS(@unix_ns) >= 31600000000000000000000000
        RETURN emt._fail(N'emt: instant out of range: ' + CAST(@unix_ns AS nvarchar(40)));
    RETURN CAST((@unix_ns - @r) / @per_day AS bigint);    -- an exact division
END;
GO
CREATE FUNCTION emt._ns_of_day(@unix_ns decimal(38, 0)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day decimal(38, 0) = 86400000000000;
    DECLARE @r decimal(38, 0) = @unix_ns % @per_day;
    IF @r < 0 SET @r += @per_day;
    RETURN CAST(@r AS bigint);
END;
GO

-- The first @p decimal digits of @num / @den (0 <= @num < @den), by long division in bigint.
CREATE FUNCTION emt._frac_digits(@num bigint, @den bigint, @p int) RETURNS varchar(40)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @out varchar(40) = '', @d bigint, @i int = 0;
    WHILE @i < @p
    BEGIN
        SET @num = @num * 10;
        SET @d = @num / @den;
        SET @out = @out + CHAR(48 + @d);
        SET @num = @num - @d * @den;
        SET @i += 1;
    END;
    RETURN @out;
END;
GO

-- ---------------------------------------------------------------------------
-- calendar
-- ---------------------------------------------------------------------------

-- proleptic Gregorian year containing a unix day
CREATE FUNCTION emt._civil_year(@unix_day bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @z bigint = @unix_day + 719468;
    DECLARE @era bigint = emt._fdiv(@z, 146097);
    DECLARE @doe bigint = @z - @era * 146097;
    DECLARE @yoe bigint = (@doe - @doe / 1460 + @doe / 36524 - @doe / 146096) / 365;
    DECLARE @doy bigint = @doe - (365 * @yoe + @yoe / 4 - @yoe / 100);
    RETURN @yoe + @era * 400 + CASE WHEN (5 * @doy + 2) / 153 >= 10 THEN 1 ELSE 0 END;
END;
GO

CREATE FUNCTION emt._year_start(@week_year bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @yy bigint = @week_year - 1;          -- January belongs to the previous March-based year
    DECLARE @era bigint = emt._fdiv(@yy, 400);
    DECLARE @yoe bigint = @yy - @era * 400;
    DECLARE @jan4 bigint = @era * 146097 + @yoe * 365 + @yoe / 4 - @yoe / 100 + 309 - 719468;
    RETURN @jan4 - emt._fmod(@jan4 + 3, 7);
END;
GO

CREATE FUNCTION emt._check_year(@week_year bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    IF @week_year > 999999999 OR @week_year < -999999999
        RETURN emt._fail(N'emt: week_year out of range: ' + CAST(@week_year AS nvarchar(24)));
    RETURN @week_year;
END;
GO

-- Unix day of day 0 of a week-year: the Monday of the week containing 4 January.
CREATE FUNCTION emt.year_start(@week_year bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._year_start(emt._check_year(@week_year));
END;
GO
-- 364 or 371
CREATE FUNCTION emt.year_length(@week_year bigint) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CAST(emt._year_start(emt._check_year(@week_year) + 1) - emt._year_start(@week_year) AS int);
END;
GO
CREATE FUNCTION emt.is_long_year(@week_year bigint) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CASE WHEN emt.year_length(@week_year) = 371 THEN 1 ELSE 0 END;
END;
GO

-- week-year of a unix day: the Gregorian year of that week's Thursday
CREATE FUNCTION emt._week_year_of_day(@unix_day bigint) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._civil_year(@unix_day - emt._fmod(@unix_day + 3, 7) + 3);
END;
GO

-- fields of an instant given as nanoseconds
CREATE FUNCTION emt.unix_day_ns(@unix_ns decimal(38, 0)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._unix_day(@unix_ns);
END;
GO
CREATE FUNCTION emt.ns_of_day_ns(@unix_ns decimal(38, 0)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._ns_of_day(@unix_ns);
END;
GO
CREATE FUNCTION emt.mjd_day_ns(@unix_ns decimal(38, 0)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._unix_day(@unix_ns) + 40587;
END;
GO
-- 0 = Monday ... 6 = Sunday
CREATE FUNCTION emt.weekday_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CAST(emt._fmod(emt._unix_day(@unix_ns) + 3, 7) AS int);
END;
GO
CREATE FUNCTION emt.week_year_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CAST(emt._week_year_of_day(emt._unix_day(@unix_ns)) AS int);
END;
GO
CREATE FUNCTION emt.day_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @d bigint = emt._unix_day(@unix_ns);
    RETURN CAST(@d - emt._year_start(emt._week_year_of_day(@d)) AS int);
END;
GO
CREATE FUNCTION emt.week_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.day_ns(@unix_ns) / 7;
END;
GO
-- 0-3; 4 means the leap week (days 364-370), which belongs to no quarter
CREATE FUNCTION emt.quarter_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.day_ns(@unix_ns) / 91;
END;
GO
CREATE FUNCTION emt.leap_week_ns(@unix_ns decimal(38, 0)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CASE WHEN emt.day_ns(@unix_ns) >= 364 THEN 1 ELSE 0 END;
END;
GO
CREATE FUNCTION emt.long_year_ns(@unix_ns decimal(38, 0)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @wy bigint = emt._week_year_of_day(emt._unix_day(@unix_ns));
    RETURN CASE WHEN emt._year_start(@wy + 1) - emt._year_start(@wy) = 371 THEN 1 ELSE 0 END;
END;
GO

-- (week_year, day, ns_of_day) -> nanoseconds since the Unix epoch
CREATE FUNCTION emt.make_ns(@week_year int, @day int, @ns_of_day bigint) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    IF @day < 0 OR @day >= emt.year_length(@week_year)
        RETURN emt._fail(N'emt: day ' + CAST(@day AS nvarchar(12)) + N' does not exist in week-year ' + CAST(@week_year AS nvarchar(12)));
    IF @ns_of_day < 0 OR @ns_of_day >= @per_day
        RETURN emt._fail(N'emt: time of day out of range: ' + CAST(@ns_of_day AS nvarchar(24)));
    RETURN CAST(emt._year_start(@week_year) + @day AS decimal(38, 0)) * @per_day + @ns_of_day;
END;
GO

-- Same day number @years week-years on. A leap-week day (364-370) landing in a short year
-- clamps to day 363, or fails when @strict = 1.
CREATE FUNCTION emt.plus_years_ns(@unix_ns decimal(38, 0), @years int, @strict bit) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @d bigint = emt._unix_day(@unix_ns);
    DECLARE @wy bigint = emt._week_year_of_day(@d);
    DECLARE @day bigint = @d - emt._year_start(@wy);
    DECLARE @y bigint = emt._check_year(@wy + @years);
    IF @day >= emt._year_start(@y + 1) - emt._year_start(@y)
    BEGIN
        IF @strict = 1
            RETURN emt._fail(N'emt: day ' + CAST(@day AS nvarchar(12)) + N' does not exist in week-year ' + CAST(@y AS nvarchar(24)));
        SET @day = 363;
    END;
    RETURN CAST(emt._year_start(@y) + @day AS decimal(38, 0)) * @per_day + emt._ns_of_day(@unix_ns);
END;
GO

-- ---------------------------------------------------------------------------
-- formatting (fractions are TRUNCATED, never rounded)
-- ---------------------------------------------------------------------------

CREATE FUNCTION emt._fmt_year(@y bigint) RETURNS varchar(24)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @a varchar(20) = CAST(ABS(@y) AS varchar(20));
    IF LEN(@a) < 4 SET @a = RIGHT('000' + @a, 4);
    RETURN CASE WHEN @y < 0 THEN '-' ELSE '' END + @a;
END;
GO

CREATE FUNCTION emt._stamp(@unix_ns decimal(38, 0), @digits int, @sep varchar(3)) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @p int = emt._check_digits(@digits, 0);
    DECLARE @d bigint = emt._unix_day(@unix_ns);
    DECLARE @wy bigint = emt._week_year_of_day(@d);
    DECLARE @day bigint = @d - emt._year_start(@wy);
    RETURN emt._fmt_year(@wy) + @sep + RIGHT('00' + CAST(@day AS varchar(3)), 3)
         + CASE WHEN @p > 0 THEN '.' + emt._frac_digits(emt._ns_of_day(@unix_ns), @per_day, @p) ELSE '' END;
END;
GO

-- '2026@346.53412'; 0 digits gives the date alone
CREATE FUNCTION emt.stamp_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._stamp(@unix_ns, @digits, '@');
END;
GO
-- '2026@346'
CREATE FUNCTION emt.date_ns(@unix_ns decimal(38, 0)) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._stamp(@unix_ns, 0, '@');
END;
GO
-- '2026emt346.53412': the one fallback where '@' is not allowed
CREATE FUNCTION emt.restricted_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._stamp(@unix_ns, @digits, 'emt');
END;
GO
-- '2026%40346.53412': inside a URL path or query
CREATE FUNCTION emt.url_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._stamp(@unix_ns, @digits, '%40');
END;
GO
-- '@346.534': DISPLAY ONLY (week-year implied). Never store it; it cannot be parsed.
CREATE FUNCTION emt.short_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @p int = emt._check_digits(@digits, 0);
    RETURN '@' + RIGHT('00' + CAST(emt.day_ns(@unix_ns) AS varchar(3)), 3)
         + CASE WHEN @p > 0 THEN '.' + emt._frac_digits(emt._ns_of_day(@unix_ns), @per_day, @p) ELSE '' END;
END;
GO
-- nanoseconds of day -> '534emt' / '534.12emt' (at least 3 digits)
CREATE FUNCTION emt.format_time_of_day(@ns_of_day bigint, @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @p int = emt._check_digits(@digits, 3);
    DECLARE @d varchar(40);
    IF @ns_of_day < 0 OR @ns_of_day >= @per_day
        RETURN emt._fail(N'emt: time of day out of range: ' + CAST(@ns_of_day AS nvarchar(24)));
    SET @d = emt._frac_digits(@ns_of_day, @per_day, @p);
    RETURN LEFT(@d, 3) + CASE WHEN @p > 3 THEN '.' + SUBSTRING(@d, 4, 40) ELSE '' END + 'emt';
END;
GO
CREATE FUNCTION emt.time_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.format_time_of_day(emt._ns_of_day(@unix_ns), @digits);
END;
GO
-- '.534': clock faces only
CREATE FUNCTION emt.clock_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    RETURN '.' + emt._frac_digits(emt._ns_of_day(@unix_ns), @per_day, emt._check_digits(@digits, 1));
END;
GO
-- 'mjd61384.53412': the true Modified Julian Date, truncated toward minus infinity
CREATE FUNCTION emt.mjd_ns(@unix_ns decimal(38, 0), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @p int = emt._check_digits(@digits, 0);
    DECLARE @whole bigint = emt._unix_day(@unix_ns) + 40587;
    DECLARE @frac varchar(40) = emt._frac_digits(emt._ns_of_day(@unix_ns), @per_day, @p);
    DECLARE @sign varchar(1) = '';
    IF @whole < 0
    BEGIN
        -- the value is whole + 0.frac with whole negative: write its magnitude
        SET @sign = '-';
        SET @whole = -@whole;
        IF @frac LIKE '%[1-9]%'
        BEGIN
            SET @whole -= 1;
            SET @frac = RIGHT(REPLICATE('0', @p) + CAST(CAST(emt._pow10(@p) AS bigint) - CAST(@frac AS bigint) AS varchar(20)), @p);
        END;
    END;
    RETURN 'mjd' + @sign + CAST(@whole AS varchar(20)) + CASE WHEN @p > 0 THEN '.' + @frac ELSE '' END;
END;
GO

-- Decimal days ('0.062d'), decidays ('dd'), centidays ('cd'), millidays ('62.500md') or microdays
-- ('ud'); truncated toward zero.
CREATE FUNCTION emt.duration_ns(@ns decimal(38, 0), @unit nvarchar(2), @digits int) RETURNS varchar(80)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day decimal(38, 0) = 86400000000000, @den bigint = 86400000000000;
    DECLARE @p int = emt._check_digits(@digits, 0);
    -- compared by code point: a variable does not keep a COLLATE clause, and the default
    -- collation would accept 'D' or 'MD'
    DECLARE @ulen int = DATALENGTH(@unit) / 2, @c1 int = UNICODE(SUBSTRING(@unit, 1, 1)), @c2 int = UNICODE(SUBSTRING(@unit, 2, 1));
    DECLARE @shift int = CASE WHEN @ulen = 1 AND @c1 = 100 THEN 0
                              WHEN @ulen = 2 AND @c1 = 100 AND @c2 = 100 THEN 1
                              WHEN @ulen = 2 AND @c1 = 99 AND @c2 = 100 THEN 2
                              WHEN @ulen = 2 AND @c1 = 109 AND @c2 = 100 THEN 3
                              WHEN @ulen = 2 AND (@c1 = 117 OR @c1 = 181) AND @c2 = 100 THEN 6 END;
    DECLARE @a decimal(38, 0) = ABS(@ns);
    DECLARE @r decimal(38, 0) = @a % @per_day;
    DECLARE @digs varchar(40), @whole varchar(60), @frac varchar(40);
    IF @shift IS NULL
        RETURN emt._fail(N'emt: unknown duration unit (use d, dd, cd, md or ud): ' + @unit);
    -- the decimal expansion of the part-day; its first @shift digits belong to the whole part
    SET @digs = emt._frac_digits(CAST(@r AS bigint), @den, @shift + @p);
    SET @whole = CAST(CAST((@a - @r) / @per_day AS decimal(38, 0)) AS varchar(40)) + LEFT(@digs, @shift);
    WHILE LEN(@whole) > 1 AND LEFT(@whole, 1) = '0' SET @whole = SUBSTRING(@whole, 2, 60);
    SET @frac = SUBSTRING(@digs, @shift + 1, 40);
    RETURN CASE WHEN @ns < 0 AND (@whole + @frac) LIKE '%[1-9]%' THEN '-' ELSE '' END + @whole
         + CASE WHEN @p > 0 THEN '.' + @frac ELSE '' END
         + CASE @shift WHEN 0 THEN 'd' WHEN 1 THEN 'dd' WHEN 2 THEN 'cd' WHEN 3 THEN 'md' ELSE 'ud' END;
END;
GO

-- English spoken form of a three-digit time: 534 -> 'five thirty-four E M T' (millidays 0-999)
CREATE FUNCTION emt.spoken(@millidays int) RETURNS varchar(40)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @h int = @millidays / 100, @r int = @millidays % 100;
    IF @millidays < 0 OR @millidays > 999
        RETURN CAST(emt._fail(N'emt: millidays out of range: ' + CAST(@millidays AS nvarchar(12))) AS varchar(40));
    RETURN CHOOSE(@h + 1, 'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine') + ' '
         + CASE WHEN @r = 0 THEN 'hundred'
                WHEN @r < 10 THEN 'oh ' + CHOOSE(@r, 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine')
                WHEN @r < 20 THEN CHOOSE(@r - 9, 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen')
                ELSE CHOOSE(@r / 10 - 1, 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety')
                     + CASE WHEN @r % 10 > 0 THEN '-' + CHOOSE(@r % 10, 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine') ELSE '' END
           END + ' E M T';
END;
GO

-- ---------------------------------------------------------------------------
-- parsing (strict). T-SQL has no regular expressions: the parsers read the string character
-- by character and compare code points, so collation, case-insensitivity, trailing-space
-- padding and non-ASCII digits cannot let anything through.
-- ---------------------------------------------------------------------------

-- number of consecutive ASCII digits in @s starting at position @i
CREATE FUNCTION emt._ndigits(@s nvarchar(200), @i int) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @n int = 0, @c int;
    WHILE 1 = 1
    BEGIN
        SET @c = UNICODE(SUBSTRING(@s, @i + @n, 1));
        IF @c IS NULL OR @c < 48 OR @c > 57 BREAK;
        SET @n += 1;
    END;
    RETURN @n;
END;
GO

-- Fraction digits of a day -> whole units of which a day holds @per_day (86400000000000 for
-- nanoseconds, 864000000000 for 100 ns ticks, or the nanoseconds in a milliday / microday).
-- @mirror = 0: the earliest unit inside the interval [0.digits, 0.digits + 10^-len) day, or the
--              floor of its start if the interval is narrower than a unit and holds none.
-- @mirror = 1: the same for the mirrored interval of a negative day count: the magnitude m such
--              that -m is the earliest unit inside [-0.digits, -0.digits + 10^-len).
CREATE FUNCTION emt._frac_units(@digits varchar(18), @per_day bigint, @mirror bit) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @scale decimal(38, 0), @prod decimal(38, 0), @r decimal(38, 0), @q bigint;
    IF @digits = '' RETURN 0;
    SET @scale = emt._pow10(LEN(@digits));
    SET @prod = CAST(@digits AS decimal(38, 0)) * @per_day;      -- below 8.64e31: fits
    SET @r = @prod % @scale;
    SET @q = CAST((@prod - @r) / @scale AS bigint);              -- an exact division
    IF @r = 0 RETURN @q;
    IF @mirror = 0 RETURN @q + CASE WHEN @scale - @r < @per_day THEN 1 ELSE 0 END;
    RETURN @q + CASE WHEN @r < @per_day THEN 0 ELSE 1 END;
END;
GO

-- The parser proper, at a chosen resolution: units since the Unix epoch, or NULL when the
-- string is not valid. Stamp ('2026@346.534'), restricted form ('2026emt346.534') or day count
-- ('mjd61384.534', 'MJD 61384.534').
CREATE FUNCTION emt._try_parse(@s nvarchar(200), @per_day bigint) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @len int = DATALENGTH(@s) / 2, @i int = 1, @neg bit = 0, @c int;
    DECLARE @nd int, @nf int, @f varchar(18) = '', @n bigint, @y bigint, @d bigint;
    IF @len < 4 OR @len > 40 RETURN NULL;
    SET @c = UNICODE(SUBSTRING(@s, 1, 1));

    IF @c = 109 OR @c = 77          -- 'm' or 'M': a day count
    BEGIN
        IF SUBSTRING(@s, 1, 3) COLLATE Latin1_General_BIN2 = N'mjd'
            SET @i = 4
        ELSE IF SUBSTRING(@s, 1, 3) COLLATE Latin1_General_BIN2 = N'MJD'
            SET @i = CASE WHEN UNICODE(SUBSTRING(@s, 4, 1)) = 32 THEN 5 ELSE 4 END
        ELSE
            RETURN NULL;
        IF UNICODE(SUBSTRING(@s, @i, 1)) = 45 BEGIN SET @neg = 1; SET @i += 1; END;
        SET @nd = emt._ndigits(@s, @i);
        IF @nd < 1 OR @nd > 12 RETURN NULL;
        IF @nd > 1 AND UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;        -- canonical: no leading zeros
        SET @n = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(12)) AS bigint);
        SET @i += @nd;
        IF @i <= @len
        BEGIN
            IF UNICODE(SUBSTRING(@s, @i, 1)) <> 46 RETURN NULL;
            SET @nf = emt._ndigits(@s, @i + 1);
            IF @nf < 1 OR @nf > 18 OR @i + @nf <> @len RETURN NULL;
            SET @f = CAST(SUBSTRING(@s, @i + 1, @nf) AS varchar(18));
        END;
        IF @neg = 0
            RETURN CAST(@n - 40587 AS decimal(38, 0)) * @per_day + emt._frac_units(@f, @per_day, 0);
        IF @n = 0 AND @f NOT LIKE '%[1-9]%' RETURN NULL;                      -- no negative zero
        RETURN CAST(-@n - 40587 AS decimal(38, 0)) * @per_day - emt._frac_units(@f, @per_day, 1);
    END;

    IF @c = 45 BEGIN SET @neg = 1; SET @i = 2; END;
    SET @nd = emt._ndigits(@s, @i);
    IF @nd < 4 OR @nd > 9 RETURN NULL;                                        -- week-years: 4 to 9 digits
    IF @nd > 4 AND UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;            -- beyond four digits: no leading zero
    SET @y = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(9)) AS bigint);
    SET @i += @nd;
    IF @neg = 1
    BEGIN
        IF @y = 0 RETURN NULL;                                                -- no negative zero
        SET @y = -@y;
    END;
    IF UNICODE(SUBSTRING(@s, @i, 1)) = 64
        SET @i += 1
    ELSE IF SUBSTRING(@s, @i, 3) COLLATE Latin1_General_BIN2 = N'emt'
        SET @i += 3
    ELSE
        RETURN NULL;
    IF emt._ndigits(@s, @i) < 3 RETURN NULL;
    SET @d = CAST(CAST(SUBSTRING(@s, @i, 3) AS varchar(3)) AS bigint);
    SET @i += 3;
    IF @i <= @len
    BEGIN
        IF UNICODE(SUBSTRING(@s, @i, 1)) <> 46 RETURN NULL;
        SET @nf = emt._ndigits(@s, @i + 1);
        IF @nf < 1 OR @nf > 18 OR @i + @nf <> @len RETURN NULL;
        SET @f = CAST(SUBSTRING(@s, @i + 1, @nf) AS varchar(18));
    END;
    IF @d >= emt._year_start(@y + 1) - emt._year_start(@y) RETURN NULL;       -- the day must exist in that year
    RETURN CAST(emt._year_start(@y) + @d AS decimal(38, 0)) * @per_day + emt._frac_units(@f, @per_day, 0);
END;
GO

-- -> integer nanoseconds: the EARLIEST nanosecond inside the interval the string names (the
-- floor of its start if the interval holds no whole nanosecond). NULL when not valid.
CREATE FUNCTION emt.try_parse_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    RETURN emt._try_parse(@s, @per_day);
END;
GO
-- the same, failing with error 245 when the string is not valid
CREATE FUNCTION emt.parse_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @r decimal(38, 0) = emt._try_parse(@s, @per_day);
    IF @r IS NULL RETURN emt._fail(N'emt: not a valid Earth Metric Time string: ' + @s);
    RETURN @r;
END;
GO

CREATE FUNCTION emt._unurl(@s nvarchar(200)) RETURNS nvarchar(200)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @at int = CHARINDEX(N'%40', @s COLLATE Latin1_General_BIN2);
    RETURN CASE WHEN @at > 0 THEN STUFF(@s, @at, 3, N'@') ELSE @s END;    -- first occurrence only
END;
GO
-- as parse_ns, also accepting the '%40' spelling used inside URLs
CREATE FUNCTION emt.try_parse_url_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.try_parse_ns(emt._unurl(@s));
END;
GO
CREATE FUNCTION emt.parse_url_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.parse_ns(emt._unurl(@s));
END;
GO

-- 1 when emt.parse_ns would accept the string. For CHECK constraints.
CREATE FUNCTION emt.is_valid(@s nvarchar(200)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    RETURN CASE WHEN emt._try_parse(@s, @per_day) IS NULL THEN 0 ELSE 1 END;
END;
GO

-- 1 when the whole string has the SHAPE of a stamp. Use it to keep stamps away from e-mail /
-- user@host handling (SPEC section 4); it does not check that the day exists.
CREATE FUNCTION emt.is_stamp(@s nvarchar(200)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @len int = DATALENGTH(@s) / 2, @i int = 1, @nd int, @nf int;
    IF @len > 60 RETURN 0;
    IF UNICODE(SUBSTRING(@s, 1, 1)) = 45 SET @i = 2;
    SET @nd = emt._ndigits(@s, @i);
    IF @nd < 4 RETURN 0;
    SET @i += @nd;
    IF UNICODE(SUBSTRING(@s, @i, 1)) = 64 SET @i += 1 ELSE RETURN 0;
    IF emt._ndigits(@s, @i) < 3 RETURN 0;
    SET @i += 3;
    IF @i > @len RETURN 1;
    IF UNICODE(SUBSTRING(@s, @i, 1)) <> 46 RETURN 0;
    SET @nf = emt._ndigits(@s, @i + 1);
    RETURN CASE WHEN @nf >= 1 AND @nf <= 18 AND @i + @nf = @len THEN 1 ELSE 0 END;
END;
GO

-- '534emt', '534.12emt', '534 EMT' -> nanoseconds of day (a time alone is not an instant)
CREATE FUNCTION emt.try_parse_time(@s nvarchar(200)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @len int = DATALENGTH(@s) / 2, @i int = 4, @nf int = 0, @f varchar(18), @rest int;
    IF @len < 6 OR @len > 30 OR emt._ndigits(@s, 1) <> 3 RETURN NULL;
    SET @f = CAST(SUBSTRING(@s, 1, 3) AS varchar(3));
    IF UNICODE(SUBSTRING(@s, 4, 1)) = 46
    BEGIN
        SET @nf = emt._ndigits(@s, 5);
        IF @nf < 1 OR @nf > 15 RETURN NULL;
        SET @f = @f + CAST(SUBSTRING(@s, 5, @nf) AS varchar(15));
        SET @i = 5 + @nf;
    END;
    SET @rest = @len - @i + 1;
    IF NOT ((@rest = 3 AND SUBSTRING(@s, @i, 3) COLLATE Latin1_General_BIN2 = N'emt')
         OR (@rest = 4 AND SUBSTRING(@s, @i, 4) COLLATE Latin1_General_BIN2 = N' EMT'))
        RETURN NULL;
    RETURN emt._frac_units(@f, @per_day, 0);
END;
GO
CREATE FUNCTION emt.parse_time(@s nvarchar(200)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r bigint = emt.try_parse_time(@s);
    IF @r IS NULL RETURN emt._fail(N'emt: not an Earth Metric Time time of day: ' + @s);
    RETURN @r;
END;
GO

-- '0.0625d', '2cd', '1dd', '62.5md', '10ud', '-1.5d' -> signed nanoseconds. The same rule as for instants on
-- the magnitude (smallest magnitude inside the written interval, else truncated toward zero),
-- then the sign; so emt.duration_ns(emt.parse_duration_ns(s), ...) gives s back and 14 fraction
-- digits of a day carry a nanosecond duration exactly. The whole part is limited to 20 digits.
CREATE FUNCTION emt.try_parse_duration_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @len int = DATALENGTH(@s) / 2, @i int = 1, @neg bit = 0, @nd int, @nf int, @f varchar(18) = '';
    DECLARE @whole decimal(38, 0), @rest int, @c1 int, @c2 int, @per_unit bigint, @r decimal(38, 0);
    IF @len < 2 OR @len > 60 RETURN NULL;
    IF UNICODE(SUBSTRING(@s, 1, 1)) = 45 BEGIN SET @neg = 1; SET @i = 2; END;
    SET @nd = emt._ndigits(@s, @i);
    IF @nd < 1 OR @nd > 20 RETURN NULL;
    IF @nd > 1 AND UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;            -- canonical: no leading zeros
    SET @whole = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(20)) AS decimal(38, 0));
    SET @i += @nd;
    IF UNICODE(SUBSTRING(@s, @i, 1)) = 46
    BEGIN
        SET @nf = emt._ndigits(@s, @i + 1);
        IF @nf < 1 OR @nf > 18 RETURN NULL;
        SET @f = CAST(SUBSTRING(@s, @i + 1, @nf) AS varchar(18));
        SET @i += 1 + @nf;
    END;
    SET @rest = @len - @i + 1;
    SET @c1 = UNICODE(SUBSTRING(@s, @i, 1));
    SET @c2 = UNICODE(SUBSTRING(@s, @i + 1, 1));
    -- nanoseconds in one unit: d, dd, cd, md, ud or U+00B5 d
    SET @per_unit = CASE WHEN @rest = 1 AND @c1 = 100 THEN CAST(86400000000000 AS bigint)
                         WHEN @rest = 2 AND @c1 = 100 AND @c2 = 100 THEN CAST(8640000000000 AS bigint)
                         WHEN @rest = 2 AND @c1 = 99 AND @c2 = 100 THEN CAST(864000000000 AS bigint)
                         WHEN @rest = 2 AND @c1 = 109 AND @c2 = 100 THEN CAST(86400000000 AS bigint)
                         WHEN @rest = 2 AND (@c1 = 117 OR @c1 = 181) AND @c2 = 100 THEN CAST(86400000 AS bigint) END;
    IF @per_unit IS NULL RETURN NULL;
    SET @r = @whole * @per_unit + emt._frac_units(@f, @per_unit, 0);
    RETURN CASE WHEN @neg = 1 THEN -@r ELSE @r END;
END;
GO
CREATE FUNCTION emt.parse_duration_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r decimal(38, 0) = emt.try_parse_duration_ns(@s);
    IF @r IS NULL RETURN emt._fail(N'emt: not an Earth Metric Time duration: ' + @s);
    RETURN @r;
END;
GO


-- ---------------------------------------------------------------------------
-- the native instant type: datetimeoffset(7), 100 ns resolution, years 0001-9999.
-- A datetime2 argument converts implicitly with offset +00:00, i.e. it is read as UTC.
-- (datetime and smalldatetime convert the same way; they are read as UTC too.)
-- ---------------------------------------------------------------------------

-- instant -> integer nanoseconds since the Unix epoch (always a multiple of 100)
CREATE FUNCTION emt.unix_ns(@t datetimeoffset(7)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    DECLARE @epoch datetime2(7) = DATETIME2FROMPARTS(1970, 1, 1, 0, 0, 0, 0, 7);
    DECLARE @utc datetime2(7) = CAST(SWITCHOFFSET(@t, 0) AS datetime2(7));
    DECLARE @days int = DATEDIFF(day, @epoch, @utc);
    RETURN CAST(@days AS decimal(38, 0)) * @per_day + DATEDIFF_BIG(nanosecond, DATEADD(day, @days, @epoch), @utc);
END;
GO

-- integer nanoseconds -> datetimeoffset at +00:00, FLOORED to 100 ns (never rounded).
-- NULL outside 0001-01-01 .. 9999-12-31.
CREATE FUNCTION emt.try_to_datetimeoffset(@unix_ns decimal(38, 0)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @billion bigint = 1000000000;
    DECLARE @epoch datetime2(7) = DATETIME2FROMPARTS(1970, 1, 1, 0, 0, 0, 0, 7);
    DECLARE @n bigint, @d bigint;
    IF ABS(@unix_ns) >= 400000000000000000000 RETURN NULL;
    SET @d = emt._unix_day(@unix_ns);
    SET @n = emt._ns_of_day(@unix_ns);
    IF @d < -719162 OR @d > 2932896 RETURN NULL;
    SET @n = @n - @n % 100;
    RETURN TODATETIMEOFFSET(DATEADD(nanosecond, CAST(@n % @billion AS int),
                            DATEADD(second, CAST(@n / @billion AS int),
                            DATEADD(day, CAST(@d AS int), @epoch))), 0);
END;
GO
CREATE FUNCTION emt.to_datetimeoffset(@unix_ns decimal(38, 0)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r datetimeoffset(7) = emt.try_to_datetimeoffset(@unix_ns);
    IF @r IS NULL RETURN TODATETIMEOFFSET(DATETIME2FROMPARTS(emt._fail(N'emt: instant out of range for datetimeoffset: ' + CAST(@unix_ns AS nvarchar(40))), 1, 1, 0, 0, 0, 0, 7), 0);
    RETURN @r;
END;
GO

-- fields
CREATE FUNCTION emt.week_year(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.week_year_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.day(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.day_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.ns_of_day(@t datetimeoffset(7)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.ns_of_day_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.weekday(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.weekday_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.week(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.week_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.quarter(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.quarter_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.leap_week(@t datetimeoffset(7)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.leap_week_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.long_year(@t datetimeoffset(7)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.long_year_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.mjd_day(@t datetimeoffset(7)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.mjd_day_ns(emt.unix_ns(@t)); END;
GO

-- written forms
CREATE FUNCTION emt.stamp(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt._stamp(emt.unix_ns(@t), @digits, '@'); END;
GO
CREATE FUNCTION emt.date(@t datetimeoffset(7)) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt._stamp(emt.unix_ns(@t), 0, '@'); END;
GO
CREATE FUNCTION emt.restricted(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt._stamp(emt.unix_ns(@t), @digits, 'emt'); END;
GO
CREATE FUNCTION emt.url(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt._stamp(emt.unix_ns(@t), @digits, '%40'); END;
GO
CREATE FUNCTION emt.short(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.short_ns(emt.unix_ns(@t), @digits); END;
GO
CREATE FUNCTION emt.time(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.time_ns(emt.unix_ns(@t), @digits); END;
GO
CREATE FUNCTION emt.clock(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.clock_ns(emt.unix_ns(@t), @digits); END;
GO
CREATE FUNCTION emt.mjd(@t datetimeoffset(7), @digits int) RETURNS varchar(64)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.mjd_ns(emt.unix_ns(@t), @digits); END;
GO
CREATE FUNCTION emt.spoken_time(@t datetimeoffset(7)) RETURNS varchar(40)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @milliday bigint = 86400000000;
    RETURN emt.spoken(CAST(emt.ns_of_day_ns(emt.unix_ns(@t)) / @milliday AS int));
END;
GO

-- Parsers returning datetimeoffset (+00:00). The same rule at the type's own resolution: the
-- earliest 100 ns TICK inside the interval the string names, or the floor of its start if the
-- interval holds none (it is computed from the written digits, not by truncating the
-- nanosecond result). So emt.stamp(emt.parse(s), p) = s whenever p <= 11, and
-- emt.parse(emt.stamp(t, 12)) = t exactly for every datetimeoffset.
CREATE FUNCTION emt.try_parse(@s nvarchar(200)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @ticks_per_day bigint = 864000000000;
    RETURN emt.try_to_datetimeoffset(emt._try_parse(@s, @ticks_per_day) * 100);
END;
GO
CREATE FUNCTION emt.parse(@s nvarchar(200)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @ticks_per_day bigint = 864000000000;
    DECLARE @u decimal(38, 0) = emt._try_parse(@s, @ticks_per_day);
    IF @u IS NULL RETURN emt.to_datetimeoffset(emt._fail(N'emt: not a valid Earth Metric Time string: ' + @s));
    RETURN emt.to_datetimeoffset(@u * 100);
END;
GO
CREATE FUNCTION emt.try_parse_url(@s nvarchar(200)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.try_parse(emt._unurl(@s)); END;
GO
CREATE FUNCTION emt.parse_url(@s nvarchar(200)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.parse(emt._unurl(@s)); END;
GO

CREATE FUNCTION emt.make(@week_year int, @day int, @ns_of_day bigint) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.to_datetimeoffset(emt.make_ns(@week_year, @day, @ns_of_day));
END;
GO
CREATE FUNCTION emt.plus_years(@t datetimeoffset(7), @years int, @strict bit) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.to_datetimeoffset(emt.plus_years_ns(emt.unix_ns(@t), @years, @strict));
END;
GO

-- ---------------------------------------------------------------------------
-- draft 6 (SPEC section 3a): 1-based display labels, dates in words, recurrences.
-- The 0-based week / weekday / quarter fields above stay the ones to do arithmetic with.
-- ---------------------------------------------------------------------------

-- 1 when @a and @b are the same code points (no collation, no trailing-space padding)
CREATE FUNCTION emt._is(@a nvarchar(200), @b nvarchar(200)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CASE WHEN DATALENGTH(@a) = DATALENGTH(@b) AND CAST(@a AS varbinary(400)) = CAST(@b AS varbinary(400)) THEN 1 ELSE 0 END;
END;
GO
-- 1 when the literal @lit occurs in @s at position @i, code point for code point
CREATE FUNCTION emt._lit(@s nvarchar(200), @i int, @lit nvarchar(40)) RETURNS bit
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @l int = DATALENGTH(@lit) / 2;
    RETURN CASE WHEN @i >= 1 AND @i + @l - 1 <= DATALENGTH(@s) / 2
                 AND CAST(SUBSTRING(@s, @i, @l) AS varbinary(80)) = CAST(@lit AS varbinary(80)) THEN 1 ELSE 0 END;
END;
GO

-- 0 = Monday ... 6 = Sunday -> English name
CREATE FUNCTION emt._weekday_name(@weekday int) RETURNS nvarchar(9)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN CHOOSE(@weekday + 1, N'Monday', N'Tuesday', N'Wednesday', N'Thursday', N'Friday', N'Saturday', N'Sunday');
END;
GO

-- '1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', ...
CREATE FUNCTION emt.ordinal(@n int) RETURNS varchar(16)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @m100 bigint = emt._fmod(@n, 100), @m10 bigint = emt._fmod(@n, 10);
    RETURN CAST(@n AS varchar(12))
         + CASE WHEN @m100 BETWEEN 10 AND 20 THEN 'th' WHEN @m10 = 1 THEN 'st' WHEN @m10 = 2 THEN 'nd' WHEN @m10 = 3 THEN 'rd' ELSE 'th' END;
END;
GO

-- display labels of an instant given as nanoseconds
-- ISO 8601 week number, 1-53
CREATE FUNCTION emt.iso_week_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.day_ns(@unix_ns) / 7 + 1;
END;
GO
-- 1 = Monday ... 7 = Sunday
CREATE FUNCTION emt.iso_weekday_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.weekday_ns(@unix_ns) + 1;
END;
GO
-- 1-4; NULL in the leap week (days 364-370), which belongs to no quarter
CREATE FUNCTION emt.quarter_number_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @d int = emt.day_ns(@unix_ns);
    RETURN CASE WHEN @d >= 364 THEN NULL ELSE @d / 91 + 1 END;
END;
GO
-- 1-13; NULL in the leap week
CREATE FUNCTION emt.week_of_quarter_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @d int = emt.day_ns(@unix_ns);
    RETURN CASE WHEN @d >= 364 THEN NULL ELSE (@d % 91) / 7 + 1 END;
END;
GO
-- 'Monday' ... 'Sunday'
CREATE FUNCTION emt.weekday_name_ns(@unix_ns decimal(38, 0)) RETURNS nvarchar(9)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt._weekday_name(emt.weekday_ns(@unix_ns));
END;
GO
-- draft 7: four-week moons. Moon 1-13; NULL in the leap week
CREATE FUNCTION emt.moon_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @d int = emt.day_ns(@unix_ns);
    RETURN CASE WHEN @d >= 364 THEN NULL ELSE @d / 28 + 1 END;
END;
GO
-- day of the moon 1-28; NULL in the leap week
CREATE FUNCTION emt.day_of_moon_ns(@unix_ns decimal(38, 0)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @d int = emt.day_ns(@unix_ns);
    RETURN CASE WHEN @d >= 364 THEN NULL ELSE @d % 28 + 1 END;
END;
GO

-- English written-out form of a day of a week-year (SPEC section 3a, exactly the reference's words)
CREATE FUNCTION emt._words(@week_year bigint, @day int, @style nvarchar(20)) RETURNS nvarchar(100)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @len int = emt.year_length(@week_year);
    DECLARE @wd nvarchar(9) = emt._weekday_name(@day % 7);
    DECLARE @y nvarchar(24) = emt._fmt_year(@week_year);
    DECLARE @q nvarchar(1) = CAST(@day / 91 + 1 AS nvarchar(1));
    DECLARE @wq int = (@day % 91) / 7 + 1, @w int = @day / 7 + 1;
    IF @day < 0 OR @day >= @len
        RETURN CAST(emt._fail(N'emt: day ' + CAST(@day AS nvarchar(12)) + N' does not exist in week-year ' + CAST(@week_year AS nvarchar(24))) AS nvarchar(100));
    IF emt._is(@style, N'day') = 1
        RETURN @y + N' day ' + RIGHT(N'00' + CAST(@day AS nvarchar(3)), 3);
    IF emt._is(@style, N'display') = 1
        RETURN CASE WHEN @day >= 364 THEN @wd + N' ' + NCHAR(183) + N' leap week'
                    ELSE @wd + N' ' + NCHAR(183) + N' week ' + CAST(@w AS nvarchar(2)) + N' ' + NCHAR(183) + N' Q' + @q END;
    IF @day >= 364 AND (emt._is(@style, N'quarter') = 1 OR emt._is(@style, N'season') = 1 OR emt._is(@style, N'moon') = 1)
        RETURN N'leap ' + @wd + N' ' + @y;
    IF emt._is(@style, N'quarter') = 1
        RETURN N'the ' + emt.ordinal(@wq) + N' ' + @wd + N' of Q' + @q + N' ' + @y;
    IF emt._is(@style, N'season') = 1
        RETURN N'the ' + emt.ordinal(@wq) + N' ' + @wd + N' of '
             + CHOOSE(@day / 91 + 1, N'Winter', N'Spring', N'Summer', N'Fall') + N' ' + @y;
    IF emt._is(@style, N'year') = 1
        RETURN N'the ' + emt.ordinal(@w) + N' ' + @wd + N' of ' + @y;
    IF emt._is(@style, N'week') = 1
        RETURN @wd + N' of week ' + CAST(@w AS nvarchar(2)) + N', ' + @y;
    IF emt._is(@style, N'moon') = 1
        RETURN N'moon ' + CAST(@day / 28 + 1 AS nvarchar(2)) + N', day ' + CAST(@day % 28 + 1 AS nvarchar(2)) + N', ' + @y;
    RETURN CAST(emt._fail(N'emt: unknown style (use day, quarter, season, year, week, display or moon): ' + @style) AS nvarchar(100));
END;
GO
-- @style: day | quarter | season | year | week | display | moon
CREATE FUNCTION emt.words_ns(@unix_ns decimal(38, 0), @style nvarchar(20)) RETURNS nvarchar(100)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @d bigint = emt._unix_day(@unix_ns);
    DECLARE @wy bigint = emt._week_year_of_day(@d);
    RETURN emt._words(@wy, CAST(@d - emt._year_start(@wy) AS int), @style);
END;
GO

-- index (0 = Monday) of the weekday name starting at position @i, or NULL
CREATE FUNCTION emt._weekday_at(@s nvarchar(200), @i int) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @k int = 0;
    WHILE @k < 7
    BEGIN
        IF emt._lit(@s, @i, emt._weekday_name(@k)) = 1 RETURN @k;
        SET @k += 1;
    END;
    RETURN NULL;
END;
GO
-- a canonical week-year (-?[0-9]{4,9}, no leading zero beyond four digits, no -0000) that runs
-- from position @i to the end of @s, or NULL
CREATE FUNCTION emt._year_tail(@s nvarchar(200), @i int) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @neg bit = 0, @nd int, @y bigint;
    IF UNICODE(SUBSTRING(@s, @i, 1)) = 45 BEGIN SET @neg = 1; SET @i += 1; END;
    SET @nd = emt._ndigits(@s, @i);
    IF @nd < 4 OR @nd > 9 OR @i + @nd <> DATALENGTH(@s) / 2 + 1 RETURN NULL;
    IF @nd > 4 AND UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;
    SET @y = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(9)) AS bigint);
    IF @neg = 1 AND @y = 0 RETURN NULL;
    RETURN CASE WHEN @neg = 1 THEN -@y ELSE @y END;
END;
GO
-- The words parser proper: the Unix day named by an official written-out form, or NULL.
-- Strict: exact casing and spacing, and the ordinal suffix must be the right one for the number.
CREATE FUNCTION emt._try_parse_words(@s nvarchar(200)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @len int = DATALENGTH(@s) / 2, @i int, @nd int, @n int, @w int, @q int, @c int, @y bigint, @d bigint, @neg bit = 0;
    DECLARE @ord varchar(16);
    IF @len < 12 OR @len > 80 RETURN NULL;
    IF emt._lit(@s, 1, N'the ') = 1
    BEGIN
        -- the {n}{suffix} {weekday} of (Q{1-4} |{season} |){week_year}
        SET @i = 5;
        SET @nd = emt._ndigits(@s, @i);
        IF @nd < 1 OR @nd > 2 OR UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;
        SET @n = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(2)) AS int);
        SET @ord = emt.ordinal(@n);
        IF emt._lit(@s, @i, @ord) = 0 OR emt._lit(@s, @i + LEN(@ord), N' ') = 0 RETURN NULL;
        SET @i += LEN(@ord) + 1;
        SET @w = emt._weekday_at(@s, @i);
        IF @w IS NULL RETURN NULL;
        SET @i += LEN(emt._weekday_name(@w));
        IF emt._lit(@s, @i, N' of ') = 0 RETURN NULL;
        SET @i += 4;
        SET @c = ISNULL(UNICODE(SUBSTRING(@s, @i + 1, 1)), 0);
        IF emt._lit(@s, @i, N'Q') = 1
        BEGIN
            IF @c < 49 OR @c > 52 OR emt._lit(@s, @i + 2, N' ') = 0 RETURN NULL;
            SET @q = @c - 49;
            SET @i += 3;
        END
        ELSE IF emt._lit(@s, @i, N'Winter ') = 1 BEGIN SET @q = 0; SET @i += 7; END
        ELSE IF emt._lit(@s, @i, N'Spring ') = 1 BEGIN SET @q = 1; SET @i += 7; END
        ELSE IF emt._lit(@s, @i, N'Summer ') = 1 BEGIN SET @q = 2; SET @i += 7; END
        ELSE IF emt._lit(@s, @i, N'Fall ') = 1   BEGIN SET @q = 3; SET @i += 5; END
        ELSE IF emt._lit(@s, @i, N'Autumn ') = 1 BEGIN SET @q = 3; SET @i += 7; END;
        SET @y = emt._year_tail(@s, @i);
        IF @y IS NULL RETURN NULL;
        IF @q IS NULL
            SET @d = (@n - 1) * 7 + @w;                     -- the nth weekday of the year
        ELSE
        BEGIN
            IF @n > 13 RETURN NULL;                         -- a quarter has 13 weeks
            SET @d = @q * 91 + (@n - 1) * 7 + @w;
        END;
    END
    ELSE IF emt._lit(@s, 1, N'moon ') = 1
    BEGIN
        -- moon {1-13}, day {1-28}, {week_year}   (no leading zeros)
        SET @i = 6;
        SET @nd = emt._ndigits(@s, @i);
        IF @nd < 1 OR @nd > 2 OR UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;
        SET @n = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(2)) AS int);
        SET @i += @nd;
        IF emt._lit(@s, @i, N', day ') = 0 RETURN NULL;
        SET @i += 6;
        SET @nd = emt._ndigits(@s, @i);
        IF @nd < 1 OR @nd > 2 OR UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;
        SET @w = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(2)) AS int);
        SET @i += @nd;
        IF emt._lit(@s, @i, N', ') = 0 RETURN NULL;
        IF @n > 13 OR @w > 28 RETURN NULL;                  -- 13 moons of 28 days
        SET @y = emt._year_tail(@s, @i + 2);
        IF @y IS NULL RETURN NULL;
        SET @d = (@n - 1) * 28 + @w - 1;
    END
    ELSE IF emt._lit(@s, 1, N'leap ') = 1
    BEGIN
        -- leap {weekday} {week_year}
        SET @w = emt._weekday_at(@s, 6);
        IF @w IS NULL RETURN NULL;
        SET @i = 6 + LEN(emt._weekday_name(@w));
        IF emt._lit(@s, @i, N' ') = 0 RETURN NULL;
        SET @y = emt._year_tail(@s, @i + 1);
        IF @y IS NULL RETURN NULL;
        SET @d = 364 + @w;
    END
    ELSE IF emt._weekday_at(@s, 1) IS NOT NULL
    BEGIN
        -- {weekday} of week {n}, {week_year}
        SET @w = emt._weekday_at(@s, 1);
        SET @i = 1 + LEN(emt._weekday_name(@w));
        IF emt._lit(@s, @i, N' of week ') = 0 RETURN NULL;
        SET @i += 9;
        SET @nd = emt._ndigits(@s, @i);
        IF @nd < 1 OR @nd > 2 OR UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;
        SET @n = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(2)) AS int);
        SET @i += @nd;
        IF emt._lit(@s, @i, N', ') = 0 RETURN NULL;
        SET @y = emt._year_tail(@s, @i + 2);
        IF @y IS NULL RETURN NULL;
        SET @d = (@n - 1) * 7 + @w;
    END
    ELSE
    BEGIN
        -- {week_year} day {ddd}
        SET @i = 1;
        IF UNICODE(SUBSTRING(@s, 1, 1)) = 45 BEGIN SET @neg = 1; SET @i = 2; END;
        SET @nd = emt._ndigits(@s, @i);
        IF @nd < 4 OR @nd > 9 RETURN NULL;
        IF @nd > 4 AND UNICODE(SUBSTRING(@s, @i, 1)) = 48 RETURN NULL;
        SET @y = CAST(CAST(SUBSTRING(@s, @i, @nd) AS varchar(9)) AS bigint);
        IF @neg = 1 AND @y = 0 RETURN NULL;
        IF @neg = 1 SET @y = -@y;
        SET @i += @nd;
        IF emt._lit(@s, @i, N' day ') = 0 RETURN NULL;
        SET @i += 5;
        IF emt._ndigits(@s, @i) <> 3 OR @i + 3 <> @len + 1 RETURN NULL;
        SET @d = CAST(CAST(SUBSTRING(@s, @i, 3) AS varchar(3)) AS bigint);
    END;
    IF @d < 0 OR @d >= emt._year_start(@y + 1) - emt._year_start(@y) RETURN NULL;     -- no such day in that year
    RETURN emt._year_start(@y) + @d;
END;
GO
-- a date in words -> nanoseconds of 00:00 UTC that day; NULL when not valid
CREATE FUNCTION emt.try_parse_words_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @per_day bigint = 86400000000000;
    RETURN CAST(emt._try_parse_words(@s) AS decimal(38, 0)) * @per_day;
END;
GO
CREATE FUNCTION emt.parse_words_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r decimal(38, 0) = emt.try_parse_words_ns(@s);
    IF @r IS NULL RETURN emt._fail(N'emt: not an Earth Metric Time date in words: ' + @s);
    RETURN @r;
END;
GO

-- recurrences
-- day number of the nth (1..13, or -1..-13 counting from the end) given weekday (1 = Monday)
-- of a quarter (1-4). The same every year: the leap week belongs to no quarter.
CREATE FUNCTION emt.nth_weekday_of_quarter(@week_year int, @quarter_number int, @n int, @iso_weekday int) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @y bigint = emt._check_year(@week_year);
    IF @quarter_number < 1 OR @quarter_number > 4 OR @iso_weekday < 1 OR @iso_weekday > 7 OR @n = 0 OR @n < -13 OR @n > 13
        RETURN emt._fail(N'emt: nth_weekday_of_quarter: quarter 1-4, n 1..13 or -1..-13, weekday 1-7');
    RETURN (@quarter_number - 1) * 91 + (CASE WHEN @n > 0 THEN @n - 1 ELSE 13 + @n END) * 7 + @iso_weekday - 1;
END;
GO
-- day number of the nth (1..52 or 53, or negative from the end) given weekday of a week-year
CREATE FUNCTION emt.nth_weekday_of_year(@week_year int, @n int, @iso_weekday int) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @weeks int = emt.year_length(@week_year) / 7;
    IF @iso_weekday < 1 OR @iso_weekday > 7 OR @n = 0 OR @n < -@weeks OR @n > @weeks
        RETURN emt._fail(N'emt: nth_weekday_of_year: n out of range for week-year ' + CAST(@week_year AS nvarchar(12)) + N', or weekday not 1-7');
    RETURN (CASE WHEN @n > 0 THEN @n - 1 ELSE @weeks + @n END) * 7 + @iso_weekday - 1;
END;
GO
-- start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after an instant
CREATE FUNCTION emt.next_quarterly_ns(@after_ns decimal(38, 0), @n int, @iso_weekday int) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @wy int = emt.week_year_ns(@after_ns), @yy int, @q int, @t decimal(38, 0);
    SET @yy = @wy;
    WHILE @yy <= @wy + 1
    BEGIN
        SET @q = 1;
        WHILE @q <= 4
        BEGIN
            SET @t = emt.make_ns(@yy, emt.nth_weekday_of_quarter(@yy, @q, @n, @iso_weekday), 0);
            IF @t > @after_ns RETURN @t;
            SET @q += 1;
        END;
        SET @yy += 1;
    END;
    RETURN NULL;    -- unreachable
END;
GO

-- the same through datetimeoffset
CREATE FUNCTION emt.iso_week(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.iso_week_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.iso_weekday(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.iso_weekday_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.quarter_number(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.quarter_number_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.week_of_quarter(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.week_of_quarter_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.weekday_name(@t datetimeoffset(7)) RETURNS nvarchar(9)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.weekday_name_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.moon(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.moon_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.day_of_moon(@t datetimeoffset(7)) RETURNS int
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.day_of_moon_ns(emt.unix_ns(@t)); END;
GO
CREATE FUNCTION emt.words(@t datetimeoffset(7), @style nvarchar(20)) RETURNS nvarchar(100)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.words_ns(emt.unix_ns(@t), @style); END;
GO
-- a date in words -> 00:00 +00:00 of that day
CREATE FUNCTION emt.try_parse_words(@s nvarchar(200)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.try_to_datetimeoffset(emt.try_parse_words_ns(@s)); END;
GO
CREATE FUNCTION emt.parse_words(@s nvarchar(200)) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS BEGIN RETURN emt.to_datetimeoffset(emt.parse_words_ns(@s)); END;
GO
CREATE FUNCTION emt.next_quarterly(@t datetimeoffset(7), @n int, @iso_weekday int) RETURNS datetimeoffset(7)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    RETURN emt.to_datetimeoffset(emt.next_quarterly_ns(emt.unix_ns(@t), @n, @iso_weekday));
END;
GO

-- ---------------------------------------------------------------------------
-- draft 7 (SPEC section 3b): units of duration and durations in words
-- ---------------------------------------------------------------------------

-- Units of duration (SPEC section 3b) in nanoseconds. @x is a symbol ('d', 'dd', 'cd', 'md',
-- 'ud' or U+00B5 'd') or a constant name ('DAY', 'DECIDAY', 'CENTIDAY', 'MILLIDAY', 'MICRODAY'),
-- compared by code point; anything else fails.
CREATE FUNCTION emt.unit_ns(@x nvarchar(20)) RETURNS bigint
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    IF emt._is(@x, N'd') = 1 OR emt._is(@x, N'DAY') = 1 RETURN 86400000000000;
    IF emt._is(@x, N'dd') = 1 OR emt._is(@x, N'DECIDAY') = 1 RETURN 8640000000000;
    IF emt._is(@x, N'cd') = 1 OR emt._is(@x, N'CENTIDAY') = 1 RETURN 864000000000;
    IF emt._is(@x, N'md') = 1 OR emt._is(@x, N'MILLIDAY') = 1 RETURN 86400000000;
    IF emt._is(@x, N'ud') = 1 OR emt._is(@x, NCHAR(181) + N'd') = 1 OR emt._is(@x, N'MICRODAY') = 1 RETURN 86400000;
    RETURN emt._fail(N'emt: unknown unit (use d, dd, cd, md, ud or DAY, DECIDAY, CENTIDAY, MILLIDAY, MICRODAY): ' + @x);
END;
GO
-- The five units as a table: SELECT * FROM emt.units()
CREATE FUNCTION emt.units() RETURNS TABLE
WITH SCHEMABINDING AS
RETURN SELECT u.name, u.symbol, u.ns FROM (VALUES
    (CAST('DAY' AS varchar(8)), CAST('d' AS varchar(2)), CAST(86400000000000 AS bigint)),
    ('DECIDAY', 'dd', 8640000000000),
    ('CENTIDAY', 'cd', 864000000000),
    ('MILLIDAY', 'md', 86400000000),
    ('MICRODAY', 'ud', 86400000)) u(name, symbol, ns);
GO

-- Durations in words (SPEC section 3b): '2 centi' (style 'short') or '2 centidays' ('formal').
-- The number is exactly emt.duration_ns's number for @unit and @digits (truncated toward zero);
-- the name is singular only when that number is exactly '1' or '-1'. @unit 'auto' picks the
-- largest unit holding at least one whole (30 minutes -> '2 centi'), microdays below that.
CREATE FUNCTION emt.duration_words_ns(@ns decimal(38, 0), @unit nvarchar(4), @style nvarchar(10), @digits int) RETURNS nvarchar(120)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @a decimal(38, 0) = ABS(@ns), @sym nvarchar(2), @short bit, @num varchar(80), @k int;
    IF emt._is(@style, N'short') = 1 SET @short = 1;
    ELSE IF emt._is(@style, N'formal') = 1 SET @short = 0;
    ELSE RETURN CAST(emt._fail(N'emt: unknown duration words style (use short or formal): ' + @style) AS nvarchar(120));
    IF emt._is(@unit, N'auto') = 1
        SET @sym = CASE WHEN @a >= 86400000000000 THEN N'd' WHEN @a >= 8640000000000 THEN N'dd'
                        WHEN @a >= 864000000000 THEN N'cd' WHEN @a >= 86400000000 THEN N'md' ELSE N'ud' END;
    ELSE IF emt._is(@unit, NCHAR(181) + N'd') = 1 SET @sym = N'ud';
    ELSE IF emt._is(@unit, N'd') = 1 OR emt._is(@unit, N'dd') = 1 OR emt._is(@unit, N'cd') = 1
         OR emt._is(@unit, N'md') = 1 OR emt._is(@unit, N'ud') = 1 SET @sym = @unit;
    ELSE RETURN CAST(emt._fail(N'emt: unknown duration unit (use auto, d, dd, cd, md or ud): ' + @unit) AS nvarchar(120));
    SET @num = emt.duration_ns(@ns, @sym, @digits);
    SET @num = LEFT(@num, LEN(@num) - LEN(@sym));
    SET @k = CASE WHEN @num = '1' OR @num = '-1' THEN 1 ELSE 2 END;
    RETURN CAST(@num AS nvarchar(80)) + N' ' + CASE
        WHEN @sym = N'd' THEN CHOOSE(@k, N'day', N'days')
        WHEN @short = 1 THEN CASE @sym WHEN N'dd' THEN N'deci' WHEN N'cd' THEN N'centi' WHEN N'md' THEN N'milli' ELSE N'micro' END
        ELSE CASE @sym WHEN N'dd' THEN N'deciday' WHEN N'cd' THEN N'centiday' WHEN N'md' THEN N'milliday' ELSE N'microday' END
             + CASE WHEN @k = 2 THEN N's' ELSE N'' END END;
END;
GO
-- Strict inverse of emt.duration_words_ns: '2 centi', '1 deciday', '0.5 days' -> signed
-- nanoseconds by the rule of emt.parse_duration_ns. One space; a singular name only with the
-- number exactly 1 or -1, a plural name never with it; the short names (deci, centi, milli,
-- micro) with any number. NULL when not valid.
CREATE FUNCTION emt.try_parse_duration_words_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @len int = DATALENGTH(@s) / 2, @sp int = 1, @c int, @num nvarchar(200), @word nvarchar(200), @sym nvarchar(2), @n int, @one bit;
    -- the number part may hold only ASCII digits, '-' and '.' (its exact shape is checked by the
    -- duration parser below); it ends at the first space, found by code point
    WHILE @sp <= @len
    BEGIN
        SET @c = UNICODE(SUBSTRING(@s, @sp, 1));
        IF @c = 32 BREAK;
        IF NOT ((@c >= 48 AND @c <= 57) OR @c = 45 OR @c = 46) RETURN NULL;
        SET @sp += 1;
    END;
    IF @sp < 2 OR @sp > @len RETURN NULL;
    SET @num = SUBSTRING(@s, 1, @sp - 1);
    SET @word = SUBSTRING(@s, @sp + 1, 200);
    SET @one = CASE WHEN emt._is(@num, N'1') = 1 OR emt._is(@num, N'-1') = 1 THEN 1 ELSE 0 END;
    -- @n: 1 = singular name, 2 = plural name, 0 = the same for both
    SELECT @sym = w.sym, @n = w.n FROM (VALUES
        (N'day', N'd', 1), (N'days', N'd', 2),
        (N'deciday', N'dd', 1), (N'decidays', N'dd', 2), (N'deci', N'dd', 0),
        (N'centiday', N'cd', 1), (N'centidays', N'cd', 2), (N'centi', N'cd', 0),
        (N'milliday', N'md', 1), (N'millidays', N'md', 2), (N'milli', N'md', 0),
        (N'microday', N'ud', 1), (N'microdays', N'ud', 2), (N'micro', N'ud', 0)) w(word, sym, n)
    WHERE emt._is(w.word, @word) = 1;
    IF @sym IS NULL OR (@n = 1 AND @one = 0) OR (@n = 2 AND @one = 1) RETURN NULL;
    RETURN emt.try_parse_duration_ns(@num + @sym);
END;
GO
CREATE FUNCTION emt.parse_duration_words_ns(@s nvarchar(200)) RETURNS decimal(38, 0)
WITH SCHEMABINDING, RETURNS NULL ON NULL INPUT AS
BEGIN
    DECLARE @r decimal(38, 0) = emt.try_parse_duration_words_ns(@s);
    IF @r IS NULL RETURN emt._fail(N'emt: not an Earth Metric Time duration in words: ' + @s);
    RETURN @r;
END;
GO

-- The current time as a stamp. Not deterministic: it reads the clock.
CREATE FUNCTION emt.now(@digits int) RETURNS varchar(64)
WITH SCHEMABINDING AS
BEGIN
    RETURN emt.stamp(SYSUTCDATETIME(), @digits);
END;
GO
PRINT 'emt: installed (emt-sql 0.1.0, Earth Metric Time 1.0-draft7)';
GO
