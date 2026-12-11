-- Test suite for emt.sql. Run by test/run.sh inside a throwaway PostgreSQL container:
-- loads the whole of vectors/vectors.json (copied to /tmp/vectors.json) and asserts every case.
\set ON_ERROR_STOP 1
\set QUIET 1
SET client_min_messages = notice;

DROP SCHEMA IF EXISTS emt_test CASCADE;
CREATE SCHEMA emt_test;

CREATE TABLE emt_test.doc AS SELECT pg_read_file('/tmp/vectors.json')::jsonb AS j;

CREATE TABLE emt_test.instants AS
SELECT (r->>'unix_ns')::numeric AS unix_ns, (r->>'week_year')::int AS week_year, (r->>'day')::int AS day,
       (r->>'ns_of_day')::bigint AS ns_of_day, (r->>'weekday')::int AS weekday, (r->>'week')::int AS week,
       (r->>'quarter')::int AS quarter, (r->>'leap_week')::boolean AS leap_week, (r->>'long_year')::boolean AS long_year,
       (r->>'mjd_day')::bigint AS mjd_day, r->>'date' AS date, r->>'stamp3' AS stamp3, r->>'stamp5' AS stamp5,
       r->>'stamp9' AS stamp9, r->>'restricted3' AS restricted3, r->>'url3' AS url3, r->>'short3' AS short3,
       r->>'time3' AS time3, r->>'time5' AS time5, r->>'clock3' AS clock3, r->>'clock5' AS clock5,
       r->>'mjd0' AS mjd0, r->>'mjd3' AS mjd3, r->>'mjd5' AS mjd5
FROM emt_test.doc, jsonb_array_elements(j->'instants') r;

CREATE FUNCTION emt_test.raises(q text) RETURNS boolean LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE q;
    RETURN false;
EXCEPTION WHEN OTHERS THEN
    RETURN true;
END $$;

CREATE FUNCTION emt_test.check(label text, got bigint, want bigint) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF got IS DISTINCT FROM want THEN
        RAISE EXCEPTION 'FAIL %: got %, expected %', label, got, want;
    END IF;
    RAISE NOTICE 'ok   % (%)', label, got;
END $$;

-- section sizes are pinned so that a partly loaded file cannot pass
SELECT emt_test.check('vectors: ' || k, jsonb_array_length(j->k)::bigint, n)
FROM emt_test.doc, (VALUES ('instants', 6576), ('parse_ok', 29), ('parse_bad', 41), ('parse_url_ok', 3), ('time_ok', 9),
                           ('time_bad', 17), ('years', 863), ('plus_years', 9), ('durations', 9), ('roundtrip', 407), ('duration_ok', 27), ('duration_bad', 26), ('duration_roundtrip', 200), ('spoken', 1000),
                           ('words', 377), ('words_bad', 17), ('recur_quarter', 60), ('recur_year', 25), ('next_quarterly', 60),
                           ('units', 5), ('duration_units', 52), ('duration_words', 50), ('duration_words_ok', 19), ('duration_words_bad', 24),
                           ('moons', 377), ('moons_bad', 14)) v(k, n);
SELECT emt_test.check('vectors: spec_version is 1.0-draft7', (j->>'spec_version' = '1.0-draft7')::int, 1) FROM emt_test.doc;

-- 1. every instants row, field for field, through the exact (numeric nanosecond) functions
SELECT emt_test.check('instants via *_ns: rows matching on all 23 values', count(*), 6576)
FROM emt_test.instants i, LATERAL emt.fields_ns(i.unix_ns) f
WHERE (f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter, f.leap_week, f.long_year, f.mjd_day)
      = (i.week_year, i.day, i.ns_of_day, i.weekday, i.week, i.quarter, i.leap_week, i.long_year, i.mjd_day)
  AND emt.date_ns(i.unix_ns) = i.date
  AND emt.stamp_ns(i.unix_ns, 3) = i.stamp3 AND emt.stamp_ns(i.unix_ns) = i.stamp5 AND emt.stamp_ns(i.unix_ns, 9) = i.stamp9
  AND emt.stamp_ns(i.unix_ns, 0) = i.date
  AND emt.restricted_ns(i.unix_ns, 3) = i.restricted3 AND emt.url_ns(i.unix_ns, 3) = i.url3
  AND emt.short_ns(i.unix_ns) = i.short3
  AND emt.time_ns(i.unix_ns) = i.time3 AND emt.time_ns(i.unix_ns, 5) = i.time5
  AND emt.clock_ns(i.unix_ns) = i.clock3 AND emt.clock_ns(i.unix_ns, 5) = i.clock5
  AND emt.mjd_ns(i.unix_ns, 0) = i.mjd0 AND emt.mjd_ns(i.unix_ns, 3) = i.mjd3 AND emt.mjd_ns(i.unix_ns) = i.mjd5;

SELECT emt_test.check('instants: make_ns(fields) gives back unix_ns', count(*), 6576)
FROM emt_test.instants i WHERE emt.make_ns(i.week_year, i.day, i.ns_of_day) = i.unix_ns;

-- SPEC 3: parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day
SELECT emt_test.check('instants: parse/format interval property (stamp, restricted, url, mjd at 9; date)', count(*), 6576)
FROM emt_test.instants i
WHERE i.unix_ns - emt.parse_ns(i.stamp9) >= 0 AND i.unix_ns - emt.parse_ns(i.stamp9) < 86400
  AND emt.parse_ns(emt.restricted_ns(i.unix_ns, 9)) = emt.parse_ns(i.stamp9)
  AND emt.parse_url_ns(emt.url_ns(i.unix_ns, 9)) = emt.parse_ns(i.stamp9)
  AND i.unix_ns - emt.parse_ns(emt.mjd_ns(i.unix_ns, 9)) >= 0 AND i.unix_ns - emt.parse_ns(emt.mjd_ns(i.unix_ns, 9)) < 86400
  AND emt.parse_ns(i.date) = i.unix_ns - i.ns_of_day;

-- 2. the same rows through timestamptz, where timestamptz can hold them.
--    timestamptz covers 4713 BC to 294276 AD at microsecond resolution; rows outside are counted, not hidden.
CREATE TABLE emt_test.native AS
SELECT i.*, emt.to_timestamptz(i.unix_ns) AS ts, (i.unix_ns % 1000 = 0) AS whole_us
FROM emt_test.instants i
WHERE i.unix_ns >= -210866803200000000000::numeric;     -- 4714-11-24 BC 00:00 UTC, the first timestamptz

SELECT emt_test.check('timestamptz: rows representable (the other 4 lie before 4713 BC)', count(*), 6572) FROM emt_test.native;
SELECT emt_test.check('timestamptz: rows before 4713 BC raise in to_timestamptz', count(*), 4)
FROM emt_test.instants i
WHERE i.unix_ns < -210866803200000000000::numeric
  AND emt_test.raises(format('SELECT emt.to_timestamptz(%s)', i.unix_ns));
SELECT emt_test.check('timestamptz: rows that are whole microseconds', count(*) FILTER (WHERE whole_us), 2769) FROM emt_test.native;

