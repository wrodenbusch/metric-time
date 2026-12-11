-- Test suite for the MySQL functions; run by test/run.sh in a throwaway container.
-- Loads the whole of vectors/vectors.json and asserts every case; the first failure aborts.
SET NAMES utf8mb4;
SET SESSION sql_mode = 'STRICT_ALL_TABLES,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO';

DELIMITER //
DROP PROCEDURE IF EXISTS emt_check_loaded //
CREATE PROCEDURE emt_check_loaded(doc LONGTEXT)
BEGIN
    IF doc IS NULL OR NOT JSON_VALID(doc) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'FAIL the vectors file could not be loaded';
    END IF;
END //
DROP PROCEDURE IF EXISTS emt_check //
CREATE PROCEDURE emt_check(label VARCHAR(200), got BIGINT, want BIGINT)
BEGIN
    DECLARE msg VARCHAR(128);
    IF got IS NULL OR got <> want THEN
        SET msg = LEFT(CONCAT('FAIL ', label, ': got ', IFNULL(got, 'NULL'), ', expected ', want), 128);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = msg;
    END IF;
    SELECT CONCAT('ok   ', label, ' (', got, ')') AS result;
END //
-- 1 when the statement-level function call raises
DROP FUNCTION IF EXISTS emt_parse_raises //
CREATE FUNCTION emt_parse_raises(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r DECIMAL(40,0);
    DECLARE EXIT HANDLER FOR SQLSTATE '22007' RETURN 1;
    SET r = emt_parse(s);
    RETURN 0;
END //
DROP FUNCTION IF EXISTS emt_time_raises //
CREATE FUNCTION emt_time_raises(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r BIGINT;
    DECLARE EXIT HANDLER FOR SQLSTATE '22007' RETURN 1;
    SET r = emt_parse_time(s);
    RETURN 0;
END //
DROP FUNCTION IF EXISTS emt_duration_raises //
CREATE FUNCTION emt_duration_raises(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r DECIMAL(40,0);
    DECLARE EXIT HANDLER FOR SQLSTATE '22007' RETURN 1;
    SET r = emt_parse_duration(s);
    RETURN 0;
END //
DROP FUNCTION IF EXISTS emt_plus_raises //
CREATE FUNCTION emt_plus_raises(ns DECIMAL(40,0), n INT) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r DECIMAL(40,0);
    DECLARE EXIT HANDLER FOR SQLSTATE '22008' RETURN 1;
    SET r = emt_plus_years(ns, n, TRUE);
    RETURN 0;
END //
DROP FUNCTION IF EXISTS emt_stamp_raises //
CREATE FUNCTION emt_stamp_raises(kind INT, p INT) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r VARCHAR(100);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN 1;
    CASE kind WHEN 0 THEN SET r = emt_stamp(0, p); WHEN 1 THEN SET r = emt_time(0, p); WHEN 2 THEN SET r = emt_clock(0, p);
              WHEN 3 THEN SET r = emt_make(2025, 364, 0); WHEN 4 THEN SET r = emt_duration(1, 'xd', 3); END CASE;
    RETURN 0;
END //
DROP FUNCTION IF EXISTS emt_words_raises //
CREATE FUNCTION emt_words_raises(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r DECIMAL(40,0);
    DECLARE EXIT HANDLER FOR SQLSTATE '22007' RETURN 1;
    SET r = emt_parse_words(s);
    RETURN 0;
END //
DROP FUNCTION IF EXISTS emt_dwords_raises //
CREATE FUNCTION emt_dwords_raises(s VARCHAR(1024) CHARACTER SET utf8mb4) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r DECIMAL(40,0);
    DECLARE EXIT HANDLER FOR SQLSTATE '22007' RETURN 1;
    SET r = emt_parse_duration_words(s);
    RETURN 0;
END //
-- 1 when the call raises any error: draft 7 argument checks
DROP FUNCTION IF EXISTS emt_d7_raises //
CREATE FUNCTION emt_d7_raises(kind INT) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r VARCHAR(200) CHARACTER SET utf8mb4;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN 1;
    CASE kind
        WHEN 0 THEN SET r = emt_unit_ns('day');
        WHEN 1 THEN SET r = emt_unit_ns('CD');
        WHEN 2 THEN SET r = emt_duration_words(1, 'h', 'short', 0);
        WHEN 3 THEN SET r = emt_duration_words(1, 'auto', 'Short', 0);
        WHEN 4 THEN SET r = emt_duration_words(1, 'cd', 'short', 19);
        WHEN 5 THEN SET r = emt_words(0, 'Moon');
    END CASE;
    RETURN 0;
END //
-- 1 when the call raises any error: draft 6 argument checks and range limits
DROP FUNCTION IF EXISTS emt_misc_raises //
CREATE FUNCTION emt_misc_raises(kind INT) RETURNS INT DETERMINISTIC
BEGIN
    DECLARE r VARCHAR(200) CHARACTER SET utf8mb4;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN 1;
    CASE kind
        WHEN 0 THEN SET r = emt_nth_weekday_of_quarter(2026, 1, 0, 1);
        WHEN 1 THEN SET r = emt_nth_weekday_of_quarter(2026, 1, 14, 1);
        WHEN 2 THEN SET r = emt_nth_weekday_of_quarter(2026, 1, -14, 1);
        WHEN 3 THEN SET r = emt_nth_weekday_of_quarter(2026, 5, 1, 1);
        WHEN 4 THEN SET r = emt_nth_weekday_of_quarter(2026, 1, 1, 8);
        WHEN 5 THEN SET r = emt_nth_weekday_of_year(2025, 53, 1);
        WHEN 6 THEN SET r = emt_nth_weekday_of_year(2025, -53, 1);
        WHEN 7 THEN SET r = emt_nth_weekday_of_year(2026, 1, 0);
        WHEN 8 THEN SET r = emt_words(0, 'Quarter');
        WHEN 9 THEN SET r = emt_next_quarterly(0, 0, 1);
        WHEN 10 THEN SET r = emt_year_start(1000000000);
        WHEN 11 THEN SET r = emt_year_start(-1000000000);
        WHEN 12 THEN SET r = emt_stamp(50000000000000000000000000, 3);
        WHEN 13 THEN SET r = emt_stamp(1000000000000000000000000000000, 3);
        WHEN 14 THEN SET r = emt_make(1000000000, 0, 0);
    END CASE;
    RETURN 0;
END //
DELIMITER ;

-- kept as text, not CAST(... AS JSON): MariaDB has no JSON type to cast to, and both servers accept JSON text
SET @doc = CONVERT(LOAD_FILE('/var/lib/mysql-files/vectors.json') USING utf8mb4);
CALL emt_check_loaded(@doc);

DROP TABLE IF EXISTS emt_test_instants;
CREATE TABLE emt_test_instants AS
SELECT t.* FROM JSON_TABLE(@doc, '$.instants[*]' COLUMNS (
    unix_ns DECIMAL(40,0) PATH '$.unix_ns', week_year BIGINT PATH '$.week_year', day INT PATH '$.day',
    ns_of_day BIGINT PATH '$.ns_of_day', weekday INT PATH '$.weekday', week INT PATH '$.week', quarter INT PATH '$.quarter',
    leap_week BOOLEAN PATH '$.leap_week', long_year BOOLEAN PATH '$.long_year', mjd_day BIGINT PATH '$.mjd_day',
    date VARCHAR(64) PATH '$.date', stamp3 VARCHAR(64) PATH '$.stamp3', stamp5 VARCHAR(64) PATH '$.stamp5',
    stamp9 VARCHAR(64) PATH '$.stamp9', restricted3 VARCHAR(64) PATH '$.restricted3', url3 VARCHAR(64) PATH '$.url3',
    short3 VARCHAR(64) PATH '$.short3', time3 VARCHAR(64) PATH '$.time3', time5 VARCHAR(64) PATH '$.time5',
    clock3 VARCHAR(64) PATH '$.clock3', clock5 VARCHAR(64) PATH '$.clock5', mjd0 VARCHAR(64) PATH '$.mjd0',
    mjd3 VARCHAR(64) PATH '$.mjd3', mjd5 VARCHAR(64) PATH '$.mjd5')) t;

CALL emt_check('vectors: instants loaded', (SELECT COUNT(*) FROM emt_test_instants), 6576);
CALL emt_check('vectors: parse_ok', JSON_LENGTH(@doc, '$.parse_ok'), 29);
CALL emt_check('vectors: parse_bad', JSON_LENGTH(@doc, '$.parse_bad'), 41);
CALL emt_check('vectors: parse_url_ok', JSON_LENGTH(@doc, '$.parse_url_ok'), 3);
CALL emt_check('vectors: time_ok', JSON_LENGTH(@doc, '$.time_ok'), 9);
CALL emt_check('vectors: time_bad', JSON_LENGTH(@doc, '$.time_bad'), 17);
CALL emt_check('vectors: years', JSON_LENGTH(@doc, '$.years'), 863);
CALL emt_check('vectors: plus_years', JSON_LENGTH(@doc, '$.plus_years'), 9);
CALL emt_check('vectors: durations', JSON_LENGTH(@doc, '$.durations'), 9);
CALL emt_check('vectors: roundtrip', JSON_LENGTH(@doc, '$.roundtrip'), 407);
CALL emt_check('vectors: duration_ok', JSON_LENGTH(@doc, '$.duration_ok'), 27);
CALL emt_check('vectors: duration_bad', JSON_LENGTH(@doc, '$.duration_bad'), 26);
CALL emt_check('vectors: duration_roundtrip', JSON_LENGTH(@doc, '$.duration_roundtrip'), 200);
CALL emt_check('vectors: spoken', JSON_LENGTH(@doc, '$.spoken'), 1000);
CALL emt_check('vectors: words', JSON_LENGTH(@doc, '$.words'), 377);
CALL emt_check('vectors: words_bad', JSON_LENGTH(@doc, '$.words_bad'), 17);
CALL emt_check('vectors: recur_quarter', JSON_LENGTH(@doc, '$.recur_quarter'), 60);
CALL emt_check('vectors: recur_year', JSON_LENGTH(@doc, '$.recur_year'), 25);
CALL emt_check('vectors: next_quarterly', JSON_LENGTH(@doc, '$.next_quarterly'), 60);
CALL emt_check('vectors: units', JSON_LENGTH(@doc, '$.units'), 5);
CALL emt_check('vectors: duration_units', JSON_LENGTH(@doc, '$.duration_units'), 52);
CALL emt_check('vectors: duration_words', JSON_LENGTH(@doc, '$.duration_words'), 50);
CALL emt_check('vectors: duration_words_ok', JSON_LENGTH(@doc, '$.duration_words_ok'), 19);
CALL emt_check('vectors: duration_words_bad', JSON_LENGTH(@doc, '$.duration_words_bad'), 24);
CALL emt_check('vectors: moons', JSON_LENGTH(@doc, '$.moons'), 377);
CALL emt_check('vectors: moons_bad', JSON_LENGTH(@doc, '$.moons_bad'), 14);
CALL emt_check('vectors: spec_version is 1.0-draft7', JSON_UNQUOTE(JSON_EXTRACT(@doc, '$.spec_version')) = '1.0-draft7', 1);

CALL emt_check('instants: rows matching on all nine fields', (SELECT COUNT(*) FROM emt_test_instants i WHERE
    emt_week_year(unix_ns) = week_year AND emt_day(unix_ns) = day AND emt_ns_of_day(unix_ns) = ns_of_day
    AND emt_weekday(unix_ns) = weekday AND emt_week(unix_ns) = week AND emt_quarter(unix_ns) = quarter
    AND emt_leap_week(unix_ns) = leap_week AND emt_long_year(unix_ns) = long_year AND emt_mjd_day(unix_ns) = mjd_day
    AND emt_make(week_year, day, ns_of_day) = unix_ns), 6576);
CALL emt_check('instants: rows matching on all fourteen written forms', (SELECT COUNT(*) FROM emt_test_instants i WHERE
    BINARY emt_date(unix_ns) = date AND BINARY emt_stamp(unix_ns, 3) = stamp3 AND BINARY emt_stamp(unix_ns, 5) = stamp5
    AND BINARY emt_stamp(unix_ns, 9) = stamp9 AND BINARY emt_restricted(unix_ns, 3) = restricted3 AND BINARY emt_url(unix_ns, 3) = url3
    AND BINARY emt_short(unix_ns, 3) = short3 AND BINARY emt_time(unix_ns, 3) = time3 AND BINARY emt_time(unix_ns, 5) = time5
    AND BINARY emt_clock(unix_ns, 3) = clock3 AND BINARY emt_clock(unix_ns, 5) = clock5
    AND BINARY emt_mjd(unix_ns, 0) = mjd0 AND BINARY emt_mjd(unix_ns, 3) = mjd3 AND BINARY emt_mjd(unix_ns, 5) = mjd5), 6576);
CALL emt_check('instants: parse/format interval property (stamp and mjd at 9 digits, date, url)', (SELECT COUNT(*) FROM emt_test_instants i WHERE
    unix_ns - emt_parse(stamp9) BETWEEN 0 AND 86399 AND unix_ns - emt_parse(emt_mjd(unix_ns, 9)) BETWEEN 0 AND 86399
    AND emt_parse(date) = unix_ns - ns_of_day AND emt_parse_url(url3) = emt_parse(stamp3)
    AND emt_parse(emt_restricted(unix_ns, 9)) = emt_parse(stamp9)), 6576);

-- DATETIME(6): rows inside 1000-01-01 .. 9999-12-31 (MySQL's supported DATETIME range), floored to the microsecond
DROP TABLE IF EXISTS emt_test_native;
CREATE TABLE emt_test_native AS
SELECT i.*, emt_to_utc(unix_ns) AS utc FROM emt_test_instants i
WHERE unix_ns >= -30610224000000000000 AND unix_ns < 253402300800000000000;
CALL emt_check('DATETIME: rows inside 1000-01-01..9999-12-31 (the rest are outside MySQL''s supported range)', (SELECT COUNT(*) FROM emt_test_native), 6081);
CALL emt_check('DATETIME: emt_to_utc floors to the microsecond and emt_from_utc inverts it', (SELECT COUNT(*) FROM emt_test_native WHERE
    emt_from_utc(utc) = unix_ns - MOD(unix_ns, 1000) - IF(MOD(unix_ns, 1000) < 0, 1000, 0)), 6081);
CALL emt_check('DATETIME: stamps up to 5 digits and fields equal the vectors', (SELECT COUNT(*) FROM emt_test_native WHERE
    BINARY emt_stamp(emt_from_utc(utc), 5) = stamp5 AND BINARY emt_mjd(emt_from_utc(utc), 5) = mjd5
    AND emt_week_year(emt_from_utc(utc)) = week_year AND emt_day(emt_from_utc(utc)) = day), 6081);
CALL emt_check('DATETIME: agrees with MySQL''s own YEARWEEK(utc, 3) and WEEKDAY(utc)', (SELECT COUNT(*) FROM emt_test_native WHERE
    YEARWEEK(utc, 3) = week_year * 100 + week + 1 AND WEEKDAY(utc) = weekday), 6081);
SET time_zone = '+13:00';
CALL emt_check('DATETIME: same answers with session time_zone +13:00', (SELECT COUNT(*) FROM emt_test_native WHERE
    BINARY emt_stamp(emt_from_utc(utc), 5) = stamp5 AND emt_to_utc(unix_ns) = utc), 6081);
SET time_zone = 'SYSTEM';

-- draft 2: parsing returns the earliest representable instant inside the named interval
DROP TABLE IF EXISTS emt_test_roundtrip;
CREATE TABLE emt_test_roundtrip AS
SELECT t.unix_ns, 12 AS digits, t.stamp12 AS stamp, t.mjd12 AS mjd, t.parsed12 AS parsed, t.time18 FROM JSON_TABLE(@doc, '$.roundtrip[*]' COLUMNS (
    unix_ns DECIMAL(40,0) PATH '$.unix_ns', stamp12 VARCHAR(64) PATH '$.stamp12', mjd12 VARCHAR(64) PATH '$.mjd12', parsed12 DECIMAL(40,0) PATH '$.parsed12', time18 VARCHAR(64) PATH '$.time18')) t
UNION ALL
SELECT t.unix_ns, 14, t.stamp14, t.mjd14, t.parsed14, t.time18 FROM JSON_TABLE(@doc, '$.roundtrip[*]' COLUMNS (
    unix_ns DECIMAL(40,0) PATH '$.unix_ns', stamp14 VARCHAR(64) PATH '$.stamp14', mjd14 VARCHAR(64) PATH '$.mjd14', parsed14 DECIMAL(40,0) PATH '$.parsed14', time18 VARCHAR(64) PATH '$.time18')) t
UNION ALL
SELECT t.unix_ns, 18, t.stamp18, t.mjd18, t.parsed18, t.time18 FROM JSON_TABLE(@doc, '$.roundtrip[*]' COLUMNS (
    unix_ns DECIMAL(40,0) PATH '$.unix_ns', stamp18 VARCHAR(64) PATH '$.stamp18', mjd18 VARCHAR(64) PATH '$.mjd18', parsed18 DECIMAL(40,0) PATH '$.parsed18', time18 VARCHAR(64) PATH '$.time18')) t;
CALL emt_check('roundtrip: format, parse and format(parse) at 12, 14 and 18 digits (407 rows x 3)', (SELECT COUNT(*) FROM emt_test_roundtrip WHERE
    BINARY emt_stamp(unix_ns, digits) = stamp AND BINARY emt_mjd(unix_ns, digits) = mjd
    AND emt_parse(stamp) = parsed AND emt_parse(mjd) = parsed
    AND emt_parse(emt_restricted(unix_ns, digits)) = parsed AND emt_parse_url(emt_url(unix_ns, digits)) = parsed
    AND BINARY emt_stamp(emt_parse(stamp), digits) = stamp AND BINARY emt_mjd(emt_parse(mjd), digits) = mjd
    AND BINARY emt_time(unix_ns, 18) = time18 AND emt_parse_time(time18) = emt_ns_of_day(unix_ns)), 1221);
CALL emt_check('instants: parse(format(t, 14)) = t exactly (stamp and mjd); format(parse(s), 12) = s', (SELECT COUNT(*) FROM emt_test_instants WHERE
    emt_parse(emt_stamp(unix_ns, 14)) = unix_ns AND emt_parse(emt_mjd(unix_ns, 14)) = unix_ns AND emt_parse(emt_stamp(unix_ns, 18)) = unix_ns
    AND emt_stamp(emt_parse(emt_stamp(unix_ns, 12)), 12) = emt_stamp(unix_ns, 12) AND emt_mjd(emt_parse(emt_mjd(unix_ns, 12)), 12) = emt_mjd(unix_ns, 12)
    AND emt_parse(emt_stamp(unix_ns, 12)) <= unix_ns), 6576);
-- The same rule at DATETIME(6) resolution, with the expected microsecond worked out here from the
-- written digits: interval [a, a + day) in units of ns/scale; c = the first multiple of 1000 ns at or after a.
DROP TABLE IF EXISTS emt_test_roundtrip_us;
CREATE TABLE emt_test_roundtrip_us AS
SELECT x.*, IF(MOD(a, sc * 1000) = 0, a / sc, (a - MOD(a, sc * 1000)) / sc + 1000) AS c FROM (
    SELECT r.*, CAST(CONCAT('1', REPEAT('0', digits)) AS DECIMAL(40,0)) AS sc,
           CAST(emt_parse(SUBSTRING_INDEX(stamp, '.', 1)) AS DECIMAL(65,0)) * CAST(CONCAT('1', REPEAT('0', digits)) AS DECIMAL(40,0))
             + CAST(SUBSTRING_INDEX(stamp, '.', -1) AS DECIMAL(65,0)) * 86400000000000 AS a
    FROM emt_test_roundtrip r WHERE unix_ns >= 0 AND unix_ns < 253402300800000000000) x;
CALL emt_check('roundtrip via DATETIME(6): rows x digits tested (unix_ns >= 0, so that the expected value needs no floor arithmetic)',
    (SELECT COUNT(*) FROM emt_test_roundtrip_us), (SELECT COUNT(*) FROM emt_test_roundtrip WHERE unix_ns >= 0 AND unix_ns < 253402300800000000000));
CALL emt_check('roundtrip via DATETIME(6): emt_parse_utc gives the earliest microsecond in the interval, else the floor of its start',
    (SELECT COUNT(*) FROM emt_test_roundtrip_us WHERE emt_from_utc(emt_parse_utc(stamp)) = IF(c * sc < a + 86400000000000, c, c - 1000)
        AND emt_parse_utc(mjd) = emt_parse_utc(stamp)), (SELECT COUNT(*) FROM emt_test_roundtrip_us));
CALL emt_check('roundtrip via DATETIME(6): equals the vector''s parsed value whenever that is a whole microsecond',
    (SELECT COUNT(*) FROM emt_test_roundtrip_us WHERE emt_from_utc(emt_parse_utc(stamp)) = parsed), (SELECT COUNT(*) FROM emt_test_roundtrip_us WHERE MOD(parsed, 1000) = 0));
CALL emt_check('DATETIME(6): emt_parse_utc(stamp at 11 digits) = the DATETIME itself, all rows in range', (SELECT COUNT(*) FROM emt_test_native WHERE
    emt_parse_utc(emt_stamp(emt_from_utc(utc), 11)) = utc AND emt_parse_utc(emt_mjd(emt_from_utc(utc), 11)) = utc
    AND BINARY emt_stamp(emt_from_utc(emt_parse_utc(stamp9)), 9) = stamp9), 6081);

CALL emt_check('parse_ok', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.parse_ok[*]' COLUMNS (input VARCHAR(100) PATH '$.input', unix_ns DECIMAL(40,0) PATH '$.unix_ns')) c
    WHERE emt_parse(input) = unix_ns AND emt_is_valid(input)), 29);
CALL emt_check('parse_bad: rejected by emt_parse and emt_is_valid', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.parse_bad[*]' COLUMNS (s VARCHAR(100) PATH '$')) c
    WHERE emt_parse_raises(s) = 1 AND NOT emt_is_valid(s)), 41);
CALL emt_check('parse_url_ok', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.parse_url_ok[*]' COLUMNS (input VARCHAR(100) PATH '$.input', unix_ns DECIMAL(40,0) PATH '$.unix_ns')) c
    WHERE emt_parse_url(input) = unix_ns), 3);
CALL emt_check('time_ok', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.time_ok[*]' COLUMNS (input VARCHAR(100) PATH '$.input', ns_of_day BIGINT PATH '$.ns_of_day')) c
    WHERE emt_parse_time(input) = ns_of_day), 9);
CALL emt_check('time_bad: rejected', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.time_bad[*]' COLUMNS (s VARCHAR(100) PATH '$')) c
    WHERE emt_time_raises(s) = 1), 17);
