<?php

declare(strict_types=1);

namespace EarthMetricTime\Internal;

use EarthMetricTime\Calendar;
use EarthMetricTime\EmtException;
use EarthMetricTime\ParseException;
use EarthMetricTime\WordStyle;

/**
 * English dates in words (SPEC section 3a; reference `words`, `parse_words`, `ordinal`).
 *
 * @internal
 */
final class Words
{
    public const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    public const SEASONS = ['Winter', 'Spring', 'Summer', 'Fall'];

    private const YEAR = '(-?[0-9]{4,})';
    private const WD = '(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)';
    private const ORD = '([1-9][0-9]?)(st|nd|rd|th)';

    private function __construct()
    {
    }

    /** "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", ... */
    public static function ordinal(int $n): string
    {
        $m = abs($n) % 100;
        if ($m >= 10 && $m <= 20) {
            return $n . 'th';
        }
        return $n . match (abs($n) % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            default => 'th',
        };
    }

    /** The year as in a stamp: at least four digits, "-" for negative years. */
    public static function year(int $weekYear): string
    {
        return ($weekYear < 0 ? '-' : '') . str_pad((string) abs($weekYear), 4, '0', STR_PAD_LEFT);
    }

    public static function format(int $weekYear, int $day, WordStyle $style): string
    {
        $wd = self::WEEKDAYS[$day % 7];
        $y = self::year($weekYear);
        $leap = $day >= 364;
        $isoWeek = intdiv($day, 7) + 1;
        if ($style === WordStyle::Day) {
            return sprintf('%s day %03d', $y, $day);
        }
        if ($style === WordStyle::Display) {
            return $leap ? "$wd · leap week" : "$wd · week $isoWeek · Q" . (intdiv($day, 91) + 1);
        }
        if ($leap && ($style === WordStyle::Quarter || $style === WordStyle::Season || $style === WordStyle::Moon)) {
            return "leap $wd $y";
        }
        $q = intdiv($day, 91) + 1;
        $wq = intdiv($day % 91, 7) + 1;
        return match ($style) {
            WordStyle::Quarter => 'the ' . self::ordinal($wq) . " $wd of Q$q $y",
            WordStyle::Season => 'the ' . self::ordinal($wq) . " $wd of " . self::SEASONS[$q - 1] . " $y",
            WordStyle::Year => 'the ' . self::ordinal($isoWeek) . " $wd of $y",
            WordStyle::Week => "$wd of week $isoWeek, $y",
            WordStyle::Moon => 'moon ' . (intdiv($day, 28) + 1) . ', day ' . ($day % 28 + 1) . ", $y",
        };
    }

    /**
     * Strict inverse of format() for every style but Display.
     *
     * @return array{0: int, 1: int} [week-year, day]
     * @throws ParseException
     */
    public static function parse(string $s): array
    {
        $y = self::YEAR;
        $wd = self::WD;
        $ord = self::ORD;
        $patterns = [
            'day' => "/\\A$y day ([0-9]{3})\\z/",
            'quarter' => "/\\Athe $ord $wd of Q([1-4]) $y\\z/",
            'season' => "/\\Athe $ord $wd of (Winter|Spring|Summer|Fall|Autumn) $y\\z/",
            'year' => "/\\Athe $ord $wd of $y\\z/",
            'week' => "/\\A$wd of week ([1-9][0-9]?), $y\\z/",
            'leap' => "/\\Aleap $wd $y\\z/",
            'moon' => "/\\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), $y\\z/",
        ];
        foreach ($patterns as $kind => $rx) {
            if (preg_match($rx, $s, $m) !== 1) {
                continue;
            }
            if ($kind === 'day') {
                $wy = self::yearOf($m[1], $s);
                $d = (int) $m[2];
            } elseif ($kind === 'leap') {
                $wy = self::yearOf($m[2], $s);
                $d = 364 + self::weekdayIndex($m[1]);
            } elseif ($kind === 'moon') {
                $moon = (int) $m[1];
                $dayOfMoon = (int) $m[2];
                if ($moon > 13 || $dayOfMoon > 28) {
                    throw new ParseException('a year has 13 moons of 28 days: ' . Text::quote($s));
                }
                $wy = self::yearOf($m[3], $s);
                $d = ($moon - 1) * 28 + $dayOfMoon - 1;
            } elseif ($kind === 'week') {
                $wy = self::yearOf($m[3], $s);
                $d = ((int) $m[2] - 1) * 7 + self::weekdayIndex($m[1]);
            } else {
                $n = (int) $m[1];
                if (self::ordinal($n) !== $m[1] . $m[2]) {
                    throw new ParseException('wrong ordinal suffix: ' . Text::quote($s));
                }
                $w = self::weekdayIndex($m[3]);
                if ($kind === 'year') {
                    $wy = self::yearOf($m[4], $s);
                    $d = ($n - 1) * 7 + $w;
                } else {
                    $q = $kind === 'quarter'
                        ? (int) $m[4] - 1
                        : ($m[4] === 'Autumn' ? 3 : (int) array_search($m[4], self::SEASONS, true));
                    $wy = self::yearOf($m[5], $s);
                    if ($n > 13) {
                        throw new ParseException('a quarter has 13 weeks: ' . Text::quote($s));
                    }
                    $d = $q * 91 + ($n - 1) * 7 + $w;
                }
            }
            try {
                $len = Calendar::yearLength($wy);
            } catch (EmtException $e) {
                throw new ParseException($e->getMessage() . ': ' . Text::quote($s), 0, $e);
            }
            if ($d < 0 || $d >= $len) {
                throw new ParseException('no such day in that year: ' . Text::quote($s));
            }
            return [$wy, $d];
        }
        throw new ParseException('not an Earth Metric Time date in words: ' . Text::quote($s));
    }

    private static function weekdayIndex(string $name): int
    {
        return (int) array_search($name, self::WEEKDAYS, true);
    }

    private static function yearOf(string $g, string $s): int
    {
        $digits = ltrim($g, '-');
        if (($g[0] === '-' && trim($digits, '0') === '') || (\strlen($digits) > 4 && $digits[0] === '0')) {
            throw new ParseException('non-canonical year: ' . Text::quote($s));
        }
        if (\strlen($digits) > 9) {
            throw new ParseException('year outside the supported range: ' . Text::quote($s));
        }
        return (int) $g;
    }
}