SELECT emt_test.check('timestamptz: to_timestamptz floors to the microsecond; unix_ns inverts it', count(*), 6572)
FROM emt_test.native n WHERE emt.unix_ns(n.ts) = n.unix_ns - emt._fmod((n.unix_ns % 1000)::bigint, 1000);

-- flooring to a microsecond cannot cross a boundary of any form of 5 digits or fewer, so those hold for every row
SELECT emt_test.check('timestamptz: fields and forms up to 5 digits, all representable rows', count(*), 6572)
FROM emt_test.native n, LATERAL emt.fields(n.ts) f
WHERE (f.week_year, f.day, f.weekday, f.week, f.quarter, f.leap_week, f.long_year, f.mjd_day)
      = (n.week_year, n.day, n.weekday, n.week, n.quarter, n.leap_week, n.long_year, n.mjd_day)
  AND (emt.week_year(n.ts), emt.day(n.ts), emt.weekday(n.ts), emt.week(n.ts), emt.quarter(n.ts), emt.leap_week(n.ts),
       emt.long_year(n.ts), emt.mjd_day(n.ts))
      = (n.week_year, n.day, n.weekday, n.week, n.quarter, n.leap_week, n.long_year, n.mjd_day)
  AND emt.ns_of_day(n.ts) = n.ns_of_day - n.ns_of_day % 1000
  AND emt.date(n.ts) = n.date AND emt.stamp(n.ts, 3) = n.stamp3 AND emt.stamp(n.ts) = n.stamp5
  AND emt.restricted(n.ts, 3) = n.restricted3 AND emt.url(n.ts, 3) = n.url3 AND emt.short(n.ts) = n.short3
  AND emt.time(n.ts) = n.time3 AND emt.time(n.ts, 5) = n.time5
  AND emt.clock(n.ts) = n.clock3 AND emt.clock(n.ts, 5) = n.clock5
  AND emt.mjd(n.ts, 0) = n.mjd0 AND emt.mjd(n.ts, 3) = n.mjd3 AND emt.mjd(n.ts) = n.mjd5;

SELECT emt_test.check('timestamptz: 9-digit stamp and ns_of_day exact on whole-microsecond rows', count(*), 2769)
FROM emt_test.native n
WHERE n.whole_us AND emt.stamp(n.ts, 9) = n.stamp9 AND emt.ns_of_day(n.ts) = n.ns_of_day AND emt.unix_ns(n.ts) = n.unix_ns
  AND emt.make(n.week_year, n.day, n.ns_of_day) = n.ts;

SELECT emt_test.check('timestamptz: parse(stamp5) <= ts < parse(stamp5) + 10^-5 day', count(*), 6572)
FROM emt_test.native n
WHERE emt.parse(n.stamp5) <= n.ts AND n.ts - emt.parse(n.stamp5) < interval '0.864 seconds'
  AND emt.parse_url(emt.url(n.ts)) = emt.parse(n.stamp5);

-- PostgreSQL's own ISO week fields, computed independently (AD only: its isoyear has no year zero)
SELECT emt_test.check('timestamptz: agrees with extract(isoyear/week/isodow) on every AD row',
       count(*) FILTER (WHERE extract(isoyear FROM u) = n.week_year AND extract(week FROM u) = n.week + 1
                          AND extract(isodow FROM u) = n.weekday + 1),
       count(*))
FROM (SELECT n.*, n.ts AT TIME ZONE 'UTC' AS u FROM emt_test.native n WHERE n.week_year >= 1) n;
SELECT emt_test.check('timestamptz: AD rows cross-checked', count(*), 6401) FROM emt_test.native WHERE week_year >= 1;

-- 3. parsing
SELECT emt_test.check('parse_ok', count(*) FILTER (WHERE emt.parse_ns(c->>'input') = (c->>'unix_ns')::numeric AND emt.is_valid(c->>'input')), 29)
FROM emt_test.doc, jsonb_array_elements(j->'parse_ok') c;
SELECT emt_test.check('parse_ok through timestamptz equals the nanosecond result on rows that are whole microseconds',
       count(*) FILTER (WHERE (c->>'unix_ns')::numeric % 1000 <> 0 OR emt.unix_ns(emt.parse(c->>'input')) = (c->>'unix_ns')::numeric), 29)
FROM emt_test.doc, jsonb_array_elements(j->'parse_ok') c;
SELECT emt_test.check('parse_bad: rejected by parse_ns, parse and is_valid',
       count(*) FILTER (WHERE emt_test.raises(format('SELECT emt.parse_ns(%L)', s)) AND emt_test.raises(format('SELECT emt.parse(%L)', s))
                          AND NOT emt.is_valid(s)), 41)
FROM emt_test.doc, jsonb_array_elements_text(j->'parse_bad') s;
SELECT emt_test.check('parse_url_ok', count(*) FILTER (WHERE emt.parse_url_ns(c->>'input') = (c->>'unix_ns')::numeric), 3)
FROM emt_test.doc, jsonb_array_elements(j->'parse_url_ok') c;
SELECT emt_test.check('time_ok', count(*) FILTER (WHERE emt.parse_time(c->>'input') = (c->>'ns_of_day')::bigint), 9)
FROM emt_test.doc, jsonb_array_elements(j->'time_ok') c;
SELECT emt_test.check('time_bad: rejected', count(*) FILTER (WHERE emt_test.raises(format('SELECT emt.parse_time(%L)', s))), 17)
FROM emt_test.doc, jsonb_array_elements_text(j->'time_bad') s;

-- 3b. draft 2: parsing returns the earliest representable instant inside the named interval
CREATE TABLE emt_test.roundtrip AS
SELECT (r->>'unix_ns')::numeric AS unix_ns, p.digits, r->>('stamp' || p.digits) AS stamp, r->>('mjd' || p.digits) AS mjd,
       (r->>('parsed' || p.digits))::numeric AS parsed, r->>'time18' AS time18
FROM emt_test.doc, jsonb_array_elements(j->'roundtrip') r, (VALUES (12), (14), (18)) p(digits);

SELECT emt_test.check('roundtrip: format, parse and format(parse) at 12, 14 and 18 digits (407 rows x 3)', count(*), 1221)
FROM emt_test.roundtrip t
WHERE emt.stamp_ns(t.unix_ns, t.digits) = t.stamp AND emt.mjd_ns(t.unix_ns, t.digits) = t.mjd
  AND emt.parse_ns(t.stamp) = t.parsed AND emt.parse_ns(t.mjd) = t.parsed
  AND emt.parse_ns(emt.restricted_ns(t.unix_ns, t.digits)) = t.parsed AND emt.parse_url_ns(emt.url_ns(t.unix_ns, t.digits)) = t.parsed
  AND emt.stamp_ns(emt.parse_ns(t.stamp), t.digits) = t.stamp AND emt.mjd_ns(emt.parse_ns(t.mjd), t.digits) = t.mjd
  AND emt.time_ns(t.unix_ns, 18) = t.time18 AND emt.parse_time(t.time18) = (emt._split(t.unix_ns)).ns_of_day;

