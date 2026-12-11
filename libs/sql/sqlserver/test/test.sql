-- Test suite for libs/sql/sqlserver/emt.sql; run by test/run.sh in a throwaway container.
-- Loads the whole of vectors/vectors.json (as UTF-16 at /tmp/vectors16.json) and asserts every
-- section; the first failure aborts the run (sqlcmd -b).
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON; SET ANSI_PADDING ON; SET ANSI_WARNINGS ON;
SET ARITHABORT ON; SET CONCAT_NULL_YIELDS_NULL ON; SET NUMERIC_ROUNDABORT OFF;
GO
IF SCHEMA_ID(N'emt_test') IS NULL EXEC (N'CREATE SCHEMA emt_test');
GO
DECLARE @sql nvarchar(max) = N'';
SELECT @sql += N'DROP TABLE emt_test.' + QUOTENAME(name) + N';' FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt_test') AND type = 'U';
SELECT @sql += N'DROP PROCEDURE emt_test.' + QUOTENAME(name) + N';' FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt_test') AND type = 'P';
SELECT @sql += N'DROP FUNCTION emt_test.' + QUOTENAME(name) + N';' FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt_test') AND type = 'FN';
EXEC (@sql);
GO
CREATE TABLE emt_test.doc (j nvarchar(max) NOT NULL);
INSERT emt_test.doc (j) SELECT BulkColumn FROM OPENROWSET(BULK N'/tmp/vectors16.json', SINGLE_NCLOB) AS x;
GO
CREATE PROCEDURE emt_test.expect @label nvarchar(300), @got bigint, @want bigint AS
BEGIN
    DECLARE @m nvarchar(600);
    IF @got IS NULL OR @got <> @want
    BEGIN
        SET @m = N'FAIL ' + @label + N': got ' + ISNULL(CAST(@got AS nvarchar(30)), N'NULL') + N', expected ' + CAST(@want AS nvarchar(30));
        THROW 50001, @m, 1;
    END;
    SET @m = N'ok   ' + @label + N' (' + CAST(@got AS nvarchar(30)) + N')';
    PRINT @m;
END;
GO
-- code-point equality of nvarchar text (the words forms contain U+00B7)
CREATE FUNCTION emt_test.neq(@a nvarchar(200), @b nvarchar(200)) RETURNS bit AS
BEGIN
    RETURN CASE WHEN DATALENGTH(@a) = DATALENGTH(@b) AND CAST(@a AS varbinary(400)) = CAST(@b AS varbinary(400)) THEN 1 ELSE 0 END;
END;
GO
-- byte-for-byte text equality (the default collation ignores case and trailing spaces)
CREATE FUNCTION emt_test.eq(@a varchar(200), @b varchar(200)) RETURNS bit AS
BEGIN
    RETURN CASE WHEN DATALENGTH(@a) = DATALENGTH(@b) AND CAST(@a AS varbinary(200)) = CAST(@b AS varbinary(200)) THEN 1 ELSE 0 END;
END;
GO
-- @raised = 1 when evaluating @expr (which may use @s) stops with the emt error (245, message 'emt: ...')
CREATE PROCEDURE emt_test.raises @expr nvarchar(400), @s nvarchar(200), @raised bit OUTPUT AS
BEGIN
    DECLARE @sql nvarchar(600) = N'DECLARE @x sql_variant = ' + @expr + N';';
    SET @raised = 0;
    BEGIN TRY
        EXEC sp_executesql @sql, N'@s nvarchar(200)', @s = @s;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 245 AND ERROR_MESSAGE() LIKE N'%emt: %' SET @raised = 1;
    END CATCH;
END;
GO
-- how many strings of a JSON array make @expr raise
CREATE PROCEDURE emt_test.count_raises @path nvarchar(100), @expr nvarchar(400), @n bigint OUTPUT AS
BEGIN
    DECLARE @s nvarchar(200), @r bit;
    SET @n = 0;
    DECLARE c CURSOR LOCAL STATIC FOR SELECT CAST(b.value AS nvarchar(200)) FROM emt_test.doc CROSS APPLY OPENJSON(j, @path) b;
    OPEN c;
    FETCH NEXT FROM c INTO @s;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC emt_test.raises @expr, @s, @r OUTPUT;
        SET @n += @r;
        FETCH NEXT FROM c INTO @s;
    END;
    CLOSE c; DEALLOCATE c;
END;
GO
-- The expected result of parsing a stamp at 100 ns resolution, worked out from the written digits
-- independently of emt.sql: with the interval [a, a + day) in units of tick/scale, the first whole
-- tick at or after a if it lies inside the interval, else the floor of a. Returns ticks since 1970.
CREATE FUNCTION emt_test.expected_ticks(@stamp varchar(64)) RETURNS decimal(38, 0) AS
BEGIN
    DECLARE @dot int = CHARINDEX('.', @stamp);
    DECLARE @digits varchar(18) = SUBSTRING(@stamp, @dot + 1, 18);
    DECLARE @scale decimal(38, 0) = CAST('1' + REPLICATE('0', LEN(@digits)) AS decimal(38, 0));
    DECLARE @day_ticks decimal(38, 0) = CAST(emt.parse_ns(LEFT(@stamp, @dot - 1)) / 100 AS decimal(38, 0));
    DECLARE @per_day decimal(38, 0) = 864000000000;
    DECLARE @a decimal(38, 0) = @day_ticks * @scale + CAST(@digits AS decimal(38, 0)) * @per_day;
    DECLARE @r decimal(38, 0) = @a % @scale;
    DECLARE @c decimal(38, 0);
    IF @r < 0 SET @r += @scale;
    SET @c = CAST((@a - @r) / @scale AS decimal(38, 0)) + CASE WHEN @r > 0 THEN 1 ELSE 0 END;
    RETURN CASE WHEN @c * @scale < @a + @per_day THEN @c ELSE @c - 1 END;
END;
GO

-- ---------- load ----------
SELECT CAST(i.unix_ns AS decimal(38, 0)) AS unix_ns, i.week_year, i.[day], i.ns_of_day, i.[weekday], i.[week], i.[quarter],
       i.leap_week, i.long_year, i.mjd_day, i.[date], i.stamp3, i.stamp5, i.stamp9, i.restricted3, i.url3, i.short3,
       i.time3, i.time5, i.clock3, i.clock5, i.mjd0, i.mjd3, i.mjd5
INTO emt_test.instants
FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.instants') WITH (
    unix_ns varchar(40), week_year int, [day] int, ns_of_day bigint, [weekday] int, [week] int, [quarter] int,
    leap_week bit, long_year bit, mjd_day bigint, [date] varchar(64), stamp3 varchar(64), stamp5 varchar(64),
    stamp9 varchar(64), restricted3 varchar(64), url3 varchar(64), short3 varchar(64), time3 varchar(64),
    time5 varchar(64), clock3 varchar(64), clock5 varchar(64), mjd0 varchar(64), mjd3 varchar(64), mjd5 varchar(64)) i;