CALL emt_check('years', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.years[*]' COLUMNS (wy BIGINT PATH '$.week_year', st BIGINT PATH '$.start_unix_day', len INT PATH '$.length')) c
    WHERE emt_year_start(wy) = st AND emt_year_length(wy) = len AND emt_is_long_year(wy) = (len = 371)), 863);
CALL emt_check('plus_years: clamp mode, and strict mode raising exactly when the vector says clamped', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.plus_years[*]' COLUMNS (
        wy BIGINT PATH '$.week_year', d INT PATH '$.day', n INT PATH '$.years', rwy BIGINT PATH '$.result_week_year', rd INT PATH '$.result_day', clamped BOOLEAN PATH '$.clamped')) c
    WHERE emt_plus_years(emt_make(wy, d, 12345), n, FALSE) = emt_make(rwy, rd, 12345)
      AND emt_plus_raises(emt_make(wy, d, 12345), n) = clamped), 9);
CALL emt_check('durations', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.durations[*]' COLUMNS (ns DECIMAL(40,0) PATH '$.ns', d3 VARCHAR(40) PATH '$.d3', d6 VARCHAR(40) PATH '$.d6',
        md1 VARCHAR(40) PATH '$.md1', md0 VARCHAR(40) PATH '$.md0', ud0 VARCHAR(40) PATH '$.ud0')) c
    WHERE BINARY emt_duration(ns, 'd', 3) = d3 AND BINARY emt_duration(ns, 'd', 6) = d6 AND BINARY emt_duration(ns, 'md', 1) = md1
      AND BINARY emt_duration(ns, 'md', 0) = md0 AND BINARY emt_duration(ns, 'ud', 0) = ud0 AND BINARY emt_duration(ns, 'µd', 0) = ud0), 9);