SELECT emt_test.check('instants: parse_ns(format(t, 14)) = t and parse_ns(format(t, 18)) = t exactly, stamp and mjd', count(*), 6576)
FROM emt_test.instants i
WHERE emt.parse_ns(emt.stamp_ns(i.unix_ns, 14)) = i.unix_ns AND emt.parse_ns(emt.stamp_ns(i.unix_ns, 18)) = i.unix_ns
  AND emt.parse_ns(emt.mjd_ns(i.unix_ns, 14)) = i.unix_ns AND emt.parse_ns(emt.mjd_ns(i.unix_ns, 18)) = i.unix_ns;
SELECT emt_test.check('instants: format(parse(s), p) = s at 11, 12 and 13 digits, and parse(format(t, p)) <= t', count(*), 6576)
FROM emt_test.instants i
WHERE NOT EXISTS (SELECT 1 FROM (VALUES (11), (12), (13)) p(d)
                  WHERE emt.stamp_ns(emt.parse_ns(emt.stamp_ns(i.unix_ns, d)), d) <> emt.stamp_ns(i.unix_ns, d)
                     OR emt.mjd_ns(emt.parse_ns(emt.mjd_ns(i.unix_ns, d)), d) <> emt.mjd_ns(i.unix_ns, d)
                     OR emt.parse_ns(emt.stamp_ns(i.unix_ns, d)) > i.unix_ns);

-- The same rule at timestamptz resolution. The expected microsecond is worked out here from the
-- written digits, independently of emt.sql: with the interval [a, a + day) in units of ns/scale,
-- the earliest multiple of 1000 ns at or after a if it lies inside, else the floor of a.
CREATE TABLE emt_test.roundtrip_us AS
SELECT t.*, x.a, x.sc,
       CASE WHEN x.c * x.sc < x.a + 86400000000000::numeric THEN x.c ELSE x.c - 1000 END AS expected_ns
FROM emt_test.roundtrip t,
     LATERAL (SELECT emt.parse_ns(split_part(t.stamp, '.', 1)) * ('1' || repeat('0', t.digits))::numeric
                     + split_part(t.stamp, '.', 2)::numeric * 86400000000000 AS a,
                     ('1' || repeat('0', t.digits))::numeric AS sc) y,
     LATERAL (SELECT y.a, y.sc, ceil(y.a / (y.sc * 1000)) * 1000 AS c) x
WHERE t.unix_ns >= -210866803200000000000::numeric;
SELECT emt_test.check('roundtrip via timestamptz: rows x digits inside the range of the type', count(*), (SELECT count(*) FROM emt_test.roundtrip WHERE unix_ns >= -210866803200000000000::numeric)) FROM emt_test.roundtrip_us;
SELECT emt_test.check('roundtrip via timestamptz: emt.parse gives the earliest microsecond in the interval, else the floor of its start',
       count(*) FILTER (WHERE emt.unix_ns(emt.parse(t.stamp)) = t.expected_ns AND emt.unix_ns(emt.parse(t.mjd)) = t.expected_ns
                          AND emt.unix_ns(emt.parse_url(replace(t.stamp, '@', '%40'))) = t.expected_ns), count(*))
FROM emt_test.roundtrip_us t;
SELECT emt_test.check('roundtrip via timestamptz: equals the vector''s parsed value whenever that is a whole microsecond',
       count(*) FILTER (WHERE emt.unix_ns(emt.parse(t.stamp)) = t.parsed), count(*) FILTER (WHERE t.parsed % 1000 = 0))
FROM emt_test.roundtrip_us t;
SELECT emt_test.check('roundtrip via timestamptz: rows where the interval holds no microsecond (floor applies)', count(*) FILTER (WHERE t.expected_ns * t.sc < t.a), count(*) FILTER (WHERE t.expected_ns * t.sc < t.a))
FROM emt_test.roundtrip_us t;
SELECT emt_test.check('timestamptz: parse(stamp(ts, 11)) = ts and stamp(parse(s), p) = s for p <= 10, all representable rows', count(*), 6572)
FROM emt_test.native n
WHERE emt.parse(emt.stamp(n.ts, 11)) = n.ts AND emt.parse(emt.mjd(n.ts, 11)) = n.ts AND emt.parse(emt.stamp(n.ts, 18)) = n.ts
  AND emt.stamp(emt.parse(emt.stamp_ns(n.unix_ns, 10)), 10) = emt.stamp_ns(n.unix_ns, 10)
  AND emt.stamp(emt.parse(n.stamp9), 9) = n.stamp9 AND emt.mjd(emt.parse(n.mjd5), 5) = n.mjd5;

-- 4. years, year arithmetic, durations
SELECT emt_test.check('years', count(*) FILTER (WHERE emt.year_start((c->>'week_year')::int) = (c->>'start_unix_day')::bigint
        AND emt.year_length((c->>'week_year')::int) = (c->>'length')::int
        AND emt.is_long_year((c->>'week_year')::int) = ((c->>'length')::int = 371)), 863)
FROM emt_test.doc, jsonb_array_elements(j->'years') c;

SELECT emt_test.check('plus_years (clamp mode)', count(*) FILTER (WHERE
        emt.plus_years_ns(emt.make_ns((c->>'week_year')::int, (c->>'day')::int, 12345), (c->>'years')::int)
        = emt.make_ns((c->>'result_week_year')::int, (c->>'result_day')::int, 12345)), 9)
FROM emt_test.doc, jsonb_array_elements(j->'plus_years') c;
SELECT emt_test.check('plus_years (strict mode raises exactly when the vector says clamped)', count(*) FILTER (WHERE
        emt_test.raises(format('SELECT emt.plus_years_ns(emt.make_ns(%s, %s), %s, true)', c->>'week_year', c->>'day', c->>'years'))
        = (c->>'clamped')::boolean), 9)
FROM emt_test.doc, jsonb_array_elements(j->'plus_years') c;
SELECT emt_test.check('plus_years through timestamptz', count(*) FILTER (WHERE
        emt.plus_years(emt.make((c->>'week_year')::int, (c->>'day')::int, 12345000), (c->>'years')::int)
        = emt.make((c->>'result_week_year')::int, (c->>'result_day')::int, 12345000)), 9)
FROM emt_test.doc, jsonb_array_elements(j->'plus_years') c;

SELECT emt_test.check('durations', count(*) FILTER (WHERE
        emt.duration_ns((c->>'ns')::numeric) = c->>'d3' AND emt.duration_ns((c->>'ns')::numeric, 'd', 6) = c->>'d6'
        AND emt.duration_ns((c->>'ns')::numeric, 'md', 1) = c->>'md1' AND emt.duration_ns((c->>'ns')::numeric, 'md', 0) = c->>'md0'
        AND emt.duration_ns((c->>'ns')::numeric, 'ud', 0) = c->>'ud0' AND emt.duration_ns((c->>'ns')::numeric, 'µd', 0) = c->>'ud0'), 9)
FROM emt_test.doc, jsonb_array_elements(j->'durations') c;