GO
DECLARE @n bigint, @v nvarchar(40);
SELECT @v = JSON_VALUE(j, '$.spec_version') FROM emt_test.doc;
SET @n = CASE WHEN @v = N'1.0-draft7' THEN 1 ELSE 0 END;       EXEC emt_test.expect N'vectors: spec_version is 1.0-draft7', @n, 1;
SELECT @n = COUNT(*) FROM emt_test.instants;                    EXEC emt_test.expect N'vectors: instants', @n, 6576;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.parse_ok');           EXEC emt_test.expect N'vectors: parse_ok', @n, 29;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.parse_bad');          EXEC emt_test.expect N'vectors: parse_bad', @n, 41;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.parse_url_ok');       EXEC emt_test.expect N'vectors: parse_url_ok', @n, 3;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.time_ok');            EXEC emt_test.expect N'vectors: time_ok', @n, 9;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.time_bad');           EXEC emt_test.expect N'vectors: time_bad', @n, 17;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.years');              EXEC emt_test.expect N'vectors: years', @n, 863;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.plus_years');         EXEC emt_test.expect N'vectors: plus_years', @n, 9;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.durations');          EXEC emt_test.expect N'vectors: durations', @n, 9;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.roundtrip');          EXEC emt_test.expect N'vectors: roundtrip', @n, 407;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_ok');        EXEC emt_test.expect N'vectors: duration_ok', @n, 27;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_bad');       EXEC emt_test.expect N'vectors: duration_bad', @n, 26;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_roundtrip'); EXEC emt_test.expect N'vectors: duration_roundtrip', @n, 200;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.spoken');             EXEC emt_test.expect N'vectors: spoken', @n, 1000;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.words');              EXEC emt_test.expect N'vectors: words', @n, 377;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.words_bad');          EXEC emt_test.expect N'vectors: words_bad', @n, 17;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.recur_quarter');      EXEC emt_test.expect N'vectors: recur_quarter', @n, 60;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.recur_year');         EXEC emt_test.expect N'vectors: recur_year', @n, 25;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.next_quarterly');     EXEC emt_test.expect N'vectors: next_quarterly', @n, 60;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.units');              EXEC emt_test.expect N'vectors: units', @n, 5;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_units');     EXEC emt_test.expect N'vectors: duration_units', @n, 52;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_words');     EXEC emt_test.expect N'vectors: duration_words', @n, 50;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_words_ok');  EXEC emt_test.expect N'vectors: duration_words_ok', @n, 19;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_words_bad'); EXEC emt_test.expect N'vectors: duration_words_bad', @n, 24;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.moons');              EXEC emt_test.expect N'vectors: moons', @n, 377;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.moons_bad');          EXEC emt_test.expect N'vectors: moons_bad', @n, 14;
GO

-- ---------- 1. every instants row through the exact nanosecond functions ----------
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.instants i
WHERE emt.week_year_ns(unix_ns) = week_year AND emt.day_ns(unix_ns) = [day] AND emt.ns_of_day_ns(unix_ns) = ns_of_day
  AND emt.weekday_ns(unix_ns) = [weekday] AND emt.week_ns(unix_ns) = [week] AND emt.quarter_ns(unix_ns) = [quarter]
  AND emt.leap_week_ns(unix_ns) = leap_week AND emt.long_year_ns(unix_ns) = long_year AND emt.mjd_day_ns(unix_ns) = mjd_day
  AND emt.unix_day_ns(unix_ns) = mjd_day - 40587;
EXEC emt_test.expect N'instants via *_ns: rows matching on all nine fields', @n, 6576;

SELECT @n = COUNT(*) FROM emt_test.instants i
WHERE emt_test.eq(emt.date_ns(unix_ns), [date]) = 1 AND emt_test.eq(emt.stamp_ns(unix_ns, 0), [date]) = 1
  AND emt_test.eq(emt.stamp_ns(unix_ns, 3), stamp3) = 1 AND emt_test.eq(emt.stamp_ns(unix_ns, 5), stamp5) = 1
  AND emt_test.eq(emt.stamp_ns(unix_ns, 9), stamp9) = 1 AND emt_test.eq(emt.restricted_ns(unix_ns, 3), restricted3) = 1
  AND emt_test.eq(emt.url_ns(unix_ns, 3), url3) = 1 AND emt_test.eq(emt.short_ns(unix_ns, 3), short3) = 1
  AND emt_test.eq(emt.time_ns(unix_ns, 3), time3) = 1 AND emt_test.eq(emt.time_ns(unix_ns, 5), time5) = 1
  AND emt_test.eq(emt.clock_ns(unix_ns, 3), clock3) = 1 AND emt_test.eq(emt.clock_ns(unix_ns, 5), clock5) = 1
  AND emt_test.eq(emt.mjd_ns(unix_ns, 0), mjd0) = 1 AND emt_test.eq(emt.mjd_ns(unix_ns, 3), mjd3) = 1
  AND emt_test.eq(emt.mjd_ns(unix_ns, 5), mjd5) = 1;
EXEC emt_test.expect N'instants via *_ns: rows matching on all fourteen written forms', @n, 6576;

SELECT @n = COUNT(*) FROM emt_test.instants i WHERE emt.make_ns(week_year, [day], ns_of_day) = unix_ns;
EXEC emt_test.expect N'instants: make_ns(fields) gives back unix_ns', @n, 6576;

SELECT @n = COUNT(*) FROM emt_test.instants i
WHERE emt.parse_ns(emt.stamp_ns(unix_ns, 14)) = unix_ns AND emt.parse_ns(emt.stamp_ns(unix_ns, 18)) = unix_ns
  AND emt.parse_ns(emt.mjd_ns(unix_ns, 14)) = unix_ns AND emt.parse_ns(emt.mjd_ns(unix_ns, 18)) = unix_ns
  AND emt.parse_ns(emt.restricted_ns(unix_ns, 14)) = unix_ns AND emt.parse_url_ns(emt.url_ns(unix_ns, 14)) = unix_ns;
EXEC emt_test.expect N'instants: parse_ns(format(t, 14)) = t and parse_ns(format(t, 18)) = t exactly (stamp, mjd, restricted, url)', @n, 6576;

SELECT @n = COUNT(*) FROM emt_test.instants i
WHERE emt_test.eq(emt.stamp_ns(emt.parse_ns(emt.stamp_ns(unix_ns, 12)), 12), emt.stamp_ns(unix_ns, 12)) = 1
  AND emt_test.eq(emt.mjd_ns(emt.parse_ns(emt.mjd_ns(unix_ns, 13)), 13), emt.mjd_ns(unix_ns, 13)) = 1
  AND emt.parse_ns(emt.stamp_ns(unix_ns, 12)) <= unix_ns
  AND unix_ns - emt.parse_ns(stamp9) BETWEEN 0 AND 86399 AND emt.parse_ns([date]) = unix_ns - ns_of_day;
EXEC emt_test.expect N'instants: format(parse(s), p) = s at 12 and 13 digits; parse(format(t, p)) <= t; 9-digit interval property', @n, 6576;
GO

-- ---------- 2. the same rows through datetimeoffset(7) / datetime2(7) ----------
-- The native types cover 0001-01-01 .. 9999-12-31 at 100 ns; rows outside are counted, not hidden.
SELECT i.*, emt.to_datetimeoffset(i.unix_ns) AS t, CAST(emt.to_datetimeoffset(i.unix_ns) AS datetime2(7)) AS t2
INTO emt_test.native
FROM emt_test.instants i
WHERE i.unix_ns >= -62135596800000000000 AND i.unix_ns < 253402300800000000000;
GO
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.native;
EXEC emt_test.expect N'datetimeoffset: rows inside 0001..9999 (the other 367 are outside the type)', @n, 6209;
SELECT @n = COUNT(*) FROM emt_test.instants i
WHERE NOT (i.unix_ns >= -62135596800000000000 AND i.unix_ns < 253402300800000000000) AND emt.try_to_datetimeoffset(i.unix_ns) IS NULL;
EXEC emt_test.expect N'datetimeoffset: rows outside the type give NULL from try_to_datetimeoffset', @n, 367;
SELECT @n = COUNT(*) FROM emt_test.native WHERE unix_ns % 100 = 0;
EXEC emt_test.expect N'datetimeoffset: rows that are whole 100 ns ticks', @n, 2675;

SELECT @n = COUNT(*) FROM emt_test.native
WHERE emt.unix_ns(t) = unix_ns - ns_of_day % 100 AND emt.unix_ns(t2) = emt.unix_ns(t) AND DATEPART(tz, t) = 0;
EXEC emt_test.expect N'datetimeoffset: to_datetimeoffset floors to the tick and unix_ns inverts it (also via datetime2 read as UTC)', @n, 6209;