CALL emt_check('duration_ok', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.duration_ok[*]' COLUMNS (input VARCHAR(100) CHARACTER SET utf8mb4 PATH '$.input', ns DECIMAL(40,0) PATH '$.ns')) c
    WHERE emt_parse_duration(input) = ns), 27);
CALL emt_check('duration_bad: rejected', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.duration_bad[*]' COLUMNS (s VARCHAR(100) CHARACTER SET utf8mb4 PATH '$')) c
    WHERE emt_duration_raises(s) = 1), 26);
CALL emt_check('duration_roundtrip: format, parse and format(parse) on 200 rows x 5 forms', (SELECT SUM(
      (BINARY emt_duration(ns, 'd', 18) = d18 AND emt_parse_duration(d18) = p18 AND p18 = ns AND BINARY emt_duration(emt_parse_duration(d18), 'd', 18) = d18)
    + (BINARY emt_duration(ns, 'd', 14) = d14 AND emt_parse_duration(d14) = p14 AND p14 = ns AND BINARY emt_duration(emt_parse_duration(d14), 'd', 14) = d14)
    + (BINARY emt_duration(ns, 'md', 15) = md15 AND emt_parse_duration(md15) = pm15 AND pm15 = ns AND BINARY emt_duration(emt_parse_duration(md15), 'md', 15) = md15)
    + (BINARY emt_duration(ns, 'ud', 12) = ud12 AND emt_parse_duration(ud12) = pu12 AND pu12 = ns AND BINARY emt_duration(emt_parse_duration(ud12), 'ud', 12) = ud12)
    + (BINARY emt_duration(ns, 'd', 6) = d6 AND emt_parse_duration(d6) = p6 AND BINARY emt_duration(emt_parse_duration(d6), 'd', 6) = d6))
    FROM JSON_TABLE(@doc, '$.duration_roundtrip[*]' COLUMNS (ns DECIMAL(40,0) PATH '$.ns',
        d18 VARCHAR(80) PATH '$.d18', p18 DECIMAL(40,0) PATH '$.parsed_d18', d14 VARCHAR(80) PATH '$.d14', p14 DECIMAL(40,0) PATH '$.parsed_d14',
        md15 VARCHAR(80) PATH '$.md15', pm15 DECIMAL(40,0) PATH '$.parsed_md15', ud12 VARCHAR(80) PATH '$.ud12', pu12 DECIMAL(40,0) PATH '$.parsed_ud12',
        d6 VARCHAR(80) PATH '$.d6', p6 DECIMAL(40,0) PATH '$.parsed_d6')) c), 1000);
