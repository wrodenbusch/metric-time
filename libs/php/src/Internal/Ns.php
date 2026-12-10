<?php

declare(strict_types=1);

namespace EarthMetricTime\Internal;

use EarthMetricTime\Calendar;
use EarthMetricTime\EmtException;

/**
 * Exact arithmetic on nanosecond counts that do not fit in a 64-bit integer.
 *
 * A count is held as (days, nsOfDay) with 0 <= nsOfDay < 86.4e12, and exchanged as a decimal
 * string. Nothing here uses floats, bcmath or gmp.
 *
 * @internal
 */
final class Ns
{
    private const D = Calendar::NS_PER_DAY;
    private const E11 = 100_000_000_000;

    /**
     * Nanoseconds (int, or decimal string of any length) -> [floor(ns / day), ns mod day].
     *
     * @return array{0: int, 1: int}
     */
    public static function split(int|string $ns): array
    {
        if (\is_int($ns)) {
            return [Calendar::floorDiv($ns, self::D), Calendar::floorMod($ns, self::D)];
        }
        if (preg_match('/\A(-?)([0-9]+)\z/', $ns, $m) !== 1) {
            throw new EmtException('nanoseconds must be an int or a decimal integer string');
        }
        $q = 0;
        $r = 0;
        $digits = $m[2];
        $n = \strlen($digits);
        for ($i = 0; $i < $n; ++$i) {
            $r = $r * 10 + (\ord($digits[$i]) - 48);   // < 8.64e14
            if ($q > Calendar::MAX_ABS_UNIX_DAY) {
                throw new EmtException('nanosecond count is outside the supported range');
            }
            $q = $q * 10 + intdiv($r, self::D);
            $r %= self::D;
        }
        if ($m[1] === '-') {
            if ($r === 0) {
                $q = -$q;
            } else {
                $q = -$q - 1;
                $r = self::D - $r;
            }
        }
        Calendar::checkUnixDay($q);
        return [$q, $r];
    }

    /** [days, nsOfDay] -> decimal string of days * 86.4e12 + nsOfDay. */
    public static function join(int $days, int $nsOfDay): string
    {
        $neg = $days < 0;
        if ($neg) {
            // -(a * D + b) with a >= 0 and 0 <= b <= D
            if ($nsOfDay === 0) {
                $a = -$days;
                $b = 0;
            } else {
                $a = -$days - 1;
                $b = self::D - $nsOfDay;
            }
        } else {
            $a = $days;
            $b = $nsOfDay;
        }
        // D = 864e11, so a * D + b = (a * 864 + b div 1e11) * 1e11 + b mod 1e11
        $hi = $a * 864 + intdiv($b, self::E11);
        $lo = $b % self::E11;
        $s = $hi === 0 ? (string) $lo : $hi . str_pad((string) $lo, 11, '0', STR_PAD_LEFT);
        return ($neg && $s !== '0' ? '-' : '') . $s;
    }

    /** Does days * 86.4e12 + nsOfDay fit in a PHP int? */
    public static function fitsInt(int $days, int $nsOfDay): bool
    {
        if ($days > 106751 || $days < -106752) {
            return false;
        }
        if ($days === 106751) {
            return $nsOfDay <= PHP_INT_MAX - 106751 * self::D;
        }
        if ($days === -106752) {
            return $nsOfDay - self::D >= PHP_INT_MIN + 106751 * self::D;
        }
        return true;
    }

    public static function toInt(int $days, int $nsOfDay): int
    {
        if (!self::fitsInt($days, $nsOfDay)) {
            throw new EmtException('value does not fit in a 64-bit nanosecond count; use the string form');
        }
        return $days < 0 ? ($days + 1) * self::D + ($nsOfDay - self::D) : $days * self::D + $nsOfDay;
    }

    /** The first $precision decimals of nsOfDay / day, truncated. Long division, no overflow. */
    public static function fracDigits(int $nsOfDay, int $precision): string
    {
        $out = '';
        $r = $nsOfDay;
        for ($i = 0; $i < $precision; ++$i) {
            $r *= 10;                       // < 8.64e14
            $out .= \chr(48 + intdiv($r, self::D));
            $r %= self::D;
        }
        return $out;
    }

