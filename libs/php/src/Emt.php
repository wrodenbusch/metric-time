<?php

declare(strict_types=1);

namespace EarthMetricTime;

use EarthMetricTime\Internal\Ns;

/**
 * An instant in Earth Metric Time: one clock and one calendar for the whole Earth.
 *
 *     Emt::parse('2026@346.534')->format(3);   // "2026@346.534"
 *
 * Immutable. Nanosecond resolution. Held as (Unix day, nanosecond of day), so the full range of
 * week-years (far beyond what a 64-bit nanosecond count can hold) is exact; `unixNs()` therefore
 * returns a decimal string. All arithmetic is integer arithmetic: no floats anywhere.
 *
 * The year number is the ISO 8601 week-numbering year, NOT the Gregorian year, which is why the
 * accessor is weekYear() and there is deliberately no year().
 */
final class Emt implements \Stringable
{
    public const NS_PER_DAY = Calendar::NS_PER_DAY;

    private readonly int $weekYear;
    private readonly int $day;

    private function __construct(private readonly int $unixDay, private readonly int $nsOfDay)
    {
        Calendar::checkUnixDay($unixDay);
        if ($nsOfDay < 0 || $nsOfDay >= Calendar::NS_PER_DAY) {
            throw new EmtException('time of day out of range');
        }
        $this->weekYear = Calendar::weekYearOfUnixDay($unixDay);
        $this->day = $unixDay - Calendar::yearStart($this->weekYear);
    }

    // ------------------------------------------------------------------ construction

    /** From EMT fields. $day counts from 0; it must exist in that week-year. */
    public static function of(int $weekYear, int $day, int $nsOfDay = 0): self
    {
        if ($day < 0 || $day >= Calendar::yearLength($weekYear)) {
            throw new EmtException("day $day does not exist in week-year $weekYear");
        }
        return new self(Calendar::yearStart($weekYear) + $day, $nsOfDay);
    }

    /** From days since 1970-01-01 (UTC) and the nanosecond of that day. */
    public static function fromUnixDay(int $unixDay, int $nsOfDay = 0): self
    {
        return new self($unixDay, $nsOfDay);
    }

    /** From nanoseconds since the Unix epoch: an int, or a decimal string for values beyond 64 bits. */
    public static function fromUnixNs(int|string $unixNs): self
    {
        [$d, $ns] = Ns::split($unixNs);
        return new self($d, $ns);
    }

    /** From whole Unix seconds plus 0..999 999 999 nanoseconds. */
    public static function fromUnixSeconds(int $seconds, int $nanos = 0): self
    {
        if ($nanos < 0 || $nanos > 999_999_999) {
            throw new EmtException('nanos must be 0..999999999');
        }
        return new self(Calendar::floorDiv($seconds, 86_400), Calendar::floorMod($seconds, 86_400) * 1_000_000_000 + $nanos);
    }

    public static function fromUnixMillis(int $millis): self
    {
        return new self(Calendar::floorDiv($millis, 86_400_000), Calendar::floorMod($millis, 86_400_000) * 1_000_000);
    }

    public static function fromUnixMicros(int $micros): self
    {
        return new self(Calendar::floorDiv($micros, 86_400_000_000), Calendar::floorMod($micros, 86_400_000_000) * 1_000);
    }

    /** From a Modified Julian Date day number and the nanosecond of that day. */
    public static function fromMjdDay(int $mjdDay, int $nsOfDay = 0): self
    {
        return new self($mjdDay - Calendar::MJD_UNIX_EPOCH, $nsOfDay);
    }

    /**
     * From any DateTimeInterface (DateTime, DateTimeImmutable, Carbon, ...). Goes through the
     * instant: the object's time zone has no effect on the result. Microsecond resolution.
     */
    public static function fromDateTime(\DateTimeInterface $dateTime): self
    {
        return self::fromUnixSeconds($dateTime->getTimestamp(), (int) $dateTime->format('u') * 1_000);
    }

    /** The current instant, to the microsecond (reads the system clock; never sets it). */
    public static function now(): self
    {
        return self::fromDateTime(new \DateTimeImmutable('now'));
    }

    // ------------------------------------------------------------------ fields