CALL emt_check('spoken', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.spoken[*]' COLUMNS (m INT PATH '$.millidays', txt VARCHAR(80) PATH '$.text')) c
    WHERE BINARY emt_spoken(m) = txt), 1000);

CALL emt_check('spot checks', (SELECT
      (emt_stamp(emt_from_utc('2026-12-10 12:48:57.600000'), 3) = '2026@346.534')
    + (emt_date(emt_from_utc('2027-01-01 00:00:00')) = '2026@368')
    + (emt_to_utc(emt_parse('2026@346.534')) = '2026-12-10 12:48:57.600000')
    + (emt_mjd(emt_parse('mjd-0.75'), 3) = 'mjd-0.750')
    + (emt_mjd(emt_parse('mjd-1') - 1, 3) = 'mjd-1.001')
    + (emt_parse('mjd-0.000000000000000001') = -3506716800000000001)
    + (emt_stamp(1796947199999999999, 18) = '2026@346.999999999999988425')
    + (emt_time(1796947199999999999, 18) = '999.999999999988425emt')
    + (emt_duration(-1, 'd', 3) = '0.000d')
    + (emt_is_stamp('2026@346.534') AND NOT emt_is_stamp('someone@example.com') AND NOT emt_is_stamp('2026@346\n'))
    + (emt_stamp(NULL, 3) IS NULL AND emt_parse(NULL) IS NULL)
    + (emt_stamp_raises(0, 19) AND emt_stamp_raises(0, -1) AND emt_stamp_raises(1, 2) AND emt_stamp_raises(2, 0)
       AND emt_stamp_raises(3, 0) AND emt_stamp_raises(4, 0))
    + (emt_stamp(emt_parse('999999999@000'), 0) = '999999999@000' AND emt_stamp(emt_parse('-999999999@000'), 0) = '-999999999@000')
    + (emt_parse_raises('1234567890@000') = 1)
    + ((SELECT COUNT(*) FROM information_schema.routines WHERE routine_schema = DATABASE() AND routine_name IN ('emt_year', 'year')) = 0)), 15);