-- Flooring to a tick cannot cross a boundary of any form of 9 digits or fewer (10^-9 day is 864 ticks),
-- so fields and all vector forms hold for every representable row, sub-tick rows included.
SELECT @n = COUNT(*) FROM emt_test.native
WHERE emt.week_year(t) = week_year AND emt.[day](t) = [day] AND emt.[weekday](t) = [weekday] AND emt.[week](t) = [week]
  AND emt.[quarter](t) = [quarter] AND emt.leap_week(t) = leap_week AND emt.long_year(t) = long_year AND emt.mjd_day(t) = mjd_day
  AND emt.ns_of_day(t) = ns_of_day - ns_of_day % 100;
EXEC emt_test.expect N'datetimeoffset: all nine fields (ns_of_day floored to the tick)', @n, 6209;
SELECT @n = COUNT(*) FROM emt_test.native
WHERE emt_test.eq(emt.[date](t), [date]) = 1 AND emt_test.eq(emt.stamp(t, 3), stamp3) = 1 AND emt_test.eq(emt.stamp(t, 5), stamp5) = 1
  AND emt_test.eq(emt.stamp(t, 9), stamp9) = 1 AND emt_test.eq(emt.restricted(t, 3), restricted3) = 1 AND emt_test.eq(emt.url(t, 3), url3) = 1
  AND emt_test.eq(emt.short(t, 3), short3) = 1 AND emt_test.eq(emt.[time](t, 3), time3) = 1 AND emt_test.eq(emt.[time](t, 5), time5) = 1
  AND emt_test.eq(emt.clock(t, 3), clock3) = 1 AND emt_test.eq(emt.clock(t, 5), clock5) = 1
  AND emt_test.eq(emt.mjd(t, 0), mjd0) = 1 AND emt_test.eq(emt.mjd(t, 3), mjd3) = 1 AND emt_test.eq(emt.mjd(t, 5), mjd5) = 1;
EXEC emt_test.expect N'datetimeoffset: all fourteen written forms, every representable row', @n, 6209;
SELECT @n = COUNT(*) FROM emt_test.native
WHERE emt_test.eq(emt.stamp(t2, 9), stamp9) = 1 AND emt.week_year(t2) = week_year AND emt.[day](t2) = [day];
EXEC emt_test.expect N'datetime2 (read as UTC): stamp and fields', @n, 6209;
SELECT @n = COUNT(*) FROM emt_test.native
WHERE emt_test.eq(emt.stamp(SWITCHOFFSET(t, CASE WHEN week_year > 5000 THEN '-08:00' ELSE '+05:30' END), 9), stamp9) = 1
  AND emt.[day](SWITCHOFFSET(t, CASE WHEN week_year > 5000 THEN '-11:00' ELSE '+14:00' END)) = [day];
EXEC emt_test.expect N'datetimeoffset: the offset is only a way of writing the instant (+05:30, -08:00, +14:00, -11:00)', @n, 6209;
SELECT @n = COUNT(*) FROM emt_test.native
WHERE unix_ns % 100 = 0 AND emt.unix_ns(t) = unix_ns AND emt.make(week_year, [day], ns_of_day) = t AND emt.ns_of_day(t) = ns_of_day;
EXEC emt_test.expect N'datetimeoffset: exact on whole-tick rows (unix_ns, make, ns_of_day)', @n, 2675;

-- SQL Server's own ISO week and weekday, computed independently. There is no built-in ISO year:
-- it is taken as the calendar year of that week's Thursday.
SET DATEFIRST 7;
SELECT @n = COUNT(*) FROM emt_test.native
WHERE DATEPART(ISO_WEEK, t2) = [week] + 1 AND (DATEPART(weekday, t2) + @@DATEFIRST + 5) % 7 = [weekday]
  AND YEAR(DATEADD(day, 3 - [weekday], t2)) = week_year;
EXEC emt_test.expect N'datetime2: agrees with DATEPART(ISO_WEEK), DATEPART(weekday) and the year of the week''s Thursday', @n, 6209;

SELECT @n = COUNT(*) FROM emt_test.native
WHERE emt.parse(emt.stamp(t, 12)) = t AND emt.parse(emt.mjd(t, 12)) = t AND emt.parse(emt.stamp(t, 18)) = t
  AND emt_test.eq(emt.stamp(emt.parse(stamp9), 9), stamp9) = 1 AND emt_test.eq(emt.mjd(emt.parse(mjd5), 5), mjd5) = 1
  AND emt_test.eq(emt.stamp(emt.parse(emt.stamp_ns(unix_ns, 11)), 11), emt.stamp_ns(unix_ns, 11)) = 1
  AND emt.parse(stamp5) <= t AND emt.parse_url(emt.url(t, 12)) = t AND emt.try_parse(emt.restricted(t, 12)) = t;
EXEC emt_test.expect N'datetimeoffset: parse(stamp(t, 12)) = t; stamp(parse(s), p) = s for p <= 11', @n, 6209;
GO

-- ---------- 3. parsing ----------
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.parse_ok') WITH (input nvarchar(200), unix_ns varchar(40)) c
WHERE emt.parse_ns(c.input) = CAST(c.unix_ns AS decimal(38, 0)) AND emt.try_parse_ns(c.input) = CAST(c.unix_ns AS decimal(38, 0)) AND emt.is_valid(c.input) = 1;
EXEC emt_test.expect N'parse_ok', @n, 29;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.parse_bad') b
WHERE emt.try_parse_ns(b.value) IS NULL AND emt.try_parse(b.value) IS NULL AND emt.is_valid(b.value) = 0;
EXEC emt_test.expect N'parse_bad: try_parse_ns and try_parse give NULL, is_valid gives 0', @n, 41;
EXEC emt_test.count_raises N'$.parse_bad', N'emt.parse_ns(@s)', @n OUTPUT;
EXEC emt_test.expect N'parse_bad: emt.parse_ns stops with the emt error', @n, 41;
EXEC emt_test.count_raises N'$.parse_bad', N'emt.parse(@s)', @n OUTPUT;
EXEC emt_test.expect N'parse_bad: emt.parse stops with the emt error', @n, 41;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.parse_url_ok') WITH (input nvarchar(200), unix_ns varchar(40)) c
WHERE emt.parse_url_ns(c.input) = CAST(c.unix_ns AS decimal(38, 0)) AND emt.try_parse_url_ns(c.input) = CAST(c.unix_ns AS decimal(38, 0))
  AND emt.unix_ns(emt.parse_url(c.input)) = CAST(c.unix_ns AS decimal(38, 0));
EXEC emt_test.expect N'parse_url_ok', @n, 3;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.time_ok') WITH (input nvarchar(200), ns_of_day bigint) c
WHERE emt.parse_time(c.input) = c.ns_of_day AND emt.try_parse_time(c.input) = c.ns_of_day;
EXEC emt_test.expect N'time_ok', @n, 9;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.time_bad') b WHERE emt.try_parse_time(b.value) IS NULL;
EXEC emt_test.expect N'time_bad: try_parse_time gives NULL', @n, 17;
EXEC emt_test.count_raises N'$.time_bad', N'emt.parse_time(@s)', @n OUTPUT;
EXEC emt_test.expect N'time_bad: emt.parse_time stops with the emt error', @n, 17;

-- draft 2: the earliest representable instant inside the named interval
SELECT CAST(r.unix_ns AS decimal(38, 0)) AS unix_ns, p.digits, r.time18,
       CASE p.digits WHEN 12 THEN r.stamp12 WHEN 14 THEN r.stamp14 ELSE r.stamp18 END AS stamp,
       CASE p.digits WHEN 12 THEN r.mjd12 WHEN 14 THEN r.mjd14 ELSE r.mjd18 END AS mjd,
       CAST(CASE p.digits WHEN 12 THEN r.parsed12 WHEN 14 THEN r.parsed14 ELSE r.parsed18 END AS decimal(38, 0)) AS parsed