    /**
     * 0.<digits> of a day as nanoseconds: [floor, rem, pow], where the exact value is
     * floor + rem / pow nanoseconds with 0 <= rem < pow (pow is 1 up to 11 digits, else
     * 10^(len - 11)). Up to 18 digits; nothing overflows.
     *
     * @return array{0: int, 1: int, 2: int}
     */
    public static function fracParts(string $digits): array
    {
        $len = \strlen($digits);
        if ($len === 0) {
            return [0, 0, 1];
        }
        if ($len > 18) {
            throw new EmtException('too many fraction digits');
        }
        if ($len <= 11) {
            return [(int) $digits * 864 * 10 ** (11 - $len), 0, 1];
        }
        // digits = hi * 10^m + lo;  digits * 864e11 / 10^len = hi * 864 + lo * 864 / 10^m
        $m = $len - 11;
        $hi = (int) substr($digits, 0, 11);
        $lo = (int) substr($digits, 11);
        $pow = 10 ** $m;
        $t = $lo * 864;
        return [$hi * 864 + intdiv($t, $pow), $t % $pow, $pow];
    }

    /**
     * The written fraction 0.<digits> of a day names the interval [U, U+1) / 10^len day.
     * Returns the EARLIEST whole nanosecond inside it; if the interval is narrower than a
     * nanosecond and holds none, the floor of its start (SPEC section 3, `_earliest` in the
     * reference). One interval is 864 / pow nanoseconds wide.
     */
    public static function fracToNs(string $digits): int
    {
        [$floor, $rem, $pow] = self::fracParts($digits);
        if ($rem === 0) {
            return $floor;                           // the start is itself a whole nanosecond
        }
        // the next nanosecond is (pow - rem) / pow ns after the start: inside iff that is < 864 / pow
        return $pow - $rem < 864 ? $floor + 1 : $floor;
    }

    /**
     * The same rule for a NEGATIVE value -0.<digits> day: the interval is
     * [-(U), -(U) + 1) / 10^len day. Returns the non-negative count c such that the answer is
     * -c nanoseconds.
     */
    public static function negFracToNs(string $digits): int
    {
        [$floor, $rem, $pow] = self::fracParts($digits);
        // start = -(floor + rem/pow) ns; its ceiling is -floor, which lies inside iff rem/pow < 864/pow
        return ($rem === 0 || $rem < 864) ? $floor : $floor + 1;
    }

    /**
     * The same rule for a fraction of ANY length (durations in microdays can carry 24 digits):
     * the smallest whole number of nanoseconds inside [0.<digits>, 0.<digits> + 10^-len) day,
     * else the floor of its start. The result is 0..86.4e12 inclusive (the top value means
     * "one whole day"). Exact: the product digits * 86.4e12 is built as a decimal string.
     */
    public static function fracEarliest(string $digits): int
    {
        $len = \strlen($digits);
        if ($len === 0) {
            return 0;
        }
        // schoolbook multiplication by D, least significant digit first; carry stays below D
        $product = '';
        $carry = 0;
        for ($i = $len - 1; $i >= 0; --$i) {
            $t = (\ord($digits[$i]) - 48) * self::D + $carry;     // < 10 * 86.4e12
            $product = \chr(48 + $t % 10) . $product;
            $carry = intdiv($t, 10);
        }
        $floor = $carry;                       // digits * D div 10^len, below D
        if (trim($product, '0') === '') {
            return $floor;                     // the start is itself a whole nanosecond
        }
        // the next nanosecond is (10^len - rem) / 10^len ns after the start: inside iff 10^len - rem < D
        $gap = ltrim(self::complement($product), '0');
        $inside = \strlen($gap) < 14 || (\strlen($gap) === 14 && (int) $gap < self::D);
        return $inside ? $floor + 1 : $floor;
    }

    /** 10^len(digits) - digits, as a string of the same length. Requires digits != 0. */
    public static function complement(string $digits): string
    {
        $out = $digits;
        $carry = 1;
        for ($i = \strlen($digits) - 1; $i >= 0; --$i) {
            $d = 9 - (\ord($digits[$i]) - 48) + $carry;
            $carry = intdiv($d, 10);
            $out[$i] = \chr(48 + $d % 10);
        }
        return $out;
    }

    public static function checkPrecision(int $precision, int $min = 0): void
    {
        if ($precision < $min || $precision > Calendar::MAX_FRACTION_DIGITS) {
            throw new EmtException("precision must be between $min and " . Calendar::MAX_FRACTION_DIGITS);
        }
    }
}