-- draft 6: display labels counting from 1, dates in words, strict reading, recurrences.
-- The day number is derived from the vector's iso_week and iso_weekday, not from the library.
DROP TABLE IF EXISTS emt_test_words;
CREATE TABLE emt_test_words AS
SELECT t.*, emt_make(wy, (iso_week - 1) * 7 + iso_weekday - 1, 0) AS u FROM JSON_TABLE(@doc, '$.words[*]' COLUMNS (
    wy BIGINT PATH '$.week_year', iso_week INT PATH '$.iso_week', iso_weekday INT PATH '$.iso_weekday',
    quarter_number INT PATH '$.quarter_number', week_of_quarter INT PATH '$.week_of_quarter',
    weekday_name VARCHAR(16) PATH '$.weekday_name', leap_week BOOLEAN PATH '$.leap_week',
    w_day VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.day', w_quarter VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.quarter',
    w_season VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.season', w_year VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.year',
    w_week VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.week', w_display VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.display')) t;
CALL emt_check('words: rows loaded (week-years -1, 0, 2020, 2025, 2026, 9999)', (SELECT COUNT(*) FROM emt_test_words), 377);
CALL emt_check('words: 1-based labels (iso_week, iso_weekday, quarter_number, week_of_quarter, weekday_name, leap_week)', (SELECT COUNT(*) FROM emt_test_words WHERE
    emt_iso_week(u) = iso_week AND emt_iso_weekday(u) = iso_weekday AND emt_quarter_number(u) <=> quarter_number
    AND emt_week_of_quarter(u) <=> week_of_quarter AND BINARY emt_weekday_name(u) = weekday_name AND emt_leap_week(u) = leap_week), 377);
CALL emt_check('words: leap-week rows have NULL quarter_number and week_of_quarter', (SELECT COUNT(*) FROM emt_test_words WHERE
    leap_week AND emt_quarter_number(u) IS NULL AND emt_week_of_quarter(u) IS NULL), (SELECT COUNT(*) FROM emt_test_words WHERE leap_week));
CALL emt_check('words: all six styles written exactly (day, quarter, season, year, week, display)', (SELECT COUNT(*) FROM emt_test_words WHERE
    BINARY emt_words(u, 'day') = w_day AND BINARY emt_words(u, 'quarter') = w_quarter AND BINARY emt_words(u, 'season') = w_season
    AND BINARY emt_words(u, 'year') = w_year AND BINARY emt_words(u, 'week') = w_week AND BINARY emt_words(u, 'display') = w_display), 377);
CALL emt_check('words: parse_words reads day, quarter, season, year and week forms back to the day', (SELECT COUNT(*) FROM emt_test_words WHERE
    emt_parse_words(w_day) = u AND emt_parse_words(w_quarter) = u AND emt_parse_words(w_season) = u
    AND emt_parse_words(w_year) = u AND emt_parse_words(w_week) = u AND emt_try_parse_words(w_quarter) = u), 377);