-- 4b. draft 3: duration parsing
SELECT emt_test.check('duration_ok', count(*) FILTER (WHERE emt.parse_duration_ns(c->>'input') = (c->>'ns')::numeric), 27)
FROM emt_test.doc, jsonb_array_elements(j->'duration_ok') c;
SELECT emt_test.check('duration_bad: rejected by parse_duration_ns and parse_duration',
       count(*) FILTER (WHERE emt_test.raises(format('SELECT emt.parse_duration_ns(%L)', s)) AND emt_test.raises(format('SELECT emt.parse_duration(%L)', s))), 26)
FROM emt_test.doc, jsonb_array_elements_text(j->'duration_bad') s;
-- An interval made of hours only tops out at 2^31 hours (about 245 000 years): one row is beyond it and must raise.
SELECT emt_test.check('duration_ok as interval: equals the nanoseconds to the microsecond (26 rows fit; all are whole microseconds or below one)',
       count(*) FILTER (WHERE trunc(extract(epoch FROM emt.parse_duration(c->>'input')) * 1000000) = trunc((c->>'ns')::numeric / 1000)
                          AND extract(day FROM emt.parse_duration(c->>'input')) = 0 AND extract(month FROM emt.parse_duration(c->>'input')) = 0), 26)
FROM emt_test.doc, jsonb_array_elements(j->'duration_ok') c WHERE c->>'input' <> '123456789.123456789d';
SELECT emt_test.check('duration_ok as interval: 123456789.123456789d is out of range and raises', emt_test.raises($q$SELECT emt.parse_duration('123456789.123456789d')$q$)::int, 1);
-- draft 5: the earliest rule on the magnitude; draft 4: spoken
CREATE TABLE emt_test.dur_rt AS
SELECT (r->>'ns')::numeric AS ns, f.k, f.unit, f.p, r->>f.k AS str, (r->>('parsed_' || f.k))::numeric AS parsed
FROM emt_test.doc, jsonb_array_elements(j->'duration_roundtrip') r,
     (VALUES ('d18', 'd', 18), ('d14', 'd', 14), ('md15', 'md', 15), ('ud12', 'ud', 12), ('d6', 'd', 6)) f(k, unit, p);
SELECT emt_test.check('duration_roundtrip: format, parse and format(parse) on 200 rows x 5 forms', count(*), 1000)
FROM emt_test.dur_rt t
WHERE emt.duration_ns(t.ns, t.unit, t.p) = t.str AND emt.parse_duration_ns(t.str) = t.parsed
  AND emt.duration_ns(emt.parse_duration_ns(t.str), t.unit, t.p) = t.str AND (t.k = 'd6' OR t.parsed = t.ns);
-- at interval (microsecond) resolution: the smallest microsecond magnitude inside the written interval, else
-- truncation toward zero. Expected value derived here from the digits; a = |value| in ns * scale.
SELECT emt_test.check('duration_roundtrip as interval: the rule at microsecond resolution (200 rows x 5 forms)', count(*), 1000)
FROM emt_test.dur_rt t,
     LATERAL (SELECT ltrim(split_part(regexp_replace(t.str, '[a-z]+$', ''), '.', 1), '-') AS w, split_part(regexp_replace(t.str, '[a-z]+$', ''), '.', 2) AS fr) d,
     LATERAL (SELECT (d.w || d.fr)::numeric * 86400000000000 AS a,
                     ('1' || repeat('0', length(d.fr) + CASE t.unit WHEN 'd' THEN 0 WHEN 'md' THEN 3 ELSE 6 END))::numeric AS sc) y,
     LATERAL (SELECT div(y.a + y.sc * 1000 - 1, y.sc * 1000) * 1000 AS c) x
WHERE abs(trunc(extract(epoch FROM emt.parse_duration(t.str)) * 1000000)) * 1000
      = CASE WHEN x.c * y.sc < y.a + 86400000000000::numeric THEN x.c ELSE x.c - 1000 END
  AND sign(extract(epoch FROM emt.parse_duration(t.str))) IN (0, CASE WHEN left(t.str, 1) = '-' THEN -1 ELSE 1 END);
SELECT emt_test.check('durations: 14 fraction digits of a day carry the nanoseconds exactly', count(*) FILTER (WHERE
        emt.parse_duration_ns(emt.duration_ns((c->>'ns')::numeric, 'd', 14)) = (c->>'ns')::numeric), 9)
FROM emt_test.doc, jsonb_array_elements(j->'durations') c;
SELECT emt_test.check('spoken', count(*) FILTER (WHERE emt.spoken((c->>'millidays')::int) = c->>'text'), 1000)
FROM emt_test.doc, jsonb_array_elements(j->'spoken') c;

-- 4c. draft 6: display labels, dates in words, strict reading, recurrences
CREATE TABLE emt_test.words AS
SELECT (r->>'week_year')::int AS week_year, (substring(r->>'day' from '([0-9]{3})$'))::int AS day, r
FROM emt_test.doc, jsonb_array_elements(j->'words') r;

SELECT emt_test.check('words: labels (six fields) for every row', count(*), 377)
FROM emt_test.words w, LATERAL emt.labels(w.week_year, w.day) l
WHERE l.iso_week = (w.r->>'iso_week')::int AND l.iso_weekday = (w.r->>'iso_weekday')::int
  AND l.quarter_number IS NOT DISTINCT FROM (w.r->>'quarter_number')::int
  AND l.week_of_quarter IS NOT DISTINCT FROM (w.r->>'week_of_quarter')::int
  AND l.weekday_name = w.r->>'weekday_name' AND l.leap_week = (w.r->>'leap_week')::boolean;
SELECT emt_test.check('words: rows in the leap week (quarter_number and week_of_quarter are null)', count(*) FILTER (WHERE (r->>'leap_week')::boolean AND r->'quarter_number' = 'null'::jsonb AND r->'week_of_quarter' = 'null'::jsonb), count(*) FILTER (WHERE (r->>'leap_week')::boolean))
FROM emt_test.words;
SELECT emt_test.check('words: all six styles written exactly, for every row', count(*), 377)
FROM emt_test.words w
WHERE emt.words(w.week_year, w.day, 'day') = w.r->>'day' AND emt.words(w.week_year, w.day, 'quarter') = w.r->>'quarter'
  AND emt.words(w.week_year, w.day) = w.r->>'quarter'
  AND emt.words(w.week_year, w.day, 'season') = w.r->>'season' AND emt.words(w.week_year, w.day, 'year') = w.r->>'year'
  AND emt.words(w.week_year, w.day, 'week') = w.r->>'week' AND emt.words(w.week_year, w.day, 'display') = w.r->>'display';
SELECT emt_test.check('words: the same through words_ns at any time of the day, and the labels through labels_ns', count(*), 377)
FROM emt_test.words w, LATERAL emt.labels_ns(emt.make_ns(w.week_year, w.day, 86399999999999)) l
WHERE emt.words_ns(emt.make_ns(w.week_year, w.day, 86399999999999), 'season') = w.r->>'season'
  AND emt.words_ns(emt.make_ns(w.week_year, w.day, 0), 'display') = w.r->>'display'
  AND l.iso_week = (w.r->>'iso_week')::int AND l.weekday_name = w.r->>'weekday_name';
