-- Batch-protocol answers for the MySQL / MariaDB library (libs/sql/mysql/emt.sql), loaded by
-- mysql-batch.sh after the library. Any error the library raises becomes ERR; an integer that does
-- not fit the library's parameter type becomes UNSUPPORTED.
-- native: emt_to_utc (DATETIME(6), floored to the microsecond) -> emt_from_utc -> emt_stamp(·, 18); NULL is ERR.
DELIMITER //
DROP FUNCTION IF EXISTS cc_b //
CREATE FUNCTION cc_b(x BOOLEAN) RETURNS VARCHAR(1) DETERMINISTIC NO SQL RETURN IF(x, '1', '0') //

DROP FUNCTION IF EXISTS cc_field //
CREATE FUNCTION cc_field(line TEXT CHARACTER SET utf8mb4, k INT) RETURNS TEXT CHARACTER SET utf8mb4 DETERMINISTIC NO SQL
    RETURN SUBSTRING_INDEX(SUBSTRING_INDEX(line, '\t', k), '\t', -1) //

DROP FUNCTION IF EXISTS cc_answer //
CREATE FUNCTION cc_answer(line TEXT CHARACTER SET utf8mb4) RETURNS TEXT CHARACTER SET utf8mb4 DETERMINISTIC NO SQL
BEGIN
    DECLARE n INT DEFAULT CHAR_LENGTH(line) - CHAR_LENGTH(REPLACE(line, '\t', '')) + 1;
    DECLARE op TEXT CHARACTER SET utf8mb4 DEFAULT cc_field(line, 1);
    DECLARE a2 TEXT CHARACTER SET utf8mb4 DEFAULT cc_field(line, 2);
    DECLARE a3 TEXT CHARACTER SET utf8mb4 DEFAULT cc_field(line, 3);
    DECLARE a4 TEXT CHARACTER SET utf8mb4 DEFAULT cc_field(line, 4);
    DECLARE ns DECIMAL(40,0);
    DECLARE p INT;
    DECLARE i INT;
    DECLARE j INT;
    DECLARE big BIGINT;
    DECLARE t BIGINT;
    DECLARE r TEXT CHARACTER SET utf8mb4;
    -- 1. cast the request's integers into the library's parameter types
    BEGIN
        DECLARE EXIT HANDLER FOR 1264, 1690, 1292 RETURN 'UNSUPPORTED';   -- out of range for the type
        DECLARE EXIT HANDLER FOR SQLEXCEPTION, SQLWARNING RETURN 'ERR';
        IF op = 'format' AND n = 4 THEN SET p = a3; SET ns = a4;
        ELSEIF op IN ('fields', 'native') AND n = 2 THEN SET ns = a2;
        ELSEIF op = 'duration' AND n = 4 THEN SET p = a3; SET ns = a4;
        ELSEIF op = 'spoken' AND n = 2 THEN SET i = a2;
        ELSEIF op = 'plusyears' AND n = 4 THEN SET ns = a2; SET i = a3;
        ELSEIF op = 'yearinfo' AND n = 2 THEN SET big = a2;
        ELSEIF op = 'fromfields' AND n = 4 THEN SET big = a2; SET j = a3; SET t = a4;
        ELSEIF op IN ('parse', 'parseurl', 'time', 'parseduration') AND n = 2 THEN SET r = NULL;
        ELSE RETURN 'ERR';
        END IF;
    END;
    -- 2. call the library
    BEGIN
        DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN 'ERR';
        CASE op
        WHEN 'format' THEN
            -- IF statements, not a CASE expression: MariaDB 11.4 evaluated the other branches of a CASE
            -- expression too (emt_time with precision 2 raised inside a 'stamp' request).
            IF a2 = 'stamp' THEN SET r = emt_stamp(ns, p);
            ELSEIF a2 = 'date' THEN SET r = emt_date(ns);
            ELSEIF a2 = 'restricted' THEN SET r = emt_restricted(ns, p);
            ELSEIF a2 = 'url' THEN SET r = emt_url(ns, p);
            ELSEIF a2 = 'short' THEN SET r = emt_short(ns, p);
            ELSEIF a2 = 'time' THEN SET r = emt_time(ns, p);
            ELSEIF a2 = 'clock' THEN SET r = emt_clock(ns, p);
            ELSEIF a2 = 'mjd' THEN SET r = emt_mjd(ns, p);
            ELSE SET r = 'ERR';
            END IF;
        WHEN 'parse' THEN SET r = CAST(emt_parse(a2) AS CHAR);
        WHEN 'parseurl' THEN SET r = CAST(emt_parse_url(a2) AS CHAR);
        WHEN 'time' THEN SET r = CAST(emt_parse_time(a2) AS CHAR);
        WHEN 'fields' THEN
            SET r = CONCAT_WS(' ', emt_week_year(ns), emt_day(ns), emt_ns_of_day(ns), emt_weekday(ns), emt_week(ns),
                              emt_quarter(ns), cc_b(emt_leap_week(ns)), cc_b(emt_long_year(ns)), emt_mjd_day(ns));
        WHEN 'duration' THEN SET r = emt_duration(ns, a2, p);
        WHEN 'parseduration' THEN
            SET ns = emt_parse_duration(a2);
            IF ns < -9223372036854775808 OR ns > 9223372036854775807 THEN RETURN 'ERR'; END IF;  -- protocol: int64 answer
            SET r = CAST(ns AS CHAR);
        WHEN 'spoken' THEN SET r = emt_spoken(i);
        WHEN 'plusyears' THEN
            IF a4 NOT IN ('clamp', 'error') THEN RETURN 'ERR'; END IF;
            SET r = CAST(emt_plus_years(ns, i, a4 = 'error') AS CHAR);
        WHEN 'yearinfo' THEN SET r = CONCAT(emt_year_start(big), ' ', emt_year_length(big));
        WHEN 'fromfields' THEN SET r = CAST(emt_make(big, j, t) AS CHAR);
        WHEN 'native' THEN SET r = IFNULL(emt_stamp(emt_from_utc(emt_to_utc(ns)), 18), 'ERR');
        END CASE;
    END;
    RETURN IFNULL(r, 'NULL');
END //
DELIMITER ;