CALL emt_check('words: "Autumn" is read like "Fall" (every Q4 row)', (SELECT COUNT(*) FROM emt_test_words WHERE
    quarter_number = 4 AND emt_parse_words(REPLACE(w_season, ' of Fall ', ' of Autumn ')) = u
    AND w_season LIKE BINARY '% of Fall %'), (SELECT COUNT(*) FROM emt_test_words WHERE quarter_number = 4));
CALL emt_check('words_bad: rejected by emt_parse_words and emt_try_parse_words', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.words_bad[*]' COLUMNS (s VARCHAR(200) CHARACTER SET utf8mb4 PATH '$')) c
    WHERE emt_words_raises(s) = 1 AND emt_try_parse_words(s) IS NULL), 17);
CALL emt_check('recur_quarter', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.recur_quarter[*]' COLUMNS (wy BIGINT PATH '$.week_year', q INT PATH '$.quarter_number',
        n INT PATH '$.n', wd INT PATH '$.iso_weekday', d INT PATH '$.day')) c
    WHERE emt_nth_weekday_of_quarter(wy, q, n, wd) = d), 60);
CALL emt_check('recur_year', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.recur_year[*]' COLUMNS (wy BIGINT PATH '$.week_year',
        n INT PATH '$.n', wd INT PATH '$.iso_weekday', d INT PATH '$.day')) c
    WHERE emt_nth_weekday_of_year(wy, n, wd) = d), 25);
CALL emt_check('next_quarterly', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.next_quarterly[*]' COLUMNS (a DECIMAL(40,0) PATH '$.after_unix_ns',
        n INT PATH '$.n', wd INT PATH '$.iso_weekday', nx DECIMAL(40,0) PATH '$.next_unix_ns')) c
    WHERE emt_next_quarterly(a, n, wd) = nx), 60);
CALL emt_check('draft 6 spot checks', (SELECT
      (BINARY emt_words(emt_parse('2026@346.534'), 'quarter') = 'the 11th Thursday of Q4 2026')
    + (BINARY emt_words(emt_parse('2026@346'), 'display') = CONCAT('Thursday ', _utf8mb4 0xC2B7, ' week 50 ', _utf8mb4 0xC2B7, ' Q4'))
    + (BINARY emt_words(emt_parse('2026@367'), 'quarter') = 'leap Thursday 2026')
    + (emt_parse_words('the 1st Thursday of Spring 2026') = emt_parse('2026@094'))
    + (emt_parse_words('the 13th Friday of Q1 2026') = emt_parse('2026@088'))
    + (emt_ordinal(1) = '1st' AND emt_ordinal(2) = '2nd' AND emt_ordinal(3) = '3rd' AND emt_ordinal(11) = '11th' AND emt_ordinal(12) = '12th'
       AND emt_ordinal(13) = '13th' AND emt_ordinal(21) = '21st' AND emt_ordinal(22) = '22nd' AND emt_ordinal(53) = '53rd' AND emt_ordinal(111) = '111th')
    + (emt_words(NULL, 'day') IS NULL AND emt_words(0, NULL) IS NULL AND emt_parse_words(NULL) IS NULL AND emt_iso_week(NULL) IS NULL)
    + (emt_nth_weekday_of_quarter(2026, 1, 3, 1) = 14 AND emt_nth_weekday_of_quarter(2026, 4, 3, 1) = 287)
    + (emt_next_quarterly(emt_parse('2026@014'), 3, 1) = emt_parse('2026@105'))
    + (emt_try_parse_words('the 11th Thursday of Q4 1234567890') IS NULL AND emt_try_parse_words(CONCAT('2026 day 346', CHAR(10))) IS NULL)
    + (emt_misc_raises(0) AND emt_misc_raises(1) AND emt_misc_raises(2) AND emt_misc_raises(3) AND emt_misc_raises(4)
       AND emt_misc_raises(5) AND emt_misc_raises(6) AND emt_misc_raises(7) AND emt_misc_raises(8) AND emt_misc_raises(9))), 11);

-- draft 7: units of duration (dd, cd, constants), durations in words, moons.
CALL emt_check('units: the five constants by symbol and by name', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.units[*]' COLUMNS (
        nm VARCHAR(16) PATH '$.name', sym VARCHAR(4) PATH '$.symbol', ns DECIMAL(40,0) PATH '$.ns')) c
    WHERE emt_unit_ns(sym) = ns AND emt_unit_ns(nm) = ns AND emt_parse_duration(CONCAT('1', sym)) = ns), 5);
CALL emt_check('duration_units: dd and cd at 0, 3 and 13 / 0, 2 and 12 digits, format, parse and format(parse) (52 rows x 6)', (SELECT SUM(
      (BINARY emt_duration(ns, 'dd', 0) = dd0 AND emt_parse_duration(dd0) = p_dd0 AND BINARY emt_duration(p_dd0, 'dd', 0) = dd0)
    + (BINARY emt_duration(ns, 'dd', 3) = dd3 AND emt_parse_duration(dd3) = p_dd3 AND BINARY emt_duration(p_dd3, 'dd', 3) = dd3)
    + (BINARY emt_duration(ns, 'dd', 13) = dd13 AND emt_parse_duration(dd13) = p_dd13 AND BINARY emt_duration(p_dd13, 'dd', 13) = dd13)
    + (BINARY emt_duration(ns, 'cd', 0) = cd0 AND emt_parse_duration(cd0) = p_cd0 AND BINARY emt_duration(p_cd0, 'cd', 0) = cd0)
    + (BINARY emt_duration(ns, 'cd', 2) = cd2 AND emt_parse_duration(cd2) = p_cd2 AND BINARY emt_duration(p_cd2, 'cd', 2) = cd2)
    + (BINARY emt_duration(ns, 'cd', 12) = cd12 AND emt_parse_duration(cd12) = p_cd12 AND BINARY emt_duration(p_cd12, 'cd', 12) = cd12))
    FROM JSON_TABLE(@doc, '$.duration_units[*]' COLUMNS (ns DECIMAL(40,0) PATH '$.ns',
        dd0 VARCHAR(80) PATH '$.dd0', p_dd0 DECIMAL(40,0) PATH '$.parsed_dd0', dd3 VARCHAR(80) PATH '$.dd3', p_dd3 DECIMAL(40,0) PATH '$.parsed_dd3',
        dd13 VARCHAR(80) PATH '$.dd13', p_dd13 DECIMAL(40,0) PATH '$.parsed_dd13', cd0 VARCHAR(80) PATH '$.cd0', p_cd0 DECIMAL(40,0) PATH '$.parsed_cd0',
        cd2 VARCHAR(80) PATH '$.cd2', p_cd2 DECIMAL(40,0) PATH '$.parsed_cd2', cd12 VARCHAR(80) PATH '$.cd12', p_cd12 DECIMAL(40,0) PATH '$.parsed_cd12')) c), 312);