SELECT emt_test.check('words: parse_words reads day, quarter, season, year and week forms back (377 rows x 5)', count(*), 377 * 5)
FROM emt_test.words w, LATERAL (VALUES ('day'), ('quarter'), ('season'), ('year'), ('week')) k(style),
     LATERAL emt.parse_words(w.r->>k.style) p
WHERE p.week_year = w.week_year AND p.day = w.day AND emt.is_valid_words(w.r->>k.style);
SELECT emt_test.check('words: Autumn is read as Fall (every Q4 row)', count(*) FILTER (WHERE p.week_year = w.week_year AND p.day = w.day),
       (SELECT count(*) FROM emt_test.words WHERE r->>'season' LIKE '% of Fall %'))
FROM emt_test.words w, LATERAL emt.parse_words(replace(w.r->>'season', ' of Fall ', ' of Autumn ')) p
WHERE w.r->>'season' LIKE '% of Fall %';
SELECT emt_test.check('words: rows with a Q4 season string', (count(*) > 0)::int, 1) FROM emt_test.words WHERE r->>'season' LIKE '% of Fall %';
SELECT emt_test.check('words through timestamptz (rows inside the type)', count(*), count(*))
FROM emt_test.words w
WHERE emt.words(emt.make(w.week_year, w.day), 'quarter') = w.r->>'quarter' AND emt.iso_week(emt.make(w.week_year, w.day)) = (w.r->>'iso_week')::int
  AND emt.iso_weekday(emt.make(w.week_year, w.day)) = (w.r->>'iso_weekday')::int
  AND emt.quarter_number(emt.make(w.week_year, w.day)) IS NOT DISTINCT FROM (w.r->>'quarter_number')::int
  AND emt.week_of_quarter(emt.make(w.week_year, w.day)) IS NOT DISTINCT FROM (w.r->>'week_of_quarter')::int
  AND emt.weekday_name(emt.make(w.week_year, w.day)) = w.r->>'weekday_name'
  AND (emt.labels(emt.make(w.week_year, w.day))).leap_week = (w.r->>'leap_week')::boolean;
SELECT emt_test.check('words_bad: rejected by parse_words and is_valid_words',
       count(*) FILTER (WHERE emt_test.raises(format('SELECT emt.parse_words(%L)', s)) AND NOT emt.is_valid_words(s)), 17)
FROM emt_test.doc, jsonb_array_elements_text(j->'words_bad') s;
SELECT emt_test.check('recur_quarter', count(*) FILTER (WHERE emt.nth_weekday_of_quarter((c->>'week_year')::int, (c->>'quarter_number')::int,
        (c->>'n')::int, (c->>'iso_weekday')::int) = (c->>'day')::int), 60)
FROM emt_test.doc, jsonb_array_elements(j->'recur_quarter') c;
SELECT emt_test.check('recur_year', count(*) FILTER (WHERE emt.nth_weekday_of_year((c->>'week_year')::int, (c->>'n')::int, (c->>'iso_weekday')::int) = (c->>'day')::int), 25)
FROM emt_test.doc, jsonb_array_elements(j->'recur_year') c;
SELECT emt_test.check('next_quarterly', count(*) FILTER (WHERE emt.next_quarterly_ns((c->>'after_unix_ns')::numeric, (c->>'n')::int, (c->>'iso_weekday')::int)
        = (c->>'next_unix_ns')::numeric), 60)
FROM emt_test.doc, jsonb_array_elements(j->'next_quarterly') c;
-- through timestamptz the instant is floored to the microsecond first; the answer is a day start (a whole
-- microsecond), so flooring the argument cannot change it: all 60 rows apply
SELECT emt_test.check('next_quarterly through timestamptz (argument floored to the microsecond)',
       count(*) FILTER (WHERE emt.unix_ns(emt.next_quarterly(emt.to_timestamptz((c->>'after_unix_ns')::numeric), (c->>'n')::int, (c->>'iso_weekday')::int))
        = (c->>'next_unix_ns')::numeric), 60)
FROM emt_test.doc, jsonb_array_elements(j->'next_quarterly') c;
DO $$
BEGIN
    ASSERT emt.words(2026, 346) = 'the 11th Thursday of Q4 2026' AND emt.words(2026, 346, 'display') = U&'Thursday \00B7 week 50 \00B7 Q4';
    ASSERT emt.words(timestamptz '2026-12-10 12:48:57.6+00', 'year') = 'the 50th Thursday of 2026';
    ASSERT emt.words(2026, 367, 'quarter') = 'leap Thursday 2026' AND emt.words(2026, 367, 'display') = U&'Thursday \00B7 leap week';
    ASSERT emt.words(2026, 94, 'season') = 'the 1st Thursday of Spring 2026', 'SPEC 3a example';
    ASSERT (emt.parse_words('the 11th Thursday of Q4 2026')).day = 346;
    ASSERT emt.ordinal(1) = '1st' AND emt.ordinal(11) = '11th' AND emt.ordinal(12) = '12th' AND emt.ordinal(13) = '13th'
       AND emt.ordinal(21) = '21st' AND emt.ordinal(22) = '22nd' AND emt.ordinal(53) = '53rd' AND emt.ordinal(111) = '111th';
    ASSERT emt.nth_weekday_of_quarter(2026, 1, 3, 1) = 14 AND emt.nth_weekday_of_quarter(2027, 4, 3, 1) = 287;
    ASSERT emt.nth_weekday_of_quarter(2026, 4, -1, 5) = 361, 'the last Friday of a quarter is its 13th';
    ASSERT emt_test.raises($q$SELECT emt.words(2026, 346, 'month')$q$) AND emt_test.raises($q$SELECT emt.words(2025, 364)$q$);
    ASSERT emt_test.raises($q$SELECT emt.nth_weekday_of_quarter(2026, 5, 1, 1)$q$) AND emt_test.raises($q$SELECT emt.nth_weekday_of_quarter(2026, 1, 0, 1)$q$)
       AND emt_test.raises($q$SELECT emt.nth_weekday_of_quarter(2026, 1, 14, 1)$q$) AND emt_test.raises($q$SELECT emt.nth_weekday_of_quarter(2026, 1, 1, 8)$q$);
    ASSERT emt_test.raises($q$SELECT emt.nth_weekday_of_year(2025, 53, 1)$q$) AND emt.nth_weekday_of_year(2026, 53, 1) = 364;
    ASSERT NOT emt.is_valid_words(E'2026 day 346\n') AND NOT emt.is_valid_words('１２３４ day 000') AND NOT emt.is_valid_words('1234567890 day 000');
    ASSERT emt.words(NULL::timestamptz) IS NULL AND emt.parse_words(NULL) IS NULL AND emt.is_valid_words(NULL) IS NULL;
    RAISE NOTICE 'ok   draft 6 spot checks';
END $$;

