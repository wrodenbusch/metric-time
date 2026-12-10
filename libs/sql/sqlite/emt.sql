-- Earth Metric Time for SQLite (3.8.3 or later): a view, because SQLite has no SQL functions.
--
-- Contract: define a view (or table) called emt_source with two columns,
--
--     CREATE VIEW emt_source AS SELECT rowid AS id, created_ns AS unix_ns FROM my_table;
--
-- where unix_ns is INTEGER nanoseconds since 1970-01-01T00:00:00Z (from Unix seconds: s * 1000000000;
-- from milliseconds: ms * 1000000). Then  SELECT * FROM emt_view  gives every field and every
-- written form for each row. emt_view may be created before emt_source exists. To serve several
-- tables, copy this file with the two names changed.
--
-- Range: SQLite integers are 64-bit, so unix_ns covers 1677-09-21 to 2262-04-11 only.
-- All arithmetic is integer arithmetic with FLOOR division (SQLite's / and % truncate toward
-- zero, hence the ((x % n) + n) % n forms). Fractions are truncated, never rounded.
-- The year number is the ISO 8601 week-numbering year: the column is week_year, never "year".
-- Days, weeks, weekdays and quarters count from 0 (weekday 0 = Monday).
--
-- This file formats only. It does not parse stamps: do that in the application with one of the
-- language libraries.

DROP VIEW IF EXISTS emt_view;

CREATE VIEW emt_view AS
WITH
a AS (  -- unix day and nanoseconds of day (floor division by 86 400 000 000 000)
    SELECT id, unix_ns,
           ((unix_ns % 86400000000000) + 86400000000000) % 86400000000000 AS ns_of_day
    FROM emt_source
    WHERE typeof(unix_ns) = 'integer'          -- never a REAL: no floating-point instants
),
b AS (
    SELECT *, (unix_ns - ns_of_day) / 86400000000000 AS unix_day FROM a
),
c AS (  -- 0 = Monday; 1970-01-01 was a Thursday
    SELECT *, ((unix_day + 3) % 7 + 7) % 7 AS weekday FROM b
),
d AS (  -- the Thursday of this week, as days since 0000-03-01
    SELECT *, unix_day - weekday + 3 + 719468 AS z FROM c
),
e AS (
    SELECT *, ((z % 146097) + 146097) % 146097 AS doe FROM d
),
f AS (
    SELECT *, (z - doe) / 146097 AS era, (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 AS yoe FROM e
),
g AS (  -- proleptic Gregorian year of that Thursday = the week-year
    SELECT *, yoe + era * 400 + ((5 * (doe - (365 * yoe + yoe / 4 - yoe / 100)) + 2) / 153 >= 10) AS week_year FROM f
),
h AS (  -- 4 January of the week-year and of the next one, as unix days
    SELECT *,
        ((week_year - 1 - (((week_year - 1) % 400) + 400) % 400) / 400) * 146097
            + ((((week_year - 1) % 400) + 400) % 400) * 365
            + ((((week_year - 1) % 400) + 400) % 400) / 4
            - ((((week_year - 1) % 400) + 400) % 400) / 100 + 309 - 719468 AS jan4,
        ((week_year - (((week_year) % 400) + 400) % 400) / 400) * 146097
            + ((((week_year) % 400) + 400) % 400) * 365
            + ((((week_year) % 400) + 400) % 400) / 4
            - ((((week_year) % 400) + 400) % 400) / 100 + 309 - 719468 AS next_jan4
    FROM g
),
i AS (  -- day 0 is the Monday of the week containing 4 January
    SELECT *, jan4 - ((jan4 + 3) % 7 + 7) % 7 AS year_start,
              next_jan4 - ((next_jan4 + 3) % 7 + 7) % 7 AS next_year_start
    FROM h
),
j AS (
    SELECT *, unix_day - year_start AS day, unix_day + 40587 AS mjd_day,
           (CASE WHEN week_year < 0 THEN '-' ELSE '' END) || printf('%04d', abs(week_year)) AS y4,
           ns_of_day / 86400000000 AS f3,      -- first 3 fraction digits of the day
           ns_of_day / 864000000   AS f5,      -- first 5
           ns_of_day / 86400       AS f9       -- first 9
    FROM i
)
SELECT
    id, unix_ns, unix_day, ns_of_day,
    week_year, day, weekday,
    day / 7                                   AS week,
    day / 91                                  AS quarter,      -- 4 = the leap week
    day >= 364                                AS leap_week,
    next_year_start - year_start = 371        AS long_year,
    mjd_day,
    y4 || printf('@%03d', day)                AS date,
    y4 || printf('@%03d.%03d', day, f3)       AS stamp3,
    y4 || printf('@%03d.%05d', day, f5)       AS stamp5,
    y4 || printf('@%03d.%09d', day, f9)       AS stamp9,
    y4 || printf('emt%03d.%03d', day, f3)     AS restricted3,  -- only where '@' is forbidden
    y4 || printf('emt%03d.%05d', day, f5)     AS restricted5,
    y4 || printf('%%40%03d.%03d', day, f3)    AS url3,         -- inside a URL path or query
    y4 || printf('%%40%03d.%05d', day, f5)    AS url5,
    printf('@%03d.%03d', day, f3)             AS short3,       -- display only, never stored
    printf('%03demt', f3)                     AS time3,
    printf('%03d.%02demt', f3, f5 % 100)      AS time5,
    printf('.%03d', f3)                       AS clock3,       -- clock faces only
    printf('.%05d', f5)                       AS clock5,
    -- the true MJD, truncated toward minus infinity
    printf('mjd%d', mjd_day)                  AS mjd0,
    CASE WHEN mjd_day >= 0 THEN printf('mjd%d.%03d', mjd_day, f3)
         WHEN f3 = 0       THEN printf('mjd-%d.000', -mjd_day)
         ELSE                   printf('mjd-%d.%03d', -mjd_day - 1, 1000 - f3) END AS mjd3,
    CASE WHEN mjd_day >= 0 THEN printf('mjd%d.%05d', mjd_day, f5)
         WHEN f5 = 0       THEN printf('mjd-%d.00000', -mjd_day)
         ELSE                   printf('mjd-%d.%05d', -mjd_day - 1, 100000 - f5) END AS mjd5
FROM j;