DROP TABLE IF EXISTS emt_test_dwords;
CREATE TABLE emt_test_dwords AS
SELECT t.ns, k.k, k.unit, k.style, k.p,
       CASE k.k WHEN 'auto_short' THEN auto_short WHEN 'auto_formal' THEN auto_formal WHEN 'short_cd0' THEN short_cd0 WHEN 'formal_cd0' THEN formal_cd0
                WHEN 'short_cd2' THEN short_cd2 WHEN 'formal_cd2' THEN formal_cd2 WHEN 'short_dd1' THEN short_dd1 WHEN 'formal_dd1' THEN formal_dd1
                WHEN 'short_d3' THEN short_d3 WHEN 'formal_d3' THEN formal_d3 WHEN 'short_md0' THEN short_md0 WHEN 'formal_md0' THEN formal_md0
                WHEN 'short_ud0' THEN short_ud0 ELSE formal_ud0 END AS txt
FROM JSON_TABLE(@doc, '$.duration_words[*]' COLUMNS (ns DECIMAL(40,0) PATH '$.ns',
        auto_short VARCHAR(100) PATH '$.auto_short', auto_formal VARCHAR(100) PATH '$.auto_formal',
        short_cd0 VARCHAR(100) PATH '$.short_cd0', formal_cd0 VARCHAR(100) PATH '$.formal_cd0', short_cd2 VARCHAR(100) PATH '$.short_cd2',
        formal_cd2 VARCHAR(100) PATH '$.formal_cd2', short_dd1 VARCHAR(100) PATH '$.short_dd1', formal_dd1 VARCHAR(100) PATH '$.formal_dd1',
        short_d3 VARCHAR(100) PATH '$.short_d3', formal_d3 VARCHAR(100) PATH '$.formal_d3', short_md0 VARCHAR(100) PATH '$.short_md0',
        formal_md0 VARCHAR(100) PATH '$.formal_md0', short_ud0 VARCHAR(100) PATH '$.short_ud0', formal_ud0 VARCHAR(100) PATH '$.formal_ud0')) t,
     (SELECT 'auto_short' AS k, 'auto' AS unit, 'short' AS style, 0 AS p UNION ALL SELECT 'auto_formal', 'auto', 'formal', 0
      UNION ALL SELECT 'short_cd0', 'cd', 'short', 0 UNION ALL SELECT 'formal_cd0', 'cd', 'formal', 0
      UNION ALL SELECT 'short_cd2', 'cd', 'short', 2 UNION ALL SELECT 'formal_cd2', 'cd', 'formal', 2
      UNION ALL SELECT 'short_dd1', 'dd', 'short', 1 UNION ALL SELECT 'formal_dd1', 'dd', 'formal', 1
      UNION ALL SELECT 'short_d3', 'd', 'short', 3 UNION ALL SELECT 'formal_d3', 'd', 'formal', 3
      UNION ALL SELECT 'short_md0', 'md', 'short', 0 UNION ALL SELECT 'formal_md0', 'md', 'formal', 0
      UNION ALL SELECT 'short_ud0', 'ud', 'short', 0 UNION ALL SELECT 'formal_ud0', 'ud', 'formal', 0) k;
CALL emt_check('duration_words: 50 rows x 14 forms (auto, cd, dd, d, md, ud; short and formal) written exactly', (SELECT COUNT(*) FROM emt_test_dwords
    WHERE BINARY emt_duration_words(ns, unit, style, p) = txt), 700);
CALL emt_check('duration_words: each read back by emt_parse_duration_words equals emt_parse_duration of the number and symbol', (SELECT COUNT(*) FROM emt_test_dwords
    WHERE unit <> 'auto' AND emt_parse_duration_words(txt) = emt_parse_duration(emt_duration(ns, unit, p))
      AND BINARY emt_duration_words(emt_parse_duration_words(txt), unit, style, p) = txt), 600);
CALL emt_check('duration_words: auto forms read back and re-written unchanged', (SELECT COUNT(*) FROM emt_test_dwords
    WHERE unit = 'auto' AND BINARY emt_duration_words(emt_parse_duration_words(txt), 'auto', style, 0) = txt
      AND emt_try_parse_duration_words(txt) = emt_parse_duration_words(txt)), 100);
CALL emt_check('duration_words_ok', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.duration_words_ok[*]' COLUMNS (input VARCHAR(100) CHARACTER SET utf8mb4 PATH '$.input', ns DECIMAL(40,0) PATH '$.ns')) c
    WHERE emt_parse_duration_words(input) = ns), 19);
CALL emt_check('duration_words_bad: rejected by emt_parse_duration_words and emt_try_parse_duration_words', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.duration_words_bad[*]' COLUMNS (s VARCHAR(100) CHARACTER SET utf8mb4 PATH '$')) c
    WHERE emt_dwords_raises(s) = 1 AND emt_try_parse_duration_words(s) IS NULL), 24);
DROP TABLE IF EXISTS emt_test_moons;
CREATE TABLE emt_test_moons AS
SELECT t.*, emt_make(wy, d, 0) AS u FROM JSON_TABLE(@doc, '$.moons[*]' COLUMNS (
    wy BIGINT PATH '$.week_year', d INT PATH '$.day', moon INT PATH '$.moon', dom INT PATH '$.day_of_moon',
    w VARCHAR(128) CHARACTER SET utf8mb4 PATH '$.words')) t;
CALL emt_check('moons: emt_moon and emt_day_of_moon (NULL in the leap week), the moon style, read back', (SELECT COUNT(*) FROM emt_test_moons
    WHERE emt_moon(u) <=> moon AND emt_day_of_moon(u) <=> dom AND BINARY emt_words(u, 'moon') = w
      AND emt_parse_words(w) = u AND emt_try_parse_words(w) = u), 377);
CALL emt_check('moons: leap-week rows have no moon and read as the leap form', (SELECT COUNT(*) FROM emt_test_moons
    WHERE d >= 364 AND moon IS NULL AND emt_moon(u) IS NULL AND w LIKE BINARY 'leap %'), (SELECT COUNT(*) FROM emt_test_moons WHERE d >= 364));