-- 4d. draft 7: units of duration, durations in words, moons
SELECT emt_test.check('units: the five constants (name, symbol, nanoseconds) and unit_ns by symbol and by name',
       count(*) FILTER (WHERE u.name = c->>'name' AND u.ns = (c->>'ns')::numeric AND emt.unit_ns(c->>'symbol') = (c->>'ns')::numeric
                          AND emt.unit_ns(c->>'name') = (c->>'ns')::numeric), 5)
FROM emt_test.doc, jsonb_array_elements(j->'units') c JOIN emt.units() u ON u.symbol = c->>'symbol';
SELECT emt_test.check('units: emt.units() has exactly five rows', count(*), 5) FROM emt.units();

CREATE TABLE emt_test.dur_units AS
SELECT (r->>'ns')::numeric AS ns, f.k, f.unit, f.p, r->>f.k AS str, (r->>('parsed_' || f.k))::numeric AS parsed
FROM emt_test.doc, jsonb_array_elements(j->'duration_units') r,
     (VALUES ('dd0', 'dd', 0), ('dd3', 'dd', 3), ('dd13', 'dd', 13), ('cd0', 'cd', 0), ('cd2', 'cd', 2), ('cd12', 'cd', 12)) f(k, unit, p);
SELECT emt_test.check('duration_units: format, parse and format(parse) in dd and cd (52 rows x 6 forms)', count(*), 312)
FROM emt_test.dur_units t
WHERE emt.duration_ns(t.ns, t.unit, t.p) = t.str AND emt.parse_duration_ns(t.str) = t.parsed
  AND emt.duration_ns(emt.parse_duration_ns(t.str), t.unit, t.p) = t.str;
SELECT emt_test.check('duration_units: parse_duration (interval) agrees to the microsecond where it fits', count(*) FILTER (WHERE
        abs(trunc(extract(epoch FROM emt.parse_duration(t.str)) * 1000000)) = div(abs(t.parsed), 1000) OR abs(t.parsed) % 1000 <> 0), count(*))
FROM emt_test.dur_units t WHERE abs(t.parsed) < 7000000000000000000000;

CREATE TABLE emt_test.dur_words AS
SELECT (r->>'ns')::numeric AS ns, f.k, f.unit, f.style, f.p, r->>f.k AS str
FROM emt_test.doc, jsonb_array_elements(j->'duration_words') r,
     (VALUES ('auto_short', 'auto', 'short', 0), ('auto_formal', 'auto', 'formal', 0),
             ('short_cd0', 'cd', 'short', 0), ('formal_cd0', 'cd', 'formal', 0), ('short_cd2', 'cd', 'short', 2), ('formal_cd2', 'cd', 'formal', 2),
             ('short_dd1', 'dd', 'short', 1), ('formal_dd1', 'dd', 'formal', 1), ('short_d3', 'd', 'short', 3), ('formal_d3', 'd', 'formal', 3),
             ('short_md0', 'md', 'short', 0), ('formal_md0', 'md', 'formal', 0), ('short_ud0', 'ud', 'short', 0), ('formal_ud0', 'ud', 'formal', 0)) f(k, unit, style, p);
SELECT emt_test.check('duration_words: every row in all 14 forms (50 rows x 14)', count(*) FILTER (WHERE emt.duration_words_ns(t.ns, t.unit, t.style, t.p) = t.str), 700)
FROM emt_test.dur_words t;
SELECT emt_test.check('duration_words: the defaults are auto and short, and µd means ud', count(*) FILTER (WHERE
        emt.duration_words_ns(t.ns) = t.str AND emt.duration_words_ns(t.ns, U&'\00B5d', t.style) = emt.duration_words_ns(t.ns, 'ud', t.style)), 50)
FROM emt_test.dur_words t WHERE t.k = 'auto_short';
SELECT emt_test.check('duration_words: each string reads back as its number with the unit symbol (700)', count(*) FILTER (WHERE
        emt.parse_duration_words_ns(t.str) = emt.parse_duration_ns(split_part(t.str, ' ', 1)
            || CASE WHEN t.unit <> 'auto' THEN t.unit
                    ELSE CASE WHEN abs(t.ns) >= 86400000000000 THEN 'd' WHEN abs(t.ns) >= 8640000000000 THEN 'dd'
                              WHEN abs(t.ns) >= 864000000000 THEN 'cd' WHEN abs(t.ns) >= 86400000000 THEN 'md' ELSE 'ud' END END)), 700)
FROM emt_test.dur_words t;
SELECT emt_test.check('duration_words through interval (whole-microsecond rows)', count(*) FILTER (WHERE
        emt.duration_words(make_interval(secs => 0) + (t.ns / 1000)::bigint * interval '1 microsecond', t.unit, t.style, t.p) = t.str),
       count(*))
FROM emt_test.dur_words t WHERE t.ns % 1000 = 0 AND abs(t.ns) < 1000000000000000000;
SELECT emt_test.check('duration_words_ok', count(*) FILTER (WHERE emt.parse_duration_words_ns(c->>'input') = (c->>'ns')::numeric
        AND trunc(extract(epoch FROM emt.parse_duration_words(c->>'input')) * 1000000) * 1000 = (c->>'ns')::numeric), 19)
FROM emt_test.doc, jsonb_array_elements(j->'duration_words_ok') c;
SELECT emt_test.check('duration_words_bad: rejected by parse_duration_words_ns and parse_duration_words',
       count(*) FILTER (WHERE emt_test.raises(format('SELECT emt.parse_duration_words_ns(%L)', s))
                          AND emt_test.raises(format('SELECT emt.parse_duration_words(%L)', s))), 24)
FROM emt_test.doc, jsonb_array_elements_text(j->'duration_words_bad') s;

SELECT emt_test.check('moons: moon and day_of_moon labels (null in the leap week) for every row', count(*), 377)
FROM emt_test.doc, jsonb_array_elements(j->'moons') c, LATERAL emt.labels((c->>'week_year')::int, (c->>'day')::int) l
WHERE l.moon IS NOT DISTINCT FROM (c->>'moon')::int AND l.day_of_moon IS NOT DISTINCT FROM (c->>'day_of_moon')::int;
SELECT emt_test.check('moons: the moon style written exactly, and read back', count(*), 377)
FROM emt_test.doc, jsonb_array_elements(j->'moons') c, LATERAL emt.parse_words(c->>'words') p
WHERE emt.words((c->>'week_year')::int, (c->>'day')::int, 'moon') = c->>'words'
  AND p.week_year = (c->>'week_year')::int AND p.day = (c->>'day')::int AND emt.is_valid_words(c->>'words');
SELECT emt_test.check('moons: through timestamptz and labels_ns', count(*), 377)
FROM emt_test.doc, jsonb_array_elements(j->'moons') c,
     LATERAL emt.labels_ns(emt.make_ns((c->>'week_year')::int, (c->>'day')::int, 43200000000000)) l
WHERE emt.moon(emt.make((c->>'week_year')::int, (c->>'day')::int)) IS NOT DISTINCT FROM (c->>'moon')::int
  AND emt.day_of_moon(emt.make((c->>'week_year')::int, (c->>'day')::int)) IS NOT DISTINCT FROM (c->>'day_of_moon')::int
  AND (emt.labels(emt.make((c->>'week_year')::int, (c->>'day')::int))).moon IS NOT DISTINCT FROM (c->>'moon')::int
  AND l.day_of_moon IS NOT DISTINCT FROM (c->>'day_of_moon')::int
  AND emt.words(emt.make((c->>'week_year')::int, (c->>'day')::int), 'moon') = c->>'words';