    /** The ISO 8601 week-numbering year. Not the Gregorian year: 1 January 2027 is 2026@368. */
    public function weekYear(): int
    {
        return $this->weekYear;
    }

    /** Day of the week-year, from 0 (0..363, or 0..370 in a long year). */
    public function day(): int
    {
        return $this->day;
    }

    /** Nanoseconds since 00:00 UTC, 0 <= n < 86 400 000 000 000. */
    public function nsOfDay(): int
    {
        return $this->nsOfDay;
    }

    /** 0 = Monday ... 6 = Sunday. */
    public function weekday(): int
    {
        return Calendar::weekdayOfUnixDay($this->unixDay);
    }

    /** Week of the week-year, from 0. The ISO week number is week() + 1. */
    public function week(): int
    {
        return intdiv($this->day, 7);
    }

    /** 0..3; 4 means the leap week (days 364-370), which belongs to no quarter. */
    public function quarter(): int
    {
        return intdiv($this->day, 91);
    }

    public function isLeapWeek(): bool
    {
        return $this->day >= 364;
    }

    /** Whether this week-year has 371 days. */
    public function isLongYear(): bool
    {
        return Calendar::isLongYear($this->weekYear);
    }

    /** The Modified Julian Date day number. */
    public function mjdDay(): int
    {
        return $this->unixDay + Calendar::MJD_UNIX_EPOCH;
    }

    public function isoWeek(): int
    {
        return $this->week() + 1;
    }

    public function isoWeekday(): int
    {
        return $this->weekday() + 1;
    }

    /** Millidays elapsed today, 0..999 (truncated). */
    public function milliday(): int
    {
        return intdiv($this->nsOfDay, 86_400_000_000);
    }

    /** Days since 1970-01-01. */
    public function unixDay(): int
    {
        return $this->unixDay;
    }

    /** Nanoseconds since the Unix epoch as a decimal string (it may not fit in an int). */
    public function unixNs(): string
    {
        return Ns::join($this->unixDay, $this->nsOfDay);
    }

    /** Whether unixNsInt() will succeed (roughly 1677-09-21 to 2262-04-11). */
    public function fitsUnixNsInt(): bool
    {
        return Ns::fitsInt($this->unixDay, $this->nsOfDay);
    }

    /** Nanoseconds since the Unix epoch as an int; throws EmtException outside the 64-bit range. */
    public function unixNsInt(): int
    {
        return Ns::toInt($this->unixDay, $this->nsOfDay);
    }

    /** Whole Unix seconds (floored). */
    public function unixSeconds(): int
    {
        return $this->unixDay * 86_400 + intdiv($this->nsOfDay, 1_000_000_000);
    }

    /** Unix milliseconds (floored); throws EmtException outside the 64-bit range. */
    public function unixMillis(): int
    {
        return self::scaledInt($this->unixDay, 86_400_000, intdiv($this->nsOfDay, 1_000_000), 'milliseconds');
    }

    /** Unix microseconds (floored); throws EmtException outside the 64-bit range. */
    public function unixMicros(): int
    {
        return self::scaledInt($this->unixDay, 86_400_000_000, intdiv($this->nsOfDay, 1_000), 'microseconds');
    }

    /** $day * $perDay + $sub as an int, or EmtException when it does not fit in 64 bits. */
    private static function scaledInt(int $day, int $perDay, int $sub, string $what): int
    {
        // borrow a day before 1970 so the product overflows only when the whole value does
        if ($day < 0 && $sub > 0) {
            $day++;
            $sub -= $perDay;
        }
        $product = $day * $perDay; // a float when it overflows
        $sum = is_int($product) ? $product + $sub : null;
        if (!is_int($sum)) {
            throw new EmtException("this instant is outside the 64-bit range of Unix $what");
        }
        return $sum;
    }

    // ------------------------------------------------------------------ formatting (truncated, never rounded)

    /** The stamp, "2026@346.53412". Precision 0 gives the date alone, "2026@346". */
    public function format(int $precision = 5): string
    {
        return $this->stamp($precision, '@');
    }

    /** The date alone, "2026@346". */
    public function formatDate(): string
    {
        return $this->stamp(0, '@');
    }

    /** "2026emt346.53412": the only fallback where "@" is not allowed (container tags, DNS labels). */
    public function formatRestricted(int $precision = 5): string
    {
        return $this->stamp($precision, 'emt');
    }