INTO emt_test.roundtrip
FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.roundtrip') WITH (
    unix_ns varchar(40), stamp12 varchar(64), mjd12 varchar(64), parsed12 varchar(40), stamp14 varchar(64), mjd14 varchar(64),
    parsed14 varchar(40), stamp18 varchar(64), mjd18 varchar(64), parsed18 varchar(40), time18 varchar(64)) r
CROSS JOIN (VALUES (12), (14), (18)) p(digits);
SELECT @n = COUNT(*) FROM emt_test.roundtrip
WHERE emt_test.eq(emt.stamp_ns(unix_ns, digits), stamp) = 1 AND emt_test.eq(emt.mjd_ns(unix_ns, digits), mjd) = 1
  AND emt.parse_ns(stamp) = parsed AND emt.parse_ns(mjd) = parsed
  AND emt.parse_ns(emt.restricted_ns(unix_ns, digits)) = parsed AND emt.parse_url_ns(emt.url_ns(unix_ns, digits)) = parsed
  AND emt_test.eq(emt.stamp_ns(emt.parse_ns(stamp), digits), stamp) = 1 AND emt_test.eq(emt.mjd_ns(emt.parse_ns(mjd), digits), mjd) = 1
  AND emt_test.eq(emt.time_ns(unix_ns, 18), time18) = 1 AND emt.parse_time(time18) = emt.ns_of_day_ns(unix_ns);
EXEC emt_test.expect N'roundtrip: format, parse and format(parse) at 12, 14 and 18 digits (407 rows x 3)', @n, 1221;

-- the same rule at 100 ns: expected value derived from the written digits by emt_test.expected_ticks
SELECT @n = COUNT(*) FROM emt_test.roundtrip WHERE unix_ns >= -62135596800000000000 AND unix_ns < 253402300800000000000;
EXEC emt_test.expect N'roundtrip via datetimeoffset: cases inside 0001..9999 (the other 57 are outside the type)', @n, 1164;
SELECT @n = COUNT(*) FROM emt_test.roundtrip
WHERE unix_ns >= -62135596800000000000 AND unix_ns < 253402300800000000000
  AND emt.unix_ns(emt.parse(stamp)) = emt_test.expected_ticks(stamp) * 100 AND emt.parse(mjd) = emt.parse(stamp)
  AND emt.parse_url(REPLACE(stamp, '@', '%40')) = emt.parse(stamp);
EXEC emt_test.expect N'roundtrip via datetimeoffset: emt.parse gives the earliest tick in the interval, else the floor of its start', @n, 1164;
SELECT @n = COUNT(*) FROM emt_test.roundtrip
WHERE unix_ns >= -62135596800000000000 AND unix_ns < 253402300800000000000 AND parsed % 100 = 0 AND emt.unix_ns(emt.parse(stamp)) = parsed;
EXEC emt_test.expect N'roundtrip via datetimeoffset: equals the vector''s parsed value whenever that is a whole tick', @n, 478;
SELECT @n = COUNT(*) FROM emt_test.roundtrip
WHERE unix_ns >= -62135596800000000000 AND unix_ns < 253402300800000000000 AND emt.unix_ns(emt.parse(stamp)) <> parsed - ((parsed % 100) + 100) % 100;
PRINT N'note roundtrip via datetimeoffset: cases where the tick rule differs from truncating the nanosecond result: ' + CAST(@n AS nvarchar(12));
GO

-- ---------- 4. years, year arithmetic, durations, spoken ----------
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.years') WITH (week_year int, start_unix_day bigint, length int) c
WHERE emt.year_start(c.week_year) = c.start_unix_day AND emt.year_length(c.week_year) = c.length
  AND emt.is_long_year(c.week_year) = CASE WHEN c.length = 371 THEN 1 ELSE 0 END;
EXEC emt_test.expect N'years', @n, 863;

SELECT c.* INTO emt_test.plus FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.plus_years') WITH (
    week_year int, [day] int, years int, result_week_year int, result_day int, clamped bit) c;
SELECT @n = COUNT(*) FROM emt_test.plus
WHERE emt.plus_years_ns(emt.make_ns(week_year, [day], 12345), years, 0) = emt.make_ns(result_week_year, result_day, 12345);
EXEC emt_test.expect N'plus_years (clamp mode)', @n, 9;
SELECT @n = COUNT(*) FROM emt_test.plus
WHERE result_week_year >= 1 AND emt.plus_years(emt.make(week_year, [day], 12300), years, 0) = emt.make(result_week_year, result_day, 12300);
EXEC emt_test.expect N'plus_years through datetimeoffset (8 rows; the ninth lands in week-year 0, outside the type)', @n, 8;
SELECT @n = COUNT(*) FROM emt_test.plus
WHERE clamped = 0 AND emt.plus_years_ns(emt.make_ns(week_year, [day], 12345), years, 1) = emt.make_ns(result_week_year, result_day, 12345);
EXEC emt_test.expect N'plus_years (strict mode equals clamp mode on the rows that do not clamp)', @n, 7;
DECLARE @wy int, @d int, @y int, @r bit, @expr nvarchar(400);
SET @n = 0;
DECLARE c CURSOR LOCAL STATIC FOR SELECT week_year, [day], years FROM emt_test.plus WHERE clamped = 1;
OPEN c; FETCH NEXT FROM c INTO @wy, @d, @y;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @expr = N'emt.plus_years_ns(emt.make_ns(' + CAST(@wy AS nvarchar(12)) + N', ' + CAST(@d AS nvarchar(12)) + N', 0), ' + CAST(@y AS nvarchar(12)) + N', 1)';
    EXEC emt_test.raises @expr, N'', @r OUTPUT;
    SET @n += @r;
    FETCH NEXT FROM c INTO @wy, @d, @y;
END;
CLOSE c; DEALLOCATE c;
EXEC emt_test.expect N'plus_years (strict mode stops with the emt error on the rows the vectors mark clamped)', @n, 2;

SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.durations') WITH (
    ns varchar(40), d3 varchar(64), d6 varchar(64), md1 varchar(64), md0 varchar(64), ud0 varchar(64)) c
WHERE emt_test.eq(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), N'd', 3), c.d3) = 1 AND emt_test.eq(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), N'd', 6), c.d6) = 1
  AND emt_test.eq(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), N'md', 1), c.md1) = 1 AND emt_test.eq(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), N'md', 0), c.md0) = 1
  AND emt_test.eq(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), N'ud', 0), c.ud0) = 1
  AND emt_test.eq(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), NCHAR(181) + N'd', 0), c.ud0) = 1
  AND emt.parse_duration_ns(emt.duration_ns(CAST(c.ns AS decimal(38, 0)), N'd', 14)) = CAST(c.ns AS decimal(38, 0));
EXEC emt_test.expect N'durations (and 14 fraction digits of a day carry the nanoseconds exactly)', @n, 9;

SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_ok') WITH (input nvarchar(200), ns varchar(40)) c
WHERE emt.parse_duration_ns(c.input) = CAST(c.ns AS decimal(38, 0)) AND emt.try_parse_duration_ns(c.input) = CAST(c.ns AS decimal(38, 0));
EXEC emt_test.expect N'duration_ok (including dd and cd)', @n, 27;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_bad') b WHERE emt.try_parse_duration_ns(b.value) IS NULL;
EXEC emt_test.expect N'duration_bad: try_parse_duration_ns gives NULL', @n, 26;
EXEC emt_test.count_raises N'$.duration_bad', N'emt.parse_duration_ns(@s)', @n OUTPUT;
EXEC emt_test.expect N'duration_bad: emt.parse_duration_ns stops with the emt error', @n, 26;

SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_roundtrip') WITH (
    ns varchar(40), d18 varchar(80), parsed_d18 varchar(40), d14 varchar(80), parsed_d14 varchar(40), md15 varchar(80), parsed_md15 varchar(40),
    ud12 varchar(80), parsed_ud12 varchar(40), d6 varchar(80), parsed_d6 varchar(40)) r