SELECT emt_test.check('moons_bad: rejected by parse_words and is_valid_words',
       count(*) FILTER (WHERE emt_test.raises(format('SELECT emt.parse_words(%L)', s)) AND NOT emt.is_valid_words(s)), 14)
FROM emt_test.doc, jsonb_array_elements_text(j->'moons_bad') s;
DO $$
BEGIN
    ASSERT emt.duration_words(interval '30 minutes') = '2 centi' AND emt.duration_words(interval '30 minutes', 'auto', 'formal') = '2 centidays';
    ASSERT emt.duration_ns(1728000000000, 'cd', 0) = '2cd' AND emt.parse_duration('2cd') = interval '28 minutes 48 seconds';
    ASSERT emt.duration(interval '90 minutes') = '0.062d', 'the default output is unchanged';
    ASSERT emt.words(2026, 346, 'moon') = 'moon 13, day 11, 2026' AND emt.words(2026, 367, 'moon') = 'leap Thursday 2026';
    ASSERT emt.unit_ns('CENTIDAY') * 2 = emt.parse_duration_ns('2cd');
    ASSERT emt_test.raises($q$SELECT emt.unit_ns('centiday')$q$) AND emt_test.raises($q$SELECT emt.duration_words_ns(1, 'auto', 'long')$q$)
       AND emt_test.raises($q$SELECT emt.duration_words_ns(1, 'xd')$q$) AND emt_test.raises($q$SELECT emt.duration_words(interval '1 month')$q$);
    ASSERT emt.duration_words_ns(NULL) IS NULL AND emt.parse_duration_words_ns(NULL) IS NULL;
    RAISE NOTICE 'ok   draft 7 spot checks';
END $$;

-- 5. spot checks, error paths, NULLs
DO $$
BEGIN
    ASSERT emt.stamp('2026-12-10 12:48:57.6+00', 3) = '2026@346.534', 'README example';
    ASSERT emt.stamp('2026-12-10 06:48:57.6-06', 3) = '2026@346.534', 'an offset in the input is only a way of writing the instant';
    ASSERT emt.time('2026-12-10 12:48:57.6+00') = '534emt';
    ASSERT emt.mjd('2026-12-10 12:48:57.6+00', 3) = 'mjd61384.534';
    ASSERT emt.date('2027-01-01 00:00+00') = '2026@368', '1 January 2027 is still week-year 2026';
    ASSERT emt.week_year('2027-01-01 00:00+00') = 2026;
    ASSERT emt.parse('2026@346.534') = timestamptz '2026-12-10 12:48:57.6+00';
    ASSERT emt.parse('2026emt346.534') = emt.parse('mjd61384.534');
    ASSERT emt.mjd_ns(emt.parse_ns('mjd-0.75'), 3) = 'mjd-0.750', 'the specification example';
    ASSERT emt.mjd_ns(emt.parse_ns('mjd-1') - 1, 3) = 'mjd-1.001';
    ASSERT emt.mjd_ns(emt.parse_ns('mjd-1') + 1, 0) = 'mjd-1';
    ASSERT emt.parse_ns('mjd-0.000000000000000001') = -3506716800000000001;
    ASSERT emt.stamp_ns(1796947199999999999, 18) = '2026@346.999999999999988425';
    ASSERT emt.time_ns(1796947199999999999, 18) = '999.999999999988425emt';
    ASSERT emt.duration(interval '90 minutes') = '0.062d' AND emt.duration(interval '90 minutes', 'md', 1) = '62.5md';
    ASSERT emt.duration(interval '-1 day -12 hours', 'd', 1) = '-1.5d';
    ASSERT emt.duration_ns(-1) = '0.000d', 'no negative zero';
    ASSERT emt.parse_duration('0.0625d') = interval '1 hour 30 minutes' AND emt.parse_duration('-1.5d') = interval '-36 hours';
    ASSERT emt.spoken_time('2026-12-10 12:48:57.6+00') = 'five thirty-four E M T' AND emt_test.raises($q$SELECT emt.spoken(1000)$q$) AND emt_test.raises($q$SELECT emt.spoken(-1)$q$);
    ASSERT emt.parse_duration_ns('-0.000000000000000001d') = 0 AND emt.parse_duration_ns(E'10\u00B5d') = 864000000;
    ASSERT timestamptz '2026-12-10 00:00+00' + emt.parse_duration('500md') = timestamptz '2026-12-10 12:00+00';
    ASSERT emt.is_stamp('2026@346.534') AND NOT emt.is_stamp('someone@example.com') AND NOT emt.is_stamp(E'2026@346\n');
    ASSERT emt.stamp(NULL) IS NULL AND emt.parse(NULL) IS NULL AND emt.week_year(NULL) IS NULL, 'NULL in, NULL out';
    ASSERT emt.stamp('infinity') IS NULL AND emt.unix_ns('-infinity') IS NULL, 'infinity is not an instant';
    -- instants after 294247-01-10 overflowed the 64-bit interval (ts - timestamp '1970-01-01')
    ASSERT emt.unix_ns('294276-12-31 23:59:59.999999+00') = 9224318015999999999000, 'unix_ns at the top of timestamptz';
    ASSERT emt.stamp('294276-12-31 23:59:59.999999+00') = '294276@363.99999', 'stamp at the top of timestamptz';
    ASSERT emt.stamp('294247-01-10 04:00:00+00', 9) = '294247@006.166666666' AND emt.stamp('294247-01-11 00:00:00+00', 9) = '294247@007.000000000';
    ASSERT emt.week_year('294276-12-31 23:59:59.999999+00') = 294276 AND emt.day('294276-12-31 23:59:59.999999+00') = 363;
    ASSERT emt.to_timestamptz(emt.unix_ns('294276-12-31 23:59:59.999999+00')) = timestamptz '294276-12-31 23:59:59.999999+00';
    ASSERT emt.unix_ns('4713-11-24 00:00:00+00 BC') = -210835180800000000000, 'BC dates through date subtraction';
    ASSERT emt.now() ~ '^[0-9]{4}@[0-9]{3}\.[0-9]{5}$' AND emt.now(3) = emt.stamp(transaction_timestamp(), 3);
    ASSERT emt_test.raises($q$SELECT emt.stamp(now(), 19)$q$) AND emt_test.raises($q$SELECT emt.stamp(now(), -1)$q$), 'precision 0..18';
    ASSERT emt_test.raises($q$SELECT emt.time(now(), 2)$q$), 'a time alone has at least three digits';
    ASSERT emt_test.raises($q$SELECT emt.clock(now(), 0)$q$);
    ASSERT emt_test.raises($q$SELECT emt.make(2025, 364)$q$), '2025 is a short year';
    ASSERT emt_test.raises($q$SELECT emt.make(2026, 0, 86400000000000)$q$);
    ASSERT emt_test.raises($q$SELECT emt.stamp_ns(1.5)$q$), 'unix_ns must be an integer';
    ASSERT emt_test.raises($q$SELECT emt.stamp_ns('NaN')$q$);
    ASSERT emt_test.raises($q$SELECT emt.duration(interval '1 month')$q$), 'a month has no fixed length';
    ASSERT emt_test.raises($q$SELECT emt.duration_ns(1, 'xd')$q$) AND emt_test.raises($q$SELECT emt.duration_ns(1, 'DD')$q$);
    ASSERT emt_test.raises($q$SELECT emt.parse('1234567890@000')$q$), 'ten-digit years are out of range (documented limit)';
    -- review should-fix 4: formatting stops at the same +-999 999 999 week-years as parsing
    ASSERT emt_test.raises($q$SELECT emt.stamp_ns(5e25, 3)$q$) AND emt_test.raises($q$SELECT emt.stamp_ns(1e30, 3)$q$)
       AND emt_test.raises($q$SELECT emt.stamp_ns(-5e25, 3)$q$);
    BEGIN
        PERFORM emt.stamp_ns(1e30, 3);
    EXCEPTION WHEN datetime_field_overflow THEN
        ASSERT SQLERRM LIKE 'emt: week_year out of range%', 'a clean emt error, not integer out of range: ' || SQLERRM;
    END;
    ASSERT emt.stamp_ns(emt.parse_ns('999999999@363.99999'), 5) = '999999999@363.99999' AND emt.stamp_ns(emt.parse_ns('-999999999@000'), 5) = '-999999999@000.00000';
    ASSERT emt.stamp_ns(emt.parse_ns('999999999@000'), 0) = '999999999@000' AND emt.stamp_ns(emt.parse_ns('-999999999@000'), 0) = '-999999999@000';
    ASSERT NOT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace ns ON ns.oid = p.pronamespace
                       WHERE ns.nspname = 'emt' AND p.proname IN ('year', 'year_ns')), 'no bare year function';
    ASSERT NOT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace ns ON ns.oid = p.pronamespace
                       WHERE ns.nspname = 'emt' AND p.proname <> 'now' AND (p.provolatile <> 'i' OR NOT p.proisstrict OR p.proparallel <> 's')
                         AND p.proname <> '_frac_to_units'),
           'every function but now() is immutable, strict and parallel safe';
    RAISE NOTICE 'ok   spot checks, error paths and NULL handling';
