<?php

declare(strict_types=1);

namespace EarthMetricTime;

use EarthMetricTime\Internal\Ns;
use EarthMetricTime\Internal\Text;

/**
 * A length of time in decimal days: "0.0625d", "2cd" (centidays), "62.5md" (millidays), "62500ud"
 * (microdays); also "dd" (decidays). The unit sizes are the constants DAY ... MICRODAY.
 *
 * Immutable, exact to the nanosecond, any magnitude the library's instants can span. There is no
 * year-length unit (week-years have two lengths); use Emt::plusYears().
 */
final class Duration implements \Stringable, \JsonSerializable
{
    /** The named units of SPEC section 3b, in nanoseconds. */
    public const DAY = 86_400_000_000_000;      // d
    public const DECIDAY = 8_640_000_000_000;   // dd: 2 h 24 min
    public const CENTIDAY = 864_000_000_000;    // cd: 14 min 24 s
    public const MILLIDAY = 86_400_000_000;     // md: 86.4 s
    public const MICRODAY = 86_400_000;         // ud (or µd): 0.0864 s

    /** Unit symbol => nanoseconds, largest first. */
    public const UNITS = ['d' => self::DAY, 'dd' => self::DECIDAY, 'cd' => self::CENTIDAY, 'md' => self::MILLIDAY, 'ud' => self::MICRODAY];

    /** Unit symbol => decimal places from days. */
    private const SHIFT = ['d' => 0, 'dd' => 1, 'cd' => 2, 'md' => 3, 'ud' => 6, 'µd' => 6];

    private const WORDS_FORMAL = ['d' => ['day', 'days'], 'dd' => ['deciday', 'decidays'], 'cd' => ['centiday', 'centidays'],
        'md' => ['milliday', 'millidays'], 'ud' => ['microday', 'microdays']];
    private const WORDS_SHORT = ['d' => ['day', 'days'], 'dd' => ['deci', 'deci'], 'cd' => ['centi', 'centi'],
        'md' => ['milli', 'milli'], 'ud' => ['micro', 'micro']];

    /** Held as floor(ns / day) and ns mod day, like an instant. */
    private function __construct(private readonly int $days, private readonly int $nsOfDay)
    {
        if ($days > 2 * Calendar::MAX_ABS_UNIX_DAY + 1 || $days < -2 * Calendar::MAX_ABS_UNIX_DAY - 1) {
            throw new EmtException('duration outside the supported range');
        }
    }

    /** From nanoseconds: an int, or a decimal string for values beyond 64 bits. */
    public static function ofNanos(int|string $ns): self
    {
        [$d, $r] = Ns::split($ns);
        return new self($d, $r);
    }

    public static function ofDays(int $days): self
    {
        return new self($days, 0);
    }

    public static function ofMillidays(int $millidays): self
    {
        return new self(Calendar::floorDiv($millidays, 1000), Calendar::floorMod($millidays, 1000) * self::MILLIDAY);
    }

    public static function ofMicrodays(int $microdays): self
    {
        return new self(Calendar::floorDiv($microdays, 1_000_000), Calendar::floorMod($microdays, 1_000_000) * self::MICRODAY);
    }

    public static function ofSeconds(int $seconds, int $nanos = 0): self
    {
        if ($nanos < 0 || $nanos > 999_999_999) {
            throw new EmtException('nanos must be 0..999999999');
        }
        return new self(Calendar::floorDiv($seconds, 86_400), Calendar::floorMod($seconds, 86_400) * 1_000_000_000 + $nanos);
    }

    /** Whole days plus a nanosecond offset of either sign with |nanos| < 2 days. */
    public static function ofDaysAndNanos(int $days, int $nanos): self
    {
        return new self(Calendar::addExact($days, Calendar::floorDiv($nanos, Calendar::NS_PER_DAY)), Calendar::floorMod($nanos, Calendar::NS_PER_DAY));
    }

    /** The exact elapsed time between two DateTimeInterface values (through the instant; microsecond resolution). */
    public static function fromDateTimes(\DateTimeInterface $from, \DateTimeInterface $to): self
    {
        return Emt::fromDateTime($from)->until(Emt::fromDateTime($to));
    }