    /** "2026%40346.53412": for use inside a URL path or query. */
    public function formatUrl(int $precision = 5): string
    {
        return $this->stamp($precision, '%40');
    }

    /** "@346.534": DISPLAY ONLY (year implied). Never stored, exchanged or parsed. */
    public function formatShort(int $precision = 3): string
    {
        Ns::checkPrecision($precision);
        return sprintf('@%03d', $this->day) . ($precision > 0 ? '.' . Ns::fracDigits($this->nsOfDay, $precision) : '');
    }

    /** The time alone: "534emt", "534.12emt". Precision is at least 3. */
    public function formatTime(int $precision = 3): string
    {
        return self::formatTimeOfDay($this->nsOfDay, $precision);
    }

    /** ".534": clock faces only. Precision is at least 1. */
    public function formatClock(int $precision = 3): string
    {
        Ns::checkPrecision($precision, 1);
        return '.' . Ns::fracDigits($this->nsOfDay, $precision);
    }

    /** The day count, "mjd61384.53412": the true MJD, truncated toward minus infinity. */
    public function formatMjd(int $precision = 5): string
    {
        Ns::checkPrecision($precision);
        $mjd = $this->mjdDay();
        $frac = Ns::fracDigits($this->nsOfDay, $precision);
        if ($mjd >= 0) {
            return 'mjd' . $mjd . ($precision > 0 ? '.' . $frac : '');
        }
        // value = mjd + 0.frac with mjd < 0:  |floor(value * 10^p)| = (-mjd - 1) * 10^p + (10^p - frac)
        if ($precision === 0 || trim($frac, '0') === '') {
            return 'mjd-' . (-$mjd) . ($precision > 0 ? '.' . $frac : '');
        }
        return 'mjd-' . (-$mjd - 1) . '.' . Ns::complement($frac);
    }

    /**
     * Spoken English for the time of day, to the milliday: "five thirty-four E M T".
     * See spokenMillidays().
     */
    public function spoken(): string
    {
        return self::spokenMillidays($this->milliday());
    }

    /**
     * Spoken English for a three-digit time (millidays 0..999): the first digit as a word, then
     * the last two digits as a number, then the letters E, M, T. A final "00" is "hundred"
     * (500 "five hundred", 0 "zero hundred"), "0n" is "oh n" (505 "five oh five"), a leading 0 is
     * "zero" (41 "zero forty-one"). English only; the suffix is always said.
     *
     * @throws EmtException outside 0..999
     */
    public static function spokenMillidays(int $millidays): string
    {
        if ($millidays < 0 || $millidays > 999) {
            throw new EmtException('millidays must be 0..999');
        }
        static $ones = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven',
            'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
        static $tens = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
        $h = intdiv($millidays, 100);
        $r = $millidays % 100;
        if ($r === 0) {
            $tail = 'hundred';
        } elseif ($r < 10) {
            $tail = 'oh ' . $ones[$r];
        } elseif ($r < 20) {
            $tail = $ones[$r];
        } else {
            $tail = $tens[intdiv($r, 10)] . ($r % 10 !== 0 ? '-' . $ones[$r % 10] : '');
        }
        return $ones[$h] . ' ' . $tail . ' E M T';
    }

    /** "534emt" for a nanosecond-of-day value. */
    public static function formatTimeOfDay(int $nsOfDay, int $precision = 3): string
    {
        if ($precision < 3) {
            throw new EmtException('a time alone has at least three digits');
        }
        Ns::checkPrecision($precision);
        if ($nsOfDay < 0 || $nsOfDay >= Calendar::NS_PER_DAY) {
            throw new EmtException('time of day out of range');
        }
        $d = Ns::fracDigits($nsOfDay, $precision);
        return substr($d, 0, 3) . ($precision > 3 ? '.' . substr($d, 3) : '') . 'emt';
    }

    /** The stamp with 5 decimals, e.g. "2026@346.53412". */
    public function __toString(): string
    {
        return $this->format();
    }

    private function stamp(int $precision, string $sep): string
    {
        Ns::checkPrecision($precision);
        $y = $this->weekYear;
        $s = ($y < 0 ? '-' : '') . str_pad((string) abs($y), 4, '0', STR_PAD_LEFT) . $sep . sprintf('%03d', $this->day);
        return $precision > 0 ? $s . '.' . Ns::fracDigits($this->nsOfDay, $precision) : $s;
    }