CALL emt_check('moons_bad: rejected by emt_parse_words and emt_try_parse_words', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.moons_bad[*]' COLUMNS (s VARCHAR(200) CHARACTER SET utf8mb4 PATH '$')) c
    WHERE emt_words_raises(s) = 1 AND emt_try_parse_words(s) IS NULL), 14);
CALL emt_check('draft 7 spot checks', (SELECT
      (BINARY emt_duration(1728000000000, 'cd', 0) = '2cd' AND emt_parse_duration('2cd') = 1728000000000)
    + (BINARY emt_duration(1800000000000, 'd', 3) = '0.020d')
    + (BINARY emt_duration_words(1800000000000, 'auto', 'short', 0) = '2 centi' AND BINARY emt_duration_words(1800000000000, 'auto', 'formal', 0) = '2 centidays')
    + (BINARY emt_duration_words(8640000000000, 'dd', 'formal', 0) = '1 deciday' AND BINARY emt_duration_words(-86400000000000, 'auto', 'short', 0) = '-1 day')
    + (BINARY emt_duration_words(86400000, 'µd', 'formal', 0) = '1 microday')
    + (BINARY emt_words(emt_parse('2026@346'), 'moon') = 'moon 13, day 11, 2026' AND emt_parse_words('moon 13, day 11, 2026') = emt_parse('2026@346'))
    + (emt_unit_ns('µd') = 86400000 AND emt_unit_ns(NULL) IS NULL AND emt_duration_words(NULL, 'auto', 'short', 0) IS NULL AND emt_moon(NULL) IS NULL)
    + (emt_d7_raises(0) AND emt_d7_raises(1) AND emt_d7_raises(2) AND emt_d7_raises(3) AND emt_d7_raises(4) AND emt_d7_raises(5))), 8);

-- review fixes (2026-12-10)
CALL emt_check('review: week-years limited to +-999999999 like the other engines; out-of-range instants raise instead of formatting', (SELECT
      (emt_year_start(999999999) IS NOT NULL AND emt_year_length(999999999) IN (364, 371) AND emt_year_start(-999999999) IS NOT NULL)
    + (emt_misc_raises(10) AND emt_misc_raises(11) AND emt_misc_raises(14))
    + (emt_misc_raises(12) AND emt_misc_raises(13))), 3);
CALL emt_check('review: a NULL precision gives NULL, like a NULL instant (six formatters)', (SELECT
    emt_stamp(0, NULL) IS NULL AND emt_short(0, NULL) IS NULL AND emt_time(0, NULL) IS NULL AND emt_clock(0, NULL) IS NULL
    AND emt_mjd(0, NULL) IS NULL AND emt_duration(0, 'd', NULL) IS NULL AND emt_restricted(0, NULL) IS NULL), 1);
CALL emt_check('review: library functions installed (all of them SQL SECURITY INVOKER)', (SELECT COUNT(*) FROM information_schema.ROUTINES
    WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'FUNCTION' AND ROUTINE_NAME LIKE 'emt%' AND RIGHT(ROUTINE_NAME, 7) <> '_raises'
      AND SECURITY_TYPE = 'INVOKER'), 70);
CALL emt_check('review: no library function is SQL SECURITY DEFINER', (SELECT COUNT(*) FROM information_schema.ROUTINES
    WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'FUNCTION' AND ROUTINE_NAME LIKE 'emt%' AND RIGHT(ROUTINE_NAME, 7) <> '_raises'
      AND SECURITY_TYPE <> 'INVOKER'), 0);
CALL emt_check('review: every library function was created under the script''s own sql_mode (no NO_BACKSLASH_ESCAPES, no ANSI_QUOTES)', (SELECT COUNT(*) FROM information_schema.ROUTINES
    WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'FUNCTION' AND ROUTINE_NAME LIKE 'emt%' AND RIGHT(ROUTINE_NAME, 7) <> '_raises'
      AND (SQL_MODE LIKE '%NO_BACKSLASH_ESCAPES%' OR SQL_MODE LIKE '%ANSI_QUOTES%')), 0);

-- MySQL refuses stored functions in generated columns and functional indexes (error 3763), so an
-- indexed stamp column is kept by triggers instead. This is the pattern the README recommends.
DROP TABLE IF EXISTS emt_test_events;
CREATE TABLE emt_test_events (
    id INT AUTO_INCREMENT PRIMARY KEY,
    utc DATETIME(6) NOT NULL,
    stamp VARCHAR(64) CHARACTER SET ascii NOT NULL DEFAULT '',
    KEY (stamp)
);
CREATE TRIGGER emt_test_events_bi BEFORE INSERT ON emt_test_events FOR EACH ROW SET NEW.stamp = emt_stamp(emt_from_utc(NEW.utc), 5);
CREATE TRIGGER emt_test_events_bu BEFORE UPDATE ON emt_test_events FOR EACH ROW SET NEW.stamp = emt_stamp(emt_from_utc(NEW.utc), 5);
INSERT INTO emt_test_events (utc) SELECT DISTINCT utc FROM emt_test_native;
CALL emt_check('trigger-maintained stamp column equals the vectors (distinct microsecond instants)',
    (SELECT COUNT(*) FROM emt_test_events e WHERE EXISTS (SELECT 1 FROM emt_test_native n WHERE n.utc = e.utc AND BINARY n.stamp5 = e.stamp)),
    (SELECT COUNT(DISTINCT utc) FROM emt_test_native));
UPDATE emt_test_events SET utc = '2027-01-01 00:00:00' WHERE id = 1;
CALL emt_check('... and follows an UPDATE', (SELECT COUNT(*) FROM emt_test_events WHERE id = 1 AND stamp = '2026@368.00000'), 1);

DROP TABLE emt_test_words; DROP FUNCTION emt_words_raises; DROP FUNCTION emt_misc_raises;
DROP TABLE emt_test_dwords; DROP TABLE emt_test_moons; DROP FUNCTION emt_dwords_raises; DROP FUNCTION emt_d7_raises;
DROP TABLE emt_test_events; DROP TABLE emt_test_native; DROP TABLE emt_test_instants; DROP TABLE emt_test_roundtrip; DROP TABLE emt_test_roundtrip_us;
DROP PROCEDURE emt_check; DROP PROCEDURE emt_check_loaded; DROP FUNCTION emt_parse_raises; DROP FUNCTION emt_time_raises; DROP FUNCTION emt_plus_raises; DROP FUNCTION emt_duration_raises; DROP FUNCTION emt_stamp_raises;
SELECT 'ALL MYSQL TESTS PASSED' AS result;