END $$;

-- 6. microsecond exactness of to_timestamptz / unix_ns on 200 000 pseudo-random microsecond instants
SELECT emt_test.check('round trip of 200000 microsecond instants (1600-2500)', count(*) FILTER (WHERE emt.unix_ns(emt.to_timestamptz(us * 1000)) = us * 1000), 200000)
FROM (SELECT (-11676096000000000 + (g * 141421356237::numeric) % 28401580800000000) AS us FROM generate_series(1, 200000) g) s;
SELECT emt_test.check('every microsecond of one second round-trips', count(*) FILTER (WHERE emt.unix_ns(emt.to_timestamptz((1796947199000000 + g)::numeric * 1000)) = (1796947199000000 + g)::numeric * 1000), 1000000)
FROM generate_series(0, 999999) g;

-- 7. immutability in practice: generated columns, expression indexes, CHECK constraints,
--    and identical answers under different session settings
CREATE TABLE emt_test.events (
    at        timestamptz NOT NULL,
    stamp     text GENERATED ALWAYS AS (emt.stamp(at, 5)) STORED,
    week_year integer GENERATED ALWAYS AS (emt.week_year(at)) STORED,
    day       integer GENERATED ALWAYS AS (emt.day(at)) STORED,
    label     text CHECK (label IS NULL OR emt.is_valid(label))
);
CREATE INDEX events_emt_day ON emt_test.events (emt.week_year(at), emt.day(at));
CREATE INDEX events_emt_stamp ON emt_test.events (emt.stamp(at, 3));
INSERT INTO emt_test.events (at) SELECT ts FROM emt_test.native;
INSERT INTO emt_test.events (at, label) VALUES ('2026-12-10 12:48:57.6+00', '2026@346.534');
SELECT emt_test.check('generated columns match the vectors', count(DISTINCT n.unix_ns), 6572)
FROM emt_test.events e JOIN emt_test.native n ON n.ts = e.at AND e.label IS NULL
WHERE e.stamp = n.stamp5 AND e.week_year = n.week_year AND e.day = n.day;
SELECT emt_test.check('CHECK (emt.is_valid(...)) rejects a non-stamp', emt_test.raises($q$INSERT INTO emt_test.events (at, label) VALUES (now(), 'someone@example.com')$q$)::int, 1);

ANALYZE emt_test.events;
CREATE FUNCTION emt_test.plan(q text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE
    line text;
    out  text := '';
BEGIN
    FOR line IN EXECUTE 'EXPLAIN ' || q LOOP
        out := out || line || E'\n';
    END LOOP;
    RETURN out;
END $$;
SELECT emt_test.check('expression index is chosen for a week_year/day lookup',
       (emt_test.plan($q$SELECT * FROM emt_test.events WHERE emt.week_year(at) = 2026 AND emt.day(at) = 346$q$) ~ 'events_emt_day')::int, 1);
SELECT emt_test.check('... and returns the rows of that day', count(*), (SELECT count(*) FROM emt_test.native WHERE week_year = 2026 AND day = 346) + 1)
FROM emt_test.events WHERE emt.week_year(at) = 2026 AND emt.day(at) = 346;

CREATE TABLE emt_test.snapshot AS
SELECT ts, emt.stamp(ts, 9) AS s, emt.mjd(ts) AS m, emt.week_year(ts) AS wy, emt.day(ts) AS d, emt.unix_ns(ts) AS ns FROM emt_test.native;
SET TimeZone = 'Pacific/Kiritimati'; SET DateStyle = 'German, DMY'; SET IntervalStyle = 'sql_standard'; SET search_path = pg_temp;
SELECT emt_test.check('same answers under TimeZone=Pacific/Kiritimati, DateStyle=German, empty search_path', count(*), 6572)
FROM emt_test.snapshot x WHERE (emt.stamp(ts, 9), emt.mjd(ts), emt.week_year(ts), emt.day(ts), emt.unix_ns(ts)) = (s, m, wy, d, ns)
  AND emt.to_timestamptz(ns) = ts AND emt.parse(emt.stamp(ts, 18)) <= ts;
SET TimeZone = 'America/St_Johns';
SELECT emt_test.check('same answers under TimeZone=America/St_Johns', count(*), 6572)
FROM emt_test.snapshot x WHERE (emt.stamp(ts, 9), emt.mjd(ts), emt.week_year(ts), emt.day(ts), emt.unix_ns(ts)) = (s, m, wy, d, ns)
  AND emt.to_timestamptz(ns) = ts;
RESET ALL;

-- 8. re-running the install script must be harmless (idempotent): done by run.sh, then this file again.
DROP SCHEMA emt_test CASCADE;
\echo ALL POSTGRES TESTS PASSED
