-- Batch-protocol answers for the PostgreSQL library (libs/sql/postgres/emt.sql).
-- Loaded by postgres-batch.sh after the library. One call per request line; any error raised
-- by the library becomes ERR, an integer that does not fit a parameter type becomes UNSUPPORTED.
-- native: emt.to_timestamptz (floors to the microsecond) -> emt.unix_ns -> emt.stamp_ns(·, 18); NULL is ERR.
CREATE OR REPLACE FUNCTION pg_temp.b(x boolean) RETURNS text LANGUAGE sql AS $$ SELECT CASE WHEN x THEN '1' ELSE '0' END $$;

CREATE OR REPLACE FUNCTION pg_temp.answer(line text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE
    a text[] := string_to_array(line, E'\t');
    op text := a[1];
    n int := coalesce(array_length(a, 1), 0);
    ns numeric; p integer; i integer; j integer; t bigint;
    f record;
    r text;
BEGIN
    -- casting the request's integers into the library's parameter types
    BEGIN
        IF op = 'format' AND n = 4 THEN p := a[3]::integer; ns := a[4]::numeric;
        ELSIF op IN ('fields', 'native') AND n = 2 THEN ns := a[2]::numeric;
        ELSIF op = 'duration' AND n = 4 THEN p := a[3]::integer; ns := a[4]::numeric;
        ELSIF op = 'spoken' AND n = 2 THEN i := a[2]::integer;
        ELSIF op = 'plusyears' AND n = 4 THEN ns := a[2]::numeric; i := a[3]::integer;
        ELSIF op = 'yearinfo' AND n = 2 THEN t := a[2]::bigint;
        ELSIF op = 'fromfields' AND n = 4 THEN i := a[2]::integer; j := a[3]::integer; t := a[4]::bigint;
        ELSIF op IN ('parse', 'parseurl', 'time', 'parseduration') AND n = 2 THEN NULL;
        ELSE RETURN 'ERR';
        END IF;
    EXCEPTION
        WHEN numeric_value_out_of_range THEN RETURN 'UNSUPPORTED';
        WHEN others THEN RETURN 'ERR';
    END;
    BEGIN
        CASE op
        WHEN 'format' THEN
            r := CASE a[2]
                WHEN 'stamp' THEN emt.stamp_ns(ns, p)
                WHEN 'date' THEN emt.date_ns(ns)
                WHEN 'restricted' THEN emt.restricted_ns(ns, p)
                WHEN 'url' THEN emt.url_ns(ns, p)
                WHEN 'short' THEN emt.short_ns(ns, p)
                WHEN 'time' THEN emt.time_ns(ns, p)
                WHEN 'clock' THEN emt.clock_ns(ns, p)
                WHEN 'mjd' THEN emt.mjd_ns(ns, p)
                ELSE 'ERR' END;
        WHEN 'parse' THEN r := emt.parse_ns(a[2])::text;
        WHEN 'parseurl' THEN r := emt.parse_url_ns(a[2])::text;
        WHEN 'time' THEN r := emt.parse_time(a[2])::text;
        WHEN 'fields' THEN
            f := emt.fields_ns(ns);
            r := concat_ws(' ', f.week_year, f.day, f.ns_of_day, f.weekday, f.week, f.quarter,
                           pg_temp.b(f.leap_week), pg_temp.b(f.long_year), f.mjd_day);
        WHEN 'duration' THEN r := emt.duration_ns(ns, a[2], p);
        WHEN 'parseduration' THEN r := emt.parse_duration_ns(a[2])::bigint::text;  -- protocol: ERR beyond int64
        WHEN 'spoken' THEN r := emt.spoken(i);
        WHEN 'plusyears' THEN
            IF a[4] NOT IN ('clamp', 'error') THEN RETURN 'ERR'; END IF;
            r := emt.plus_years_ns(ns, i, a[4] = 'error')::text;
        WHEN 'yearinfo' THEN r := emt.year_start(t)::text || ' ' || emt.year_length(t)::text;
        WHEN 'fromfields' THEN r := emt.make_ns(i, j, t)::text;
        WHEN 'native' THEN r := coalesce(emt.stamp_ns(emt.unix_ns(emt.to_timestamptz(ns)), 18), 'ERR');
        END CASE;
        RETURN coalesce(r, 'NULL');
    EXCEPTION WHEN others THEN
        RETURN 'ERR';
    END;
END
$$;
