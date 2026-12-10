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
              WHEN 3 THEN SET r = emt_make(2025, 364, 0); WHEN 4 THEN SET r = emt_duration(1, 'cd', 3); END CASE;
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
CALL emt_check('vectors: duration_ok', JSON_LENGTH(@doc, '$.duration_ok'), 17);
CALL emt_check('vectors: duration_bad', JSON_LENGTH(@doc, '$.duration_bad'), 20);
CALL emt_check('vectors: duration_roundtrip', JSON_LENGTH(@doc, '$.duration_roundtrip'), 200);
CALL emt_check('vectors: spoken', JSON_LENGTH(@doc, '$.spoken'), 1000);
CALL emt_check('vectors: spec_version is 1.0-draft5', JSON_UNQUOTE(JSON_EXTRACT(@doc, '$.spec_version')) = '1.0-draft5', 1);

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
    WHERE emt_parse_duration(input) = ns), 17);
CALL emt_check('duration_bad: rejected', (SELECT COUNT(*) FROM JSON_TABLE(@doc, '$.duration_bad[*]' COLUMNS (s VARCHAR(100) CHARACTER SET utf8mb4 PATH '$')) c
    WHERE emt_duration_raises(s) = 1), 20);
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

DROP TABLE emt_test_events; DROP TABLE emt_test_native; DROP TABLE emt_test_instants; DROP TABLE emt_test_roundtrip; DROP TABLE emt_test_roundtrip_us;
DROP PROCEDURE emt_check; DROP PROCEDURE emt_check_loaded; DROP FUNCTION emt_parse_raises; DROP FUNCTION emt_time_raises; DROP FUNCTION emt_plus_raises; DROP FUNCTION emt_duration_raises; DROP FUNCTION emt_stamp_raises;
SELECT 'ALL MYSQL TESTS PASSED' AS result;