CROSS APPLY (VALUES ('d18', N'd', 18, r.d18, r.parsed_d18), ('d14', N'd', 14, r.d14, r.parsed_d14), ('md15', N'md', 15, r.md15, r.parsed_md15),
                    ('ud12', N'ud', 12, r.ud12, r.parsed_ud12), ('d6', N'd', 6, r.d6, r.parsed_d6)) f(k, unit, p, str, parsed)
WHERE emt_test.eq(emt.duration_ns(CAST(r.ns AS decimal(38, 0)), f.unit, f.p), f.str) = 1
  AND emt.parse_duration_ns(f.str) = CAST(f.parsed AS decimal(38, 0))
  AND emt_test.eq(emt.duration_ns(emt.parse_duration_ns(f.str), f.unit, f.p), f.str) = 1
  AND (f.k = 'd6' OR f.parsed = r.ns);
EXEC emt_test.expect N'duration_roundtrip: format, parse and format(parse) on 200 rows x 5 forms', @n, 1000;

SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.spoken') WITH (millidays int, [text] varchar(64)) c
WHERE emt_test.eq(emt.spoken(c.millidays), c.[text]) = 1;
EXEC emt_test.expect N'spoken', @n, 1000;
GO

-- ---------- 4b. draft 6: display labels, dates in words, recurrences ----------
SELECT emt.make_ns(w.wy, CAST(RIGHT(w.day_s, 3) AS int), 0) AS u, w.*
INTO emt_test.words
FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.words') WITH (
    wy int '$.week_year', day_s nvarchar(100) '$.day', iso_week int, iso_weekday int, quarter_number int, week_of_quarter int,
    weekday_name nvarchar(20), leap_week bit, q nvarchar(100) '$.quarter', season nvarchar(100), yr nvarchar(100) '$.year',
    wk nvarchar(100) '$.week', display nvarchar(100)) w;
GO
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.words
WHERE emt.iso_week_ns(u) = iso_week AND emt.iso_weekday_ns(u) = iso_weekday
  AND ISNULL(emt.quarter_number_ns(u), -1) = ISNULL(quarter_number, -1) AND ISNULL(emt.week_of_quarter_ns(u), -1) = ISNULL(week_of_quarter, -1)
  AND emt_test.neq(emt.weekday_name_ns(u), weekday_name) = 1 AND emt.leap_week_ns(u) = leap_week
  AND emt.week_year_ns(u) = wy AND emt.week_ns(u) = iso_week - 1 AND emt.weekday_ns(u) = iso_weekday - 1;
EXEC emt_test.expect N'words: the 1-based labels on every row (and the 0-based fields beside them)', @n, 377;
SELECT @n = COUNT(*) FROM emt_test.words WHERE quarter_number IS NULL AND emt.quarter_ns(u) = 4;
DECLARE @leap bigint = (SELECT COUNT(*) FROM emt_test.words WHERE leap_week = 1);
EXEC emt_test.expect N'words: leap-week rows have no quarter_number (quarter field 4)', @n, @leap;
SELECT @n = COUNT(*) FROM emt_test.words
WHERE emt_test.neq(emt.words_ns(u, N'day'), day_s) = 1 AND emt_test.neq(emt.words_ns(u, N'quarter'), q) = 1
  AND emt_test.neq(emt.words_ns(u, N'season'), season) = 1 AND emt_test.neq(emt.words_ns(u, N'year'), yr) = 1
  AND emt_test.neq(emt.words_ns(u, N'week'), wk) = 1 AND emt_test.neq(emt.words_ns(u, N'display'), display) = 1;
EXEC emt_test.expect N'words: all six styles, every row', @n, 377;
SELECT @n = COUNT(*) FROM emt_test.words
WHERE emt.parse_words_ns(day_s) = u AND emt.parse_words_ns(q) = u AND emt.parse_words_ns(season) = u
  AND emt.parse_words_ns(yr) = u AND emt.parse_words_ns(wk) = u
  AND emt.try_parse_words_ns(day_s) = u AND emt.try_parse_words_ns(q) = u AND emt.try_parse_words_ns(season) = u
  AND emt.try_parse_words_ns(yr) = u AND emt.try_parse_words_ns(wk) = u;
EXEC emt_test.expect N'words: parse_words_ns of the day, quarter, season, year and week forms, every row', @n, 377;
SELECT @n = COUNT(*) FROM emt_test.words WHERE quarter_number = 4 AND emt.parse_words_ns(REPLACE(season, N' Fall ', N' Autumn ')) = u
  AND CHARINDEX(N' Autumn ', REPLACE(season, N' Fall ', N' Autumn ')) > 0;
EXEC emt_test.expect N'words: Autumn is read as well as Fall (every Q4 row)', @n, 93;
SELECT @n = COUNT(*) FROM emt_test.words WHERE emt.try_to_datetimeoffset(u) IS NOT NULL;
EXEC emt_test.expect N'words via datetimeoffset: rows inside 0001..9999 (week-years -1 and 0 and the end of 9999 are outside)', @n, 375;
SELECT @n = COUNT(*) FROM emt_test.words
WHERE emt.try_to_datetimeoffset(u) IS NOT NULL
  AND emt_test.neq(emt.words(emt.to_datetimeoffset(u), N'quarter'), q) = 1 AND emt_test.neq(emt.words(emt.to_datetimeoffset(u), N'display'), display) = 1
  AND emt.iso_week(emt.to_datetimeoffset(u)) = iso_week AND emt.iso_weekday(emt.to_datetimeoffset(u)) = iso_weekday
  AND ISNULL(emt.quarter_number(emt.to_datetimeoffset(u)), -1) = ISNULL(quarter_number, -1)
  AND ISNULL(emt.week_of_quarter(emt.to_datetimeoffset(u)), -1) = ISNULL(week_of_quarter, -1)
  AND emt_test.neq(emt.weekday_name(emt.to_datetimeoffset(u)), weekday_name) = 1
  AND emt.parse_words(q) = emt.to_datetimeoffset(u) AND emt.try_parse_words(wk) = emt.to_datetimeoffset(u)
  AND emt.parse_words(day_s) = emt.to_datetimeoffset(u);
EXEC emt_test.expect N'words via datetimeoffset: labels, words and parse_words', @n, 375;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.words_bad') b
WHERE emt.try_parse_words_ns(b.value) IS NULL AND emt.try_parse_words(b.value) IS NULL;
EXEC emt_test.expect N'words_bad: try_parse_words_ns and try_parse_words give NULL', @n, 17;
EXEC emt_test.count_raises N'$.words_bad', N'emt.parse_words_ns(@s)', @n OUTPUT;
EXEC emt_test.expect N'words_bad: emt.parse_words_ns stops with the emt error', @n, 17;
EXEC emt_test.count_raises N'$.words_bad', N'emt.parse_words(@s)', @n OUTPUT;
EXEC emt_test.expect N'words_bad: emt.parse_words stops with the emt error', @n, 17;

SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.recur_quarter') WITH (week_year int, quarter_number int, n int, iso_weekday int, [day] int) c
WHERE emt.nth_weekday_of_quarter(c.week_year, c.quarter_number, c.n, c.iso_weekday) = c.[day];
EXEC emt_test.expect N'recur_quarter', @n, 60;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.recur_year') WITH (week_year int, n int, iso_weekday int, [day] int) c
WHERE emt.nth_weekday_of_year(c.week_year, c.n, c.iso_weekday) = c.[day];
EXEC emt_test.expect N'recur_year', @n, 25;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.next_quarterly') WITH (after_unix_ns varchar(40), n int, iso_weekday int, next_unix_ns varchar(40)) c
WHERE emt.next_quarterly_ns(CAST(c.after_unix_ns AS decimal(38, 0)), c.n, c.iso_weekday) = CAST(c.next_unix_ns AS decimal(38, 0));
EXEC emt_test.expect N'next_quarterly', @n, 60;
-- occurrences fall at 00:00, a whole tick, so flooring the instant to a tick cannot change the answer
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.next_quarterly') WITH (after_unix_ns varchar(40), n int, iso_weekday int, next_unix_ns varchar(40)) c
WHERE emt.unix_ns(emt.next_quarterly(emt.to_datetimeoffset(CAST(c.after_unix_ns AS decimal(38, 0))), c.n, c.iso_weekday)) = CAST(c.next_unix_ns AS decimal(38, 0));
EXEC emt_test.expect N'next_quarterly through datetimeoffset', @n, 60;
SELECT @n = COUNT(*) FROM (VALUES (1, '1st'), (2, '2nd'), (3, '3rd'), (4, '4th'), (11, '11th'), (12, '12th'), (13, '13th'), (21, '21st'),
                                  (22, '22nd'), (23, '23rd'), (53, '53rd'), (100, '100th'), (101, '101st'), (111, '111th'), (112, '112th')) v(n, s)
WHERE emt_test.eq(emt.ordinal(v.n), v.s) = 1;
EXEC emt_test.expect N'ordinal', @n, 15;
GO

-- ---------- 5. spot checks, error paths, NULLs ----------
DECLARE @n bigint = 0, @r bit;
IF emt.stamp('2026-12-10T12:48:57.6Z', 3) = '2026@346.534' SET @n += 1;
IF emt.stamp('2026-12-10T06:48:57.6-06:00', 3) = '2026@346.534' SET @n += 1;
IF emt.stamp(CAST('2026-12-10T12:48:57.6' AS datetime2(7)), 3) = '2026@346.534' SET @n += 1;
IF emt.[time]('2026-12-10T12:48:57.6Z', 3) = '534emt' AND emt.mjd('2026-12-10T12:48:57.6Z', 3) = 'mjd61384.534' SET @n += 1;
IF emt.[date]('2027-01-01T00:00:00Z') = '2026@368' AND emt.week_year('2027-01-01T00:00:00Z') = 2026 SET @n += 1;
IF emt.parse(N'2026@346.534') = CAST('2026-12-10T12:48:57.6Z' AS datetimeoffset(7)) AND emt.parse(N'2026emt346.534') = emt.parse(N'mjd61384.534') SET @n += 1;
IF emt.mjd_ns(emt.parse_ns(N'mjd-0.75'), 3) = 'mjd-0.750' AND emt.mjd_ns(emt.parse_ns(N'mjd-1') - 1, 3) = 'mjd-1.001' AND emt.mjd_ns(emt.parse_ns(N'mjd-1') + 1, 0) = 'mjd-1' SET @n += 1;
IF emt.parse_ns(N'mjd-0.000000000000000001') = -3506716800000000001 AND emt.parse_ns(N'2026@346.000000000000000001') = 1796860800000000000 SET @n += 1;
IF emt.stamp_ns(1796947199999999999, 18) = '2026@346.999999999999988425' AND emt.time_ns(1796947199999999999, 18) = '999.999999999988425emt' SET @n += 1;
IF emt.duration_ns(-1, N'd', 3) = '0.000d' AND emt.duration_ns(10666666580266666569600, N'd', 9) = '123456789.123456789d' SET @n += 1;
IF emt.is_stamp(N'2026@346.534') = 1 AND emt.is_stamp(N'someone@example.com') = 0 AND emt.is_stamp(N'2026@346 ') = 0 AND emt.is_stamp(N'2026@346' + NCHAR(10)) = 0 SET @n += 1;
IF emt.is_valid(N'2026@346.534 ') = 0 AND emt.is_valid(N'2026EMT346') = 0 AND emt.is_valid(N'MJD 61384') = 1 AND emt.is_valid(N'mjd 61384') = 0 SET @n += 1;
IF emt.stamp(NULL, 3) IS NULL AND emt.parse(NULL) IS NULL AND emt.week_year(NULL) IS NULL AND emt.parse_ns(NULL) IS NULL AND emt.stamp_ns(0, NULL) IS NULL SET @n += 1;
IF emt.spoken_time('2026-12-10T12:48:57.6Z') = 'five thirty-four E M T' SET @n += 1;
IF emt.now(5) LIKE '[0-9][0-9][0-9][0-9]@[0-9][0-9][0-9].[0-9][0-9][0-9][0-9][0-9]' SET @n += 1;
IF emt.stamp_ns(emt.parse_ns(N'999999999@000'), 0) = '999999999@000' AND emt.stamp_ns(emt.parse_ns(N'-999999999@000'), 0) = '-999999999@000' AND emt.try_parse_ns(N'1234567890@000') IS NULL SET @n += 1;
IF emt.try_parse(N'10000@000') IS NULL AND emt.try_parse(N'0000@000') IS NULL AND emt.try_parse_ns(N'10000@000') IS NOT NULL SET @n += 1;
IF emt.words('2026-12-10T12:48:57.6Z', N'quarter') = N'the 11th Thursday of Q4 2026' AND emt_test.neq(emt.words('2026-12-10T12:48:57.6Z', N'display'), N'Thursday ' + NCHAR(183) + N' week 50 ' + NCHAR(183) + N' Q4') = 1 SET @n += 1;
IF emt.[date](emt.parse_words(N'the 1st Thursday of Spring 2026')) = '2026@094' AND emt.[date](emt.parse_words(N'leap Thursday 2026')) = '2026@367' SET @n += 1;
IF emt.words(NULL, N'day') IS NULL AND emt.words_ns(0, NULL) IS NULL AND emt.parse_words(NULL) IS NULL AND emt.nth_weekday_of_quarter(2026, NULL, 1, 1) IS NULL SET @n += 1;
IF emt.try_parse_words_ns(N'the 11th Thursday of Q4 2026' + NCHAR(10)) IS NULL AND emt.try_parse_words_ns(N'Thursday of week 50, 2026 ') IS NULL
   AND emt.try_parse_words_ns(N'the 11th Thursday of q4 2026') IS NULL AND emt.try_parse_words_ns(N'the 11' + NCHAR(1636) + N'th Thursday of Q4 2026') IS NULL SET @n += 1;
EXEC emt_test.expect N'spot checks', @n, 21;

SET @n = 0;
EXEC emt_test.raises N'emt.stamp_ns(0, 19)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.stamp_ns(0, -1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.time_ns(0, 2)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.clock_ns(0, 0)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.make_ns(2025, 364, 0)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.make_ns(2026, 0, 86400000000000)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.duration_ns(1, N''xd'', 3)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.duration_ns(1, N''D'', 3)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.spoken(1000)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.spoken(-1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.parse(N''10000@000'')', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.to_datetimeoffset(253402300800000000000)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.year_start(1000000000)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.parse_url_ns(@s)', N'2026%40346%40', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.words_ns(0, N''Day'')', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.words_ns(0, N''day '')', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_quarter(2026, 5, 1, 1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_quarter(2026, 1, 0, 1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_quarter(2026, 1, 14, 1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_quarter(2026, 1, -14, 1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_quarter(2026, 1, 1, 8)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_year(2025, 53, 1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_year(2026, -54, 1)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.nth_weekday_of_year(2026, 1, 0)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.expect N'error paths stop with the emt error (245)', @n, 24;
GO

