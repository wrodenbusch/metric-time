<?php

declare(strict_types=1);

namespace EarthMetricTime;

/**
 * Calendar arithmetic of SPEC section 2. Pure 64-bit integer arithmetic.
 *
 * PHP's intdiv() and % truncate toward zero; everything here goes through floorDiv()/floorMod().
 *
 * @internal Not part of the public API and not covered by semantic versioning: its helpers deal in
 *           Gregorian years (civilYear()) as well as week-years, which is the confusion SPEC section 2
 *           warns about. Use Emt (weekYear(), day(), isLongYear(), plusYears()) instead.
 */
final class Calendar
{
    public const NS_PER_DAY = 86_400_000_000_000;
    public const MJD_UNIX_EPOCH = 40_587;
    public const MAX_FRACTION_DIGITS = 18;
    /** Supported week-years: -999 999 999 ... 999 999 999 (keeps every intermediate inside int64). */
    public const MAX_ABS_WEEK_YEAR = 999_999_999;
    /** Supported Unix days: +-366 000 000 000 (a little beyond the week-year range). */
    public const MAX_ABS_UNIX_DAY = 366_000_000_000;

    private function __construct()
    {
    }

    /** $a + $b, or EmtException when the sum leaves the 64-bit range (PHP would turn it into a float). */
    public static function addExact(int $a, int $b): int
    {
        $r = $a + $b;
        if (!\is_int($r)) {
            throw new EmtException('arithmetic overflow: the result is outside the supported range');
        }
        return $r;
    }

    /** $a * $b, or EmtException when the product leaves the 64-bit range. */
    public static function mulExact(int $a, int $b): int
    {
        $r = $a * $b;
        if (!\is_int($r)) {
            throw new EmtException('arithmetic overflow: the result is outside the supported range');
        }
        return $r;
    }

    /** Division rounding toward minus infinity. */
    public static function floorDiv(int $a, int $b): int
    {
        $q = intdiv($a, $b);
        if ($a % $b !== 0 && (($a < 0) !== ($b < 0))) {
            --$q;
        }
        return $q;
    }

    /** Remainder with the sign of the divisor (0 <= result < $b for positive $b). */
    public static function floorMod(int $a, int $b): int
    {
        $r = $a % $b;
        if ($r !== 0 && (($r < 0) !== ($b < 0))) {
            $r += $b;
        }
        return $r;
    }

    /** Days since 1970-01-01 of a proleptic Gregorian date. */
    public static function daysFromCivil(int $y, int $m, int $d): int
    {
        if ($m <= 2) {
            --$y;
        }
        $era = self::floorDiv($y, 400);
        $yoe = $y - $era * 400;
        $doy = self::floorDiv(153 * ($m + ($m > 2 ? -3 : 9)) + 2, 5) + $d - 1;
        $doe = $yoe * 365 + self::floorDiv($yoe, 4) - self::floorDiv($yoe, 100) + $doy;
        return $era * 146097 + $doe - 719468;
    }

    /** Proleptic Gregorian year containing a Unix day. */
    public static function civilYear(int $unixDay): int
    {
        $z = $unixDay + 719468;
        $era = self::floorDiv($z, 146097);
        $doe = $z - $era * 146097;
        $yoe = self::floorDiv(
            $doe - self::floorDiv($doe, 1460) + self::floorDiv($doe, 36524) - self::floorDiv($doe, 146096),
            365
        );
        $doy = $doe - (365 * $yoe + self::floorDiv($yoe, 4) - self::floorDiv($yoe, 100));
        $mp = self::floorDiv(5 * $doy + 2, 153);
        $m = $mp + ($mp < 10 ? 3 : -9);
        return $yoe + $era * 400 + ($m <= 2 ? 1 : 0);
    }

    /** 0 = Monday ... 6 = Sunday. */
    public static function weekdayOfUnixDay(int $unixDay): int
    {
        return self::floorMod($unixDay + 3, 7);
    }

    /** Unix day of day 0 of a week-year: the Monday of the week containing 4 January. */
    public static function yearStart(int $weekYear): int
    {
        self::checkWeekYear($weekYear);
        return self::yearStartUnchecked($weekYear);
    }

    /** 364 or 371. */
    public static function yearLength(int $weekYear): int
    {
        self::checkWeekYear($weekYear);
        // the next year's start may lie past the public limit (for week-year 999 999 999)
        return self::yearStartUnchecked($weekYear + 1) - self::yearStartUnchecked($weekYear);
    }

    private static function yearStartUnchecked(int $weekYear): int
    {
        $jan4 = self::daysFromCivil($weekYear, 1, 4);
        return $jan4 - self::weekdayOfUnixDay($jan4);
    }

    public static function isLongYear(int $weekYear): bool
    {
        return self::yearLength($weekYear) === 371;
    }

    /** The week-year (ISO 8601 week-numbering year) containing a Unix day. */
    public static function weekYearOfUnixDay(int $unixDay): int
    {
        return self::civilYear($unixDay - self::weekdayOfUnixDay($unixDay) + 3);
    }

    /**
     * The same day number $years week-years on.
     *
     * @return array{0: int, 1: int} [week-year, day]
     */
    public static function plusYears(int $weekYear, int $day, int $years, YearOverflow $overflow = YearOverflow::Clamp): array
    {
        $y = self::addExact($weekYear, $years);
        if ($day < 0 || $day >= self::yearLength($weekYear)) {
            throw new EmtException("day $day does not exist in week-year $weekYear");
        }
        if ($day >= self::yearLength($y)) {
            if ($overflow !== YearOverflow::Clamp) {
                throw new EmtException("day $day does not exist in week-year $y");
            }
            $day = 363;
        }
        return [$y, $day];
    }

    /** @internal */
    public static function checkWeekYear(int $weekYear): void
    {
        if ($weekYear > self::MAX_ABS_WEEK_YEAR || $weekYear < -self::MAX_ABS_WEEK_YEAR) {
            throw new EmtException("week-year $weekYear is outside the supported range");
        }
    }

    /** @internal */
    public static function checkUnixDay(int $unixDay): void
    {
        if ($unixDay > self::MAX_ABS_UNIX_DAY || $unixDay < -self::MAX_ABS_UNIX_DAY) {
            throw new EmtException("day $unixDay is outside the supported range");
        }
    }
}