    // ------------------------------------------------------------------ parsing (strict)

    /**
     * Parses a stamp ("2026@346.534"), the restricted form ("2026emt346.534") or a day count
     * ("mjd61384.534", "MJD 61384.534"). A written value names an interval; the result is the
     * EARLIEST nanosecond inside it (or, if the interval holds no whole nanosecond, the floor of
     * its start). So format(parse(s), p) === s, and 14 or more digits carry a nanosecond exactly.
     *
     * @throws ParseException on anything else; the whole string must match exactly.
     */
    public static function parse(string $s): self
    {
        if (preg_match('/\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z/', $s, $m) === 1) {
            $y = $m[2];
            if ((\strlen($y) > 4 && $y[0] === '0') || ($m[1] === '-' && $y === '0000')) {
                throw new ParseException('non-canonical year: ' . self::quote($s));
            }
            if (\strlen($y) > 9) {
                throw new ParseException('year outside the supported range: ' . self::quote($s));
            }
            try {
                return self::of($m[1] === '-' ? -(int) $y : (int) $y, (int) $m[4], Ns::fracToNs($m[5] ?? ''));
            } catch (ParseException $e) {
                throw $e;
            } catch (EmtException $e) {
                throw new ParseException($e->getMessage() . ': ' . self::quote($s), 0, $e);
            }
        }
        if (preg_match('/\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z/', $s, $m) === 1) {
            $n = $m[2];
            $f = $m[3] ?? '';
            if (\strlen($n) > 1 && $n[0] === '0') {
                throw new ParseException('non-canonical day count: ' . self::quote($s));
            }
            if (\strlen($n) > 12) {
                throw new ParseException('day count outside the supported range: ' . self::quote($s));
            }
            $day = (int) $n;
            if ($m[1] !== '-') {
                $ns = Ns::fracToNs($f);
            } else {
                if ($day === 0 && trim($f, '0') === '') {
                    throw new ParseException('negative zero: ' . self::quote($s));
                }
                // -(n days) - c ns, c chosen by the earliest-instant rule on the negative side
                $c = Ns::negFracToNs($f);
                $day = -$day;
                $ns = 0;
                if ($c > 0) {
                    --$day;
                    $ns = Calendar::NS_PER_DAY - $c;
                }
            }
            try {
                return new self($day - Calendar::MJD_UNIX_EPOCH, $ns);
            } catch (EmtException $e) {
                throw new ParseException($e->getMessage() . ': ' . self::quote($s), 0, $e);
            }
        }
        throw new ParseException('not an Earth Metric Time string: ' . self::quote($s));
    }

    /** Like parse(), and also accepts the URL spelling "2026%40346.534". */
    public static function parseUrl(string $s): self
    {
        $p = strpos($s, '%40');
        return self::parse($p === false ? $s : substr($s, 0, $p) . '@' . substr($s, $p + 3));
    }

    /** parse() that returns null instead of throwing. */
    public static function tryParse(string $s): ?self
    {
        try {
            return self::parse($s);
        } catch (ParseException) {
            return null;
        }
    }

    /**
     * Parses a time alone ("534emt", "534.12emt", "534 EMT") to the nanosecond of the day.
     * A time alone is not an instant, so this returns an int, not an Emt.
     *
     * @throws ParseException
     */
    public static function parseTime(string $s): int
    {
        if (preg_match('/\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z/', $s, $m) !== 1) {
            throw new ParseException('not an Earth Metric Time time of day: ' . self::quote($s));
        }
        return Ns::fracToNs($m[1] . ($m[2] ?? ''));
    }

    /**
     * True if the string is a stamp such as "2026@346.534". Use it to keep stamps away from
     * e-mail/host/mention detectors (SPEC section 4): a stamp has the shape of an address.
     */
    public static function isStamp(string $s): bool
    {
        return preg_match('/\A-?[0-9]{4,}@[0-9]{3}(?:\.[0-9]{1,18})?\z/', $s) === 1 && self::tryParse($s) !== null;
    }