-- ---------- 5b. draft 7: units, dd and cd, durations in words, moons ----------
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.units') WITH (name nvarchar(20), symbol nvarchar(4), ns varchar(30)) c
JOIN emt.units() u ON emt_test.eq(u.name, c.name) = 1 AND emt_test.eq(u.symbol, c.symbol) = 1 AND u.ns = CAST(c.ns AS bigint)
WHERE emt.unit_ns(c.symbol) = CAST(c.ns AS bigint) AND emt.unit_ns(c.name) = CAST(c.ns AS bigint);
EXEC emt_test.expect N'units: emt.unit_ns by symbol and by name, and emt.units()', @n, 5;
SELECT @n = COUNT(*) FROM emt.units();
EXEC emt_test.expect N'units: emt.units() has five rows', @n, 5;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_units') r
CROSS APPLY (VALUES (N'dd', 0, 'dd0'), (N'dd', 3, 'dd3'), (N'dd', 13, 'dd13'), (N'cd', 0, 'cd0'), (N'cd', 2, 'cd2'), (N'cd', 12, 'cd12')) k(unit, p, fk)
CROSS APPLY (SELECT CAST(JSON_VALUE(r.value, '$.ns') AS decimal(38, 0)) AS ns,
                    CAST(JSON_VALUE(r.value, '$.' + k.fk) AS varchar(80)) AS str,
                    CAST(JSON_VALUE(r.value, '$.parsed_' + k.fk) AS decimal(38, 0)) AS parsed) x
WHERE emt_test.eq(emt.duration_ns(x.ns, k.unit, k.p), x.str) = 1 AND emt.parse_duration_ns(x.str) = x.parsed
  AND emt.try_parse_duration_ns(x.str) = x.parsed AND emt_test.eq(emt.duration_ns(x.parsed, k.unit, k.p), x.str) = 1;
EXEC emt_test.expect N'duration_units: dd and cd formatted, parsed and re-formatted (52 rows x 6 forms)', @n, 312;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_words') r
CROSS APPLY (VALUES ('auto_short', N'auto', N'short', 0), ('auto_formal', N'auto', N'formal', 0),
                    ('short_cd0', N'cd', N'short', 0), ('formal_cd0', N'cd', N'formal', 0), ('short_cd2', N'cd', N'short', 2), ('formal_cd2', N'cd', N'formal', 2),
                    ('short_dd1', N'dd', N'short', 1), ('formal_dd1', N'dd', N'formal', 1), ('short_d3', N'd', N'short', 3), ('formal_d3', N'd', N'formal', 3),
                    ('short_md0', N'md', N'short', 0), ('formal_md0', N'md', N'formal', 0), ('short_ud0', N'ud', N'short', 0), ('formal_ud0', N'ud', N'formal', 0)) k(fk, unit, style, p)
CROSS APPLY (SELECT CAST(JSON_VALUE(r.value, '$.ns') AS decimal(38, 0)) AS ns, CAST(JSON_VALUE(r.value, '$.' + k.fk) AS nvarchar(120)) AS str) x
-- the unit actually used, worked out here independently: auto = the largest unit holding one whole
CROSS APPLY (SELECT CASE WHEN k.unit <> N'auto' THEN k.unit WHEN ABS(x.ns) >= 86400000000000 THEN N'd' WHEN ABS(x.ns) >= 8640000000000 THEN N'dd'
                         WHEN ABS(x.ns) >= 864000000000 THEN N'cd' WHEN ABS(x.ns) >= 86400000000 THEN N'md' ELSE N'ud' END AS sym) u
WHERE emt_test.neq(emt.duration_words_ns(x.ns, k.unit, k.style, k.p), x.str) = 1
  AND emt.parse_duration_words_ns(x.str) = emt.parse_duration_ns(LEFT(x.str, CHARINDEX(N' ', x.str) - 1) + u.sym)
  AND emt.try_parse_duration_words_ns(x.str) = emt.parse_duration_ns(LEFT(x.str, CHARINDEX(N' ', x.str) - 1) + u.sym);
EXEC emt_test.expect N'duration_words: every row x 14 forms written exactly and read back (50 x 14)', @n, 700;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_words_ok') WITH (input nvarchar(200), ns varchar(40)) c
WHERE emt.parse_duration_words_ns(c.input) = CAST(c.ns AS decimal(38, 0)) AND emt.try_parse_duration_words_ns(c.input) = CAST(c.ns AS decimal(38, 0));
EXEC emt_test.expect N'duration_words_ok', @n, 19;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.duration_words_bad') b WHERE emt.try_parse_duration_words_ns(b.value) IS NULL;
EXEC emt_test.expect N'duration_words_bad: try_parse_duration_words_ns gives NULL', @n, 24;
EXEC emt_test.count_raises N'$.duration_words_bad', N'emt.parse_duration_words_ns(@s)', @n OUTPUT;
EXEC emt_test.expect N'duration_words_bad: emt.parse_duration_words_ns stops with the emt error', @n, 24;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.moons') WITH (week_year int, [day] int, moon int, day_of_moon int, words nvarchar(100)) m
CROSS APPLY (SELECT emt.make_ns(m.week_year, m.[day], 0) AS u) x
WHERE ISNULL(emt.moon_ns(x.u), -1) = ISNULL(m.moon, -1) AND ISNULL(emt.day_of_moon_ns(x.u), -1) = ISNULL(m.day_of_moon, -1)
  AND ISNULL(emt.moon_ns(x.u + 86399999999999), -1) = ISNULL(m.moon, -1)
  AND emt_test.neq(emt.words_ns(x.u, N'moon'), m.words) = 1 AND emt.parse_words_ns(m.words) = x.u AND emt.try_parse_words_ns(m.words) = x.u;
EXEC emt_test.expect N'moons: moon, day_of_moon, the moon words style and its reading, every row', @n, 377;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.moons') WITH (week_year int, [day] int, moon int) m WHERE m.moon IS NULL;
EXEC emt_test.expect N'moons: leap-week rows (no moon)', @n, 8;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.moons') WITH (week_year int, [day] int, moon int, day_of_moon int, words nvarchar(100)) m
CROSS APPLY (SELECT emt.try_to_datetimeoffset(emt.make_ns(m.week_year, m.[day], 0)) AS t) x
WHERE x.t IS NOT NULL AND ISNULL(emt.moon(x.t), -1) = ISNULL(m.moon, -1) AND ISNULL(emt.day_of_moon(x.t), -1) = ISNULL(m.day_of_moon, -1)
  AND emt_test.neq(emt.words(x.t, N'moon'), m.words) = 1 AND emt.parse_words(m.words) = x.t;
EXEC emt_test.expect N'moons via datetimeoffset (rows inside years 1-9999)', @n, 375;
SELECT @n = COUNT(*) FROM emt_test.doc CROSS APPLY OPENJSON(j, '$.moons_bad') b WHERE emt.try_parse_words_ns(b.value) IS NULL AND emt.try_parse_words(b.value) IS NULL;
EXEC emt_test.expect N'moons_bad: try_parse_words_ns gives NULL', @n, 14;
EXEC emt_test.count_raises N'$.moons_bad', N'emt.parse_words_ns(@s)', @n OUTPUT;
EXEC emt_test.expect N'moons_bad: emt.parse_words_ns stops with the emt error', @n, 14;
DECLARE @r bit;
SET @n = 0;
IF emt.duration_words_ns(1800000000000, N'auto', N'short', 0) = N'2 centi' SET @n += 1;          -- 30 minutes
IF emt_test.neq(emt.duration_words_ns(1728000000000, N'cd', N'formal', 0), N'2 centidays') = 1 SET @n += 1;
IF emt_test.neq(emt.duration_words_ns(8640000000000, N'auto', N'formal', 0), N'1 deciday') = 1 SET @n += 1;
IF emt_test.neq(emt.duration_words_ns(-86400000000000, N'auto', N'formal', 0), N'-1 day') = 1 SET @n += 1;
IF emt_test.neq(emt.duration_words_ns(86400000, NCHAR(181) + N'd', N'short', 0), N'1 micro') = 1 SET @n += 1;
IF emt.duration_ns(1728000000000, N'cd', 0) = '2cd' AND emt.duration_ns(8640000000000, N'dd', 0) = '1dd' SET @n += 1;
IF emt.unit_ns(NCHAR(181) + N'd') = 86400000 AND emt.duration_words_ns(NULL, N'auto', N'short', 0) IS NULL SET @n += 1;
IF emt.try_parse_duration_words_ns(N'2' + NCHAR(160) + N'centi') IS NULL AND emt.try_parse_duration_words_ns(N'2m days') IS NULL
   AND emt.try_parse_duration_words_ns(N'2 CENTI') IS NULL SET @n += 1;