    /**
     * Strict parser for a written duration: "0.0625d", "1dd", "2cd", "62.5md", "10ud", "10µd", "-1.5d".
     *
     * Grammar: -?DIGITS[.DIGITS](d|dd|cd|md|ud|µd). No whitespace, no "+", no leading zeros beyond a
     * single 0, at most 18 fraction digits. A written duration names an interval of magnitudes;
     * the result is the smallest whole-nanosecond magnitude inside it (else the interval's start
     * truncated toward zero), then the sign. So parse($d->format($u, $p))->format($u, $p) is
     * unchanged, and 14 fraction digits of a day carry a nanosecond duration exactly.
     * Exact integer arithmetic; no floats.
     *
     * @throws ParseException when the string is not a duration, or is one outside the supported range
     */
    public static function parse(string $s): self
    {
        // byte-wise match: "\xC2\xB5" is U+00B5 MICRO SIGN in UTF-8; \z rejects a trailing newline
        if (preg_match('/\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|\xC2\xB5d)\z/', $s, $m) !== 1) {
            throw new ParseException('not an Earth Metric Time duration: ' . Text::quote($s));
        }
        [, $sign, $n, $f, $unit] = $m;
        if (\strlen($n) > 1 && $n[0] === '0') {
            throw new ParseException('non-canonical duration (leading zero): ' . Text::quote($s));
        }
        // The value is the digit string n.f with the decimal point moved left by the unit's
        // shift (md = 3, ud = 6): split it into whole days and a fraction of a day.
        $shift = self::SHIFT[$unit];
        $all = str_pad($n, $shift + 1, '0', STR_PAD_LEFT) . $f;
        $fracLen = $shift + \strlen($f);
        $whole = ltrim(substr($all, 0, \strlen($all) - $fracLen), '0');
        $frac = $fracLen > 0 ? substr($all, -$fracLen) : '';
        if (\strlen($whole) > 12) {
            throw new ParseException('duration outside the supported range: ' . Text::quote($s));
        }
        // Draft 5: the same rule as for instants, applied to the magnitude. The whole days are
        // exact; of the fraction take the smallest nanosecond count inside the written interval,
        // else the floor of its start. It can come to exactly one more day.
        $days = $whole === '' ? 0 : (int) $whole;
        $ns = Ns::fracEarliest($frac);
        if ($ns === Calendar::NS_PER_DAY) {
            ++$days;
            $ns = 0;
        }
        try {
            $d = new self($days, $ns);
        } catch (EmtException $e) {
            throw new ParseException($e->getMessage() . ': ' . Text::quote($s), 0, $e);
        }
        return $sign === '-' ? $d->negated() : $d;
    }

    /** As parse(), or null when the string is not a valid duration in range. */
    public static function tryParse(string $s): ?self
    {
        try {
            return self::parse($s);
        } catch (EmtException) {
            return null;
        }
    }

    /**
     * A written duration as signed nanoseconds (see parse() for the rule), as a decimal string
     * (it need not fit in 64 bits: "123456789.123456789d" is 10666666580266666569600).
     */
    public static function parseNanos(string $s): string
    {
        return self::parse($s)->toNanos();
    }

    /** As parseNanos() but an int; throws EmtException beyond the 64-bit range (about 292 years). */
    public static function parseNanosInt(string $s): int
    {
        return self::parse($s)->toNanosInt();
    }

    /**
     * From a DateInterval that has a fixed length: one with no years or months (or one made by
     * DateTime::diff(), whose total day count is used). Days count as exactly 86 400 s, which is
     * what they are between UTC values. Exact to the microsecond, DateInterval's resolution.
     *
     * @throws EmtException for an interval with a month or year part and no total day count
     */
    public static function fromDateInterval(\DateInterval $interval): self
    {
        if ($interval->days !== false) {
            $days = $interval->days;                       // from diff(): the total, months included
        } elseif ($interval->y !== 0 || $interval->m !== 0) {
            throw new EmtException('a DateInterval with months or years has no fixed length');
        } else {
            $days = $interval->d;
        }
        // f is the interval's integer microsecond count divided by 1e6, so rounding recovers it exactly
        $micros = (int) round($interval->f * 1_000_000);
        $seconds = $interval->h * 3600 + $interval->i * 60 + $interval->s;
        $d = self::ofDaysAndNanos($days, $seconds * 1_000_000_000 + $micros * 1000);
        return $interval->invert === 1 ? $d->negated() : $d;
    }