    private static function quote(string $s): string
    {
        return '"' . addcslashes(substr($s, 0, 64), "\0..\37\"\\\177..\377") . '"';
    }

    // ------------------------------------------------------------------ arithmetic

    public function plusDays(int $days): self
    {
        return new self($this->unixDay + $days, $this->nsOfDay);
    }

    public function plusWeeks(int $weeks): self
    {
        return new self($this->unixDay + 7 * $weeks, $this->nsOfDay);
    }

    public function plusNanos(int $nanos): self
    {
        $ns = $this->nsOfDay + Calendar::floorMod($nanos, Calendar::NS_PER_DAY);
        return new self(
            $this->unixDay + Calendar::floorDiv($nanos, Calendar::NS_PER_DAY) + intdiv($ns, Calendar::NS_PER_DAY),
            $ns % Calendar::NS_PER_DAY
        );
    }

    /** Adds whole millidays (1 milliday = 86.4 s). */
    public function plusMillidays(int $millidays): self
    {
        return $this->plus(Duration::ofMillidays($millidays));
    }

    public function plus(Duration $d): self
    {
        $ns = $this->nsOfDay + $d->nsOfDay();
        return new self($this->unixDay + $d->days() + intdiv($ns, Calendar::NS_PER_DAY), $ns % Calendar::NS_PER_DAY);
    }

    public function minus(Duration $d): self
    {
        return $this->plus($d->negated());
    }

    /**
     * The same day number $years week-years on. A leap-week day (364-370) that lands in a short
     * year clamps to day 363 by default; YearOverflow::Reject throws instead.
     */
    public function plusYears(int $years, YearOverflow $overflow = YearOverflow::Clamp): self
    {
        [$y, $d] = Calendar::plusYears($this->weekYear, $this->day, $years, $overflow);
        return self::of($y, $d, $this->nsOfDay);
    }

    /** The duration from this instant to $other (negative if $other is earlier). */
    public function until(self $other): Duration
    {
        return Duration::ofDaysAndNanos($other->unixDay - $this->unixDay, $other->nsOfDay - $this->nsOfDay);
    }

    /** 00:00 UTC of the same day ("000emt"). */
    public function startOfDay(): self
    {
        return new self($this->unixDay, 0);
    }

    /** The same day at another time of day. */
    public function withNsOfDay(int $nsOfDay): self
    {
        return new self($this->unixDay, $nsOfDay);
    }

    /** Truncated to a number of day-fraction digits: the start of the interval format($precision) names. */
    public function truncatedTo(int $precision): self
    {
        Ns::checkPrecision($precision);
        return new self($this->unixDay, Ns::fracToNs(Ns::fracDigits($this->nsOfDay, $precision)));
    }

    public function compareTo(self $other): int
    {
        return [$this->unixDay, $this->nsOfDay] <=> [$other->unixDay, $other->nsOfDay];
    }

    public function equals(self $other): bool
    {
        return $this->unixDay === $other->unixDay && $this->nsOfDay === $other->nsOfDay;
    }

    public function isBefore(self $other): bool
    {
        return $this->compareTo($other) < 0;
    }

    public function isAfter(self $other): bool
    {
        return $this->compareTo($other) > 0;
    }

    // ------------------------------------------------------------------ adapters

    /**
     * As a DateTimeImmutable in UTC, truncated (floored) to the microsecond.
     * Read Gregorian fields from the result; never copy weekYear() into a Gregorian year.
     */
    public function toDateTimeImmutable(): \DateTimeImmutable
    {
        // 'U u' rather than new DateTimeImmutable('@...')->setTime(): on PHP 8.1 the '@' constructor
        // is a day off in February of year 0, and createFromFormat is correct on every version tested.
        $micros = intdiv($this->nsOfDay % 1_000_000_000, 1_000);
        $dt = \DateTimeImmutable::createFromFormat('U u', sprintf('%d %06d', $this->unixSeconds(), $micros));
        if ($dt === false) {
            throw new EmtException('this instant is outside the range of DateTimeImmutable');
        }
        return $dt->setTimezone(new \DateTimeZone('UTC'));
    }

    /** As a mutable DateTime in UTC, floored to the microsecond. */
    public function toDateTime(): \DateTime
    {
        return \DateTime::createFromImmutable($this->toDateTimeImmutable());
    }
}