IF emt_test.neq(emt.words_ns(emt.make_ns(2026, 346, 0), N'moon'), N'moon 13, day 11, 2026') = 1 SET @n += 1;
EXEC emt_test.expect N'draft 7 spot checks', @n, 9;
SET @n = 0;
EXEC emt_test.raises N'emt.unit_ns(N''D'')', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.unit_ns(N''day'')', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.duration_words_ns(1, N''hd'', N''short'', 0)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.duration_words_ns(1, N''auto'', N''Short'', 0)', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.raises N'emt.words_ns(0, N''Moon'')', N'', @r OUTPUT; SET @n += @r;
EXEC emt_test.expect N'draft 7 error paths stop with the emt error (245)', @n, 5;
GO

-- ---------- 6. determinism in practice ----------
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt') AND type = 'FN' AND name <> N'now'
  AND OBJECTPROPERTY(object_id, 'IsDeterministic') = 1 AND OBJECTPROPERTY(object_id, 'IsPrecise') = 1
  AND OBJECTPROPERTY(object_id, 'IsSchemaBound') = 1 AND OBJECTPROPERTY(object_id, 'SystemDataAccess') = 0
  AND OBJECTPROPERTY(object_id, 'UserDataAccess') = 0;
DECLARE @all bigint = (SELECT COUNT(*) FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt') AND type = 'FN' AND name <> N'now');
EXEC emt_test.expect N'every function except emt.now is deterministic, precise and schema-bound', @n, @all;
SET @n = (SELECT COUNT(*) FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt') AND name IN (N'year', N'year_ns'));
EXEC emt_test.expect N'no function is called plain year', @n, 0;
SET @n = OBJECTPROPERTY(OBJECT_ID(N'emt.now'), 'IsDeterministic');
EXEC emt_test.expect N'emt.now is (correctly) not deterministic', @n, 0;
GO
CREATE TABLE emt_test.events (
    id        int IDENTITY PRIMARY KEY,
    at        datetimeoffset(7) NOT NULL,
    at_utc    datetime2(7) NULL,
    stamp     AS emt.stamp(at, 5) PERSISTED,
    week_year AS emt.week_year(at) PERSISTED,
    [day]     AS emt.[day](at) PERSISTED,
    stamp_utc AS emt.stamp(at_utc, 5) PERSISTED,
    label     nvarchar(40) NULL CONSTRAINT events_label_is_emt CHECK (label IS NULL OR emt.is_valid(label) = 1)
);
CREATE INDEX events_emt_day ON emt_test.events (week_year, [day]);
CREATE INDEX events_emt_stamp ON emt_test.events (stamp);
CREATE INDEX events_emt_stamp_utc ON emt_test.events (stamp_utc);
INSERT emt_test.events (at, at_utc) SELECT t, t2 FROM emt_test.native;
INSERT emt_test.events (at, label) VALUES ('2026-12-10T12:48:57.6Z', N'2026@346.534');
GO
DECLARE @n bigint, @r bit = 0;
SELECT @n = COUNT(DISTINCT n.unix_ns) FROM emt_test.events e JOIN emt_test.native n ON n.t = e.at
WHERE e.label IS NULL AND emt_test.eq(e.stamp, n.stamp5) = 1 AND emt_test.eq(e.stamp_utc, n.stamp5) = 1 AND e.week_year = n.week_year AND e.[day] = n.[day];
EXEC emt_test.expect N'persisted computed columns (datetimeoffset and datetime2) match the vectors', @n, 6209;
SELECT @n = COUNT(*) FROM emt_test.events WITH (INDEX (events_emt_day)) WHERE week_year = 2026 AND [day] = 346;
DECLARE @want bigint = (SELECT COUNT(*) + 1 FROM emt_test.native WHERE week_year = 2026 AND [day] = 346);
EXEC emt_test.expect N'index on the persisted week_year/day columns returns that day', @n, @want;
BEGIN TRY
    INSERT emt_test.events (at, label) VALUES (SYSUTCDATETIME(), N'someone@example.com');
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() = 547 SET @r = 1;
END CATCH;
SET @n = @r;
EXEC emt_test.expect N'CHECK (emt.is_valid(label) = 1) rejects a non-stamp', @n, 1;
SET @r = 0;
BEGIN TRY
    EXEC (N'DROP FUNCTION emt.stamp');
END TRY
BEGIN CATCH
    SET @r = 1;
END CATCH;
SET @n = @r;
EXEC emt_test.expect N'schema binding: a function a computed column depends on cannot be dropped', @n, 1;
GO
-- identical answers under different session settings
SELECT t, emt.stamp(t, 9) AS s, emt.mjd(t, 5) AS m, emt.week_year(t) AS wy, emt.[day](t) AS d, emt.[weekday](t) AS wd, emt.unix_ns(t) AS ns
INTO emt_test.snapshot FROM emt_test.native;
GO
SET DATEFIRST 3; SET LANGUAGE German; SET DATEFORMAT dmy;
GO
DECLARE @n bigint;
SELECT @n = COUNT(*) FROM emt_test.snapshot
WHERE emt_test.eq(emt.stamp(t, 9), s) = 1 AND emt_test.eq(emt.mjd(t, 5), m) = 1 AND emt.week_year(t) = wy AND emt.[day](t) = d
  AND emt.[weekday](t) = wd AND emt.unix_ns(t) = ns AND emt.to_datetimeoffset(ns) = t AND emt.parse(emt.stamp(t, 12)) = t;
EXEC emt_test.expect N'same answers under SET DATEFIRST 3, LANGUAGE German, DATEFORMAT dmy', @n, 6209;
GO
SET LANGUAGE us_english; SET DATEFIRST 7; SET DATEFORMAT mdy;
GO
-- ---------- privileges: a user without EXECUTE is refused; GRANT EXECUTE ON SCHEMA::emt is enough ----------
IF USER_ID(N'emt_test_reader') IS NOT NULL DROP USER emt_test_reader;
CREATE USER emt_test_reader WITHOUT LOGIN;
GO
DECLARE @n bigint = 0, @s varchar(64);
EXECUTE AS USER = N'emt_test_reader';
BEGIN TRY
    SET @s = emt.stamp_ns(0, 3);
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() = 229 SET @n += 1;    -- EXECUTE permission was denied
END CATCH;
REVERT;
GRANT EXECUTE ON SCHEMA::emt TO emt_test_reader;
EXECUTE AS USER = N'emt_test_reader';
SET @s = emt.words_ns(emt.parse_ns(N'2026@346.534'), N'quarter');
REVERT;
IF @s = 'the 11th Thursday of Q4 2026' SET @n += 1;
DROP USER emt_test_reader;
EXEC emt_test.expect N'privileges: refused without EXECUTE, works after GRANT EXECUTE ON SCHEMA::emt', @n, 2;
GO
-- ---------- clean up (the emt functions cannot be re-installed while test objects depend on them) ----------
DECLARE @sql nvarchar(max) = N'';
SELECT @sql += N'DROP TABLE emt_test.' + QUOTENAME(name) + N';' FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt_test') AND type = 'U';
SELECT @sql += N'DROP PROCEDURE emt_test.' + QUOTENAME(name) + N';' FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt_test') AND type = 'P';
SELECT @sql += N'DROP FUNCTION emt_test.' + QUOTENAME(name) + N';' FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt_test') AND type = 'FN';
EXEC (@sql);
GO
PRINT 'ALL SQL SERVER TESTS PASSED';
GO