    /**
     * As a DateInterval of days, hours, minutes, seconds and microseconds (never months or
     * years), negative durations with invert = 1. Days are 86 400 s: add the result to UTC
     * values. DateInterval holds whole microseconds, so a duration that is not a whole number
     * of microseconds throws unless $truncate is true, in which case it is truncated toward zero.
     *
     * @throws EmtException when sub-microsecond precision would be lost and $truncate is false
     */
    public function toDateInterval(bool $truncate = false): \DateInterval
    {
        $a = $this->abs();
        if ($a->nsOfDay % 1000 !== 0 && !$truncate) {
            throw new EmtException('duration is not a whole number of microseconds; pass truncate: true to drop the rest');
        }
        $micros = intdiv($a->nsOfDay, 1000);
        $secs = intdiv($micros, 1_000_000);
        $interval = new \DateInterval(sprintf('P%dDT%dH%dM%dS', $a->days, intdiv($secs, 3600), intdiv($secs, 60) % 60, $secs % 60));
        $us = $micros % 1_000_000;
        if ($us !== 0) {
            // The only way in is the float property f, which PHP converts to its integer
            // microsecond field by truncating f * 1e6. Aim at the middle of the microsecond so
            // that no float error can reach either neighbour, then check what was stored.
            $interval->f = ($us + 0.5) / 1_000_000;
            if ((int) round($interval->f * 1_000_000) !== $us) {
                throw new EmtException('this PHP build did not store the microseconds exactly');
            }
        }
        $interval->invert = $this->isNegative() ? 1 : 0;
        return $interval;
    }

    /** floor(duration / 1 day); negative durations floor toward minus infinity. */
    public function days(): int
    {
        return $this->days;
    }

    /** The remainder after days(), 0 <= n < 86.4e12 nanoseconds. */
    public function nsOfDay(): int
    {
        return $this->nsOfDay;
    }

    /** Total nanoseconds as a decimal string (it may not fit in an int). */
    public function toNanos(): string
    {
        return Ns::join($this->days, $this->nsOfDay);
    }

    /** Total nanoseconds as an int; throws EmtException beyond the 64-bit range (about 292 years). */
    public function toNanosInt(): int
    {
        return Ns::toInt($this->days, $this->nsOfDay);
    }

    public function isNegative(): bool
    {
        return $this->days < 0;
    }

    public function isZero(): bool
    {
        return $this->days === 0 && $this->nsOfDay === 0;
    }

    public function negated(): self
    {
        return $this->nsOfDay === 0
            ? new self(-$this->days, 0)
            : new self(-$this->days - 1, Calendar::NS_PER_DAY - $this->nsOfDay);
    }

    public function abs(): self
    {
        return $this->days < 0 ? $this->negated() : $this;
    }

    public function plus(self $other): self
    {
        $ns = $this->nsOfDay + $other->nsOfDay;
        return new self($this->days + $other->days + intdiv($ns, Calendar::NS_PER_DAY), $ns % Calendar::NS_PER_DAY);
    }

    public function minus(self $other): self
    {
        return $this->plus($other->negated());
    }

    public function compareTo(self $other): int
    {
        return [$this->days, $this->nsOfDay] <=> [$other->days, $other->nsOfDay];
    }

    public function equals(self $other): bool
    {
        return $this->days === $other->days && $this->nsOfDay === $other->nsOfDay;
    }

    /**
     * "0.062d", "0.6dd", "6.25cd", "62.5md", "62500ud". $unit is "d", "dd", "cd", "md" or "ud" ("µd" is accepted and written
     * "ud"). Truncated toward zero, never rounded.
     */
    public function format(string $unit = 'd', int $precision = 3): string
    {
        if (!isset(self::SHIFT[$unit])) {
            throw new EmtException('unit must be "d", "dd", "cd", "md" or "ud"');
        }
        Ns::checkPrecision($precision);
        $shift = self::SHIFT[$unit];
        $a = $this->abs();
        $digits = Ns::fracDigits($a->nsOfDay, $shift + $precision);
        $whole = ltrim($a->days . substr($digits, 0, $shift), '0');
        $frac = substr($digits, $shift);
        $nonZero = $whole !== '' || trim($frac, '0') !== '';
        return ($this->days < 0 && $nonZero ? '-' : '')
            . ($whole === '' ? '0' : $whole)
            . ($precision > 0 ? '.' . $frac : '')
            . ($unit === 'µd' ? 'ud' : $unit);
    }

    /**
     * The duration in words (SPEC section 3b): "2 centi" (Short, the everyday form) or "2 centidays"
     * (Formal). The number is exactly format($unit, $precision)'s number (truncated toward zero); the
     * name is singular only when that number is exactly "1" or "-1" ("1.0 days", "0.5 days").
     * $unit 'auto' (the default) picks the largest unit of which the duration holds at least one
     * whole: d, dd, cd, md, else ud. So 30 minutes is "2 centi", 3 hours "1 deci", 36 hours "1 day".
     */
    public function toWords(string $unit = 'auto', DurationWordStyle $style = DurationWordStyle::Short, int $precision = 0): string
    {
        if ($unit === 'auto') {
            $unit = 'ud';
            $a = $this->abs();
            foreach (self::UNITS as $sym => $size) {
                if ($a->compareTo(self::ofNanos($size)) >= 0) {
                    $unit = $sym;
                    break;
                }
            }
        }
        $formatted = $this->format($unit, $precision);    // validates $unit and $precision
        if ($unit === 'µd') {
            $unit = 'ud';
        }
        $num = substr($formatted, 0, -\strlen($unit));
        $names = ($style === DurationWordStyle::Short ? self::WORDS_SHORT : self::WORDS_FORMAL)[$unit];
        return $num . ' ' . (ltrim($num, '-') === '1' ? $names[0] : $names[1]);
    }

    /**
     * Strictly reads a duration in words written by toWords(), either style: "2 centi", "1 deciday",
     * "0.5 days". Lower case, one space; a singular name only with the number exactly 1 or -1, a
     * plural name never with it (the short names have one form). Same earliest-instant rule as parse().
     *
     * @throws ParseException
     */
    public static function parseWords(string $s): self
    {
        static $words = null;
        if ($words === null) {
            $words = [];
            foreach ([self::WORDS_FORMAL, self::WORDS_SHORT] as $table) {
                foreach ($table as $sym => [$one, $many]) {
                    $words[$one] ??= [$sym, 'one'];
                    $words[$many] = [$sym, $one === $many ? 'any' : 'many'];
                }
            }
        }
        if (preg_match('/\A(-?[0-9]+(?:\.[0-9]{1,18})?) ([a-z]+)\z/', $s, $m) !== 1 || !isset($words[$m[2]])) {
            throw new ParseException('not an Earth Metric Time duration in words: ' . Text::quote($s));
        }
        [$sym, $number] = $words[$m[2]];
        $isOne = ltrim($m[1], '-') === '1';
        if ($number === 'one' && !$isOne) {
            throw new ParseException('a singular unit name needs the number 1: ' . Text::quote($s));
        }
        if ($number === 'many' && $isOne) {
            throw new ParseException('a plural unit name with the number 1: ' . Text::quote($s));
        }
        try {
            return self::parse($m[1] . $sym);
        } catch (ParseException $e) {
            throw new ParseException('not an Earth Metric Time duration in words: ' . Text::quote($s), 0, $e);
        }
    }

    /** parseWords() that returns null instead of throwing. */
    public static function tryParseWords(string $s): ?self
    {
        try {
            return self::parseWords($s);
        } catch (ParseException) {
            return null;
        }
    }

    /** json_encode() writes decimal days to 14 digits, "0.06250000000000d": lossless (parse() reads it back exactly). */
    public function jsonSerialize(): string
    {
        return $this->format('d', 14);
    }

    /** @return array{days: int, nsOfDay: int} */
    public function __serialize(): array
    {
        return ['days' => $this->days, 'nsOfDay' => $this->nsOfDay];
    }

    /** Re-validates the payload, so unserialize() cannot build a duration the constructor would refuse. */
    public function __unserialize(array $data): void
    {
        $d = $data['days'] ?? null;
        $ns = $data['nsOfDay'] ?? null;
        if (!\is_int($d) || !\is_int($ns) || $ns < 0 || $ns >= Calendar::NS_PER_DAY) {
            throw new EmtException('invalid serialised Duration');
        }
        $this->__construct($d, $ns);
    }

    /** Decimal days with 3 decimals, e.g. "0.062d". */
    public function __toString(): string
    {
        return $this->format();
    }
}
