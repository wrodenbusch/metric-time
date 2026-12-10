<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Calendar;
use EarthMetricTime\Duration;
use EarthMetricTime\Emt;
use EarthMetricTime\EmtException;
use EarthMetricTime\Internal\Ns;
use EarthMetricTime\ParseException;
use EarthMetricTime\YearOverflow;
use PHPUnit\Framework\TestCase;

final class CoreTest extends TestCase
{
    public function testFloorDivisionIsNotTruncation(): void
    {
        self::assertSame(-4, Calendar::floorDiv(-7, 2));
        self::assertSame(1, Calendar::floorMod(-7, 2));
        self::assertSame(-1, Calendar::floorDiv(-1, 86_400));
        self::assertSame(86_399, Calendar::floorMod(-1, 86_400));
        self::assertSame(3, Calendar::floorDiv(7, 2));
        self::assertSame(0, Calendar::floorMod(-14, 7));
        self::assertSame(-2, Calendar::floorDiv(-14, 7));
        for ($a = -50; $a <= 50; ++$a) {
            foreach ([1, 2, 7, 13] as $b) {
                $q = Calendar::floorDiv($a, $b);
                $r = Calendar::floorMod($a, $b);
                self::assertSame($a, $q * $b + $r);
                self::assertTrue($r >= 0 && $r < $b);
            }
        }
    }

    public function testTheExampleFromTheSpec(): void
    {
        $e = Emt::parse('2026@346.534');
        self::assertSame(2026, $e->weekYear());
        self::assertSame(346, $e->day());
        self::assertSame(534, $e->milliday());
        self::assertSame('2026-12-10', $e->toDateTimeImmutable()->format('Y-m-d'));
        self::assertSame('534emt', $e->formatTime());
        self::assertSame('2026@346.534', $e->format(3));
        // 1 January 2027 is still week-year 2026
        self::assertSame('2026@368', Emt::fromDateTime(new \DateTimeImmutable('2027-01-01T00:00:00Z'))->formatDate());
    }

    public function testNoBareYearAccessorExists(): void
    {
        $names = array_map('strtolower', array_merge(get_class_methods(Emt::class), get_class_methods(Calendar::class)));
        foreach (['year', 'getyear'] as $forbidden) {
            self::assertNotContains($forbidden, $names);
        }
        self::assertFalse(property_exists(Emt::class, 'year'));
    }

    public function testNegativeInstantsAndEpoch(): void
    {
        self::assertSame('1970@003.00000', Emt::fromUnixNs(0)->format());
        $e = Emt::fromUnixNs(-1);
        self::assertSame(-1, $e->unixDay());
        self::assertSame(Calendar::NS_PER_DAY - 1, $e->nsOfDay());
        self::assertSame('1970@002.99999', $e->format());
        self::assertSame('-1', $e->unixNs());
        self::assertSame(-1, $e->unixNsInt());
        self::assertSame(-1, $e->unixSeconds());
        self::assertSame(-1, $e->unixMillis());
        self::assertSame(-1, $e->unixMicros());
        // beyond 64 bits these threw a PHP TypeError; they throw the library's own exception
        foreach ([Emt::fromUnixDay(106_751_991_168), Emt::fromUnixDay(-106_751_991_169)] as $far) {
            self::assertTrue(self::throwsEmt(fn () => $far->unixMillis()), 'unixMillis beyond 64 bits');
        }
        foreach ([Emt::fromUnixDay(106_751_992), Emt::fromUnixDay(-106_751_993)] as $far) {
            self::assertTrue(self::throwsEmt(fn () => $far->unixMicros()), 'unixMicros beyond 64 bits');
        }
        self::assertSame(PHP_INT_MIN, Emt::fromUnixMillis(PHP_INT_MIN)->unixMillis());
        self::assertSame(PHP_INT_MAX, Emt::fromUnixMillis(PHP_INT_MAX)->unixMillis());
        self::assertSame(PHP_INT_MIN, Emt::fromUnixMicros(PHP_INT_MIN)->unixMicros());
        self::assertSame(PHP_INT_MAX, Emt::fromUnixMicros(PHP_INT_MAX)->unixMicros());
        self::assertTrue(Emt::fromUnixSeconds(-1, 999_999_999)->equals($e));
        self::assertSame('-1000000', Emt::fromUnixMillis(-1)->unixNs());
        self::assertSame('-1000', Emt::fromUnixMicros(-1)->unixNs());
        self::assertSame('1500000000', Emt::fromUnixSeconds(1, 500_000_000)->unixNs());
    }

    public function testInt64Edges(): void
    {
        foreach ([(string) PHP_INT_MAX, (string) PHP_INT_MIN] as $s) {
            $e = Emt::fromUnixNs($s);
            self::assertTrue($e->fitsUnixNsInt());
            self::assertSame($s, (string) $e->unixNsInt());
            self::assertSame($s, $e->unixNs());
            self::assertTrue($e->equals(Emt::fromUnixNs((int) $s)));
        }
        $over = Emt::fromUnixNs('9223372036854775808');
        self::assertFalse($over->fitsUnixNsInt());
        self::assertSame('9223372036854775808', $over->unixNs());
        self::assertTrue($over->equals(Emt::fromUnixNs(PHP_INT_MAX)->plusNanos(1)));
        $under = Emt::fromUnixNs('-9223372036854775809');
        self::assertFalse($under->fitsUnixNsInt());
        self::assertSame('-9223372036854775809', $under->unixNs());
        self::assertTrue($under->equals(Emt::fromUnixNs(PHP_INT_MIN)->plusNanos(-1)));
    }

    public function testNsStringRoundTripNearDayBoundaries(): void
    {
        foreach (['0', '-1', '1', '86399999999999', '86400000000000', '-86400000000000', '-86400000000001',
                  '100000000000', '99999999999', '-100000000000', '564532481841027295811', '-219331669874692564364'] as $s) {
            [$d, $r] = Ns::split($s);
            self::assertIsInt($d);
            self::assertIsInt($r);
            self::assertTrue($r >= 0 && $r < Calendar::NS_PER_DAY);
            self::assertSame($s, Ns::join($d, $r));
        }
        self::assertSame('0', Emt::fromUnixNs('-0')->unixNs());
        self::assertSame('7', Emt::fromUnixNs('007')->unixNs());
    }

    public function testBadNsInputs(): void
    {
        foreach (['', ' 1', '1 ', '+1', '1.0', '1e3', "1\n", '0x10', '--1', '9' . str_repeat('0', 40)] as $s) {
            try {
                Emt::fromUnixNs($s);
                self::fail('accepted ' . json_encode($s));
            } catch (EmtException) {
                self::assertTrue(true);
            }
        }
    }

    public function testEveryPrecisionTruncatesAndStaysInteger(): void
    {
        $last = Emt::of(2026, 346, Calendar::NS_PER_DAY - 1);
        for ($p = 1; $p <= 18; ++$p) {
            $nines = str_repeat('9', min($p, 13));
            self::assertStringStartsWith('2026@346.' . $nines, $last->format($p));
            self::assertSame(9 + $p, \strlen($last->format($p)));
            self::assertSame('2026@346.' . str_repeat('0', $p), $last->plusNanos(1)->plusDays(-1)->format($p));
        }
        self::assertSame('2026@346.999999999999988425', $last->format(18));
        self::assertSame('999.999999999988425emt', $last->formatTime(18));
        self::assertSame('.999999999999988425', $last->formatClock(18));
        self::assertSame('mjd61384.999999999999988425', $last->formatMjd(18));
    }

    public function testNegativeMjdTruncatesTowardMinusInfinity(): void
    {
        $e = Emt::parse('mjd-0.75');
        self::assertSame('mjd-0.750', $e->formatMjd(3));
        self::assertSame('mjd-1', $e->formatMjd(0));
        self::assertSame(-1, $e->mjdDay());
        self::assertSame('1858-11-16T06:00:00', $e->toDateTimeImmutable()->format('Y-m-d\TH:i:s'));
        // one nanosecond after mjd -1: -0.99999999999998842..., floors away from zero
        $x = Emt::fromMjdDay(-1, 1);
        self::assertSame('mjd-1.00000', $x->formatMjd(5));
        self::assertSame('mjd-0.999999999999988426', $x->formatMjd(18));
        // 10^-18 day is finer than a nanosecond. Parsing returns the earliest nanosecond inside the
        // written interval, so the 18-digit reading comes back exactly ...
        self::assertTrue(Emt::parse('mjd-0.999999999999988426')->equals($x));
        // ... and an interval holding no whole nanosecond gives the floor of its start
        self::assertTrue(Emt::parse('mjd-0.999999999999988425')->equals($x));
        self::assertTrue(Emt::parse('2026@346.000000000000000001')->equals(Emt::parse('2026@346')));
        self::assertSame(87, Emt::parseTime('000.000000001emt'));         // [86.4, 172.8) ns: earliest is 87
        self::assertSame(86400, Emt::parseTime('000.000001emt'));         // a whole nanosecond start is itself
        self::assertSame(0, Emt::parseTime('000.000000000000001emt'));    // holds none: floor
        self::assertTrue(Emt::parse('mjd-1.00000')->equals(Emt::fromMjdDay(-1)));
        self::assertTrue(Emt::parse('mjd-0.000000000000000001')->equals(Emt::fromMjdDay(0)->plusNanos(-1)));
    }

    public function testPrecisionLimits(): void
    {
        $e = Emt::fromUnixNs(0);
        foreach ([
            fn () => $e->format(-1), fn () => $e->format(19), fn () => $e->formatTime(2), fn () => $e->formatClock(0),
            fn () => $e->formatMjd(19), fn () => $e->formatShort(-1), fn () => Duration::ofDays(1)->format('d', 19),
            fn () => Duration::ofDays(1)->format('h'), fn () => Emt::of(2025, 364), fn () => Emt::of(2026, -1),
            fn () => Emt::of(2026, 0, Calendar::NS_PER_DAY), fn () => Emt::of(2026, 0, -1),
            fn () => Emt::of(1_000_000_000, 0), fn () => Emt::fromUnixDay(PHP_INT_MAX),
            fn () => Emt::of(2026, 370)->plusYears(1, YearOverflow::Reject),
        ] as $i => $f) {
            try {
                $f();
                self::fail("case $i did not throw");
            } catch (EmtException) {
                self::assertTrue(true);
            }
        }
        self::assertSame('2026@346', Emt::of(2026, 346)->format(0));
        self::assertSame('@346', Emt::of(2026, 346)->formatShort(0));
    }

    public function testTheLastWeekYearsInRange(): void
    {
        // Regression: yearLength(999 999 999) asked for yearStart(1 000 000 000), which failed the
        // range check, so nothing worked in the last supported week-year.
        self::assertSame('31556889801504000000000000', Emt::parse('999999999@000')->unixNs());
        self::assertSame('31556889832867200000000000', Emt::parse('999999999@363')->unixNs());
        $last = Emt::parse('999999999@363.99999999999999');
        self::assertSame('31556889832953599999999999', $last->unixNs());
        self::assertSame(999_999_999, $last->weekYear());
        self::assertSame(363, $last->day());
        self::assertFalse($last->isLongYear());
        self::assertSame(364, Calendar::yearLength(999_999_999));
        self::assertTrue(Emt::of(999_999_999, 363, Calendar::NS_PER_DAY - 1)->equals($last));
        self::assertTrue(Emt::fromUnixNs('31556889832953599999999999')->equals($last));
        self::assertSame('999999999@363', Emt::of(999_999_998, 363)->plusYears(1)->format(0));
        self::assertTrue(self::throwsEmt(fn () => Emt::of(999_999_999, 364)));
        self::assertTrue(self::throwsEmt(fn () => Emt::of(999_999_999, 0)->plusYears(1)));
        self::assertTrue(self::throwsEmt(fn () => Calendar::yearLength(1_000_000_000)));
        // and the negative end
        $first = Emt::parse('-999999999@000');
        self::assertSame('-31557014135596800000000000', $first->unixNs());
        self::assertSame(-999_999_999, $first->weekYear());
        self::assertSame(364, Calendar::yearLength(-999_999_999));
        self::assertSame('-31557014104147200000000001', Emt::parse('-999999999@363.99999999999999')->unixNs());
        self::assertSame('-999999999@000', Emt::of(-999_999_998, 0)->plusYears(-1)->format(0));
        self::assertTrue(self::throwsEmt(fn () => Emt::of(-999_999_999, 0)->plusYears(-1)));
    }

    public function testArithmetic(): void
    {
        $e = Emt::parse('2026@346.534');
        self::assertSame('2026@347.534', $e->plusDays(1)->format(3));
        self::assertSame('2026@353.534', $e->plusWeeks(1)->format(3));
        self::assertSame('2026@346.535', $e->plusMillidays(1)->format(3));
        self::assertSame('2026@345.534', $e->plusMillidays(-1000)->format(3));
        self::assertSame('2027@000.000', $e->plusDays(25)->startOfDay()->format(3));
        self::assertSame('2026@346.000', $e->withNsOfDay(0)->format(3));
        self::assertSame('2026@346.53400', $e->truncatedTo(3)->format());
        self::assertSame('2026@346.50000', Emt::parse('2026@346.59999')->truncatedTo(1)->format());
        self::assertTrue($e->plusNanos(PHP_INT_MAX)->plusNanos(PHP_INT_MIN)->plusNanos(1)->equals($e));
        self::assertTrue($e->isBefore($e->plusNanos(1)));
        self::assertTrue($e->isAfter($e->plusNanos(-1)));
        self::assertSame(0, $e->compareTo(Emt::parse('2026emt346.534')));

        $d = $e->until($e->plusDays(2)->plusNanos(-1));
        self::assertSame('172799999999999', $d->toNanos());
        self::assertSame('1.999d', $d->format());
        $back = $e->plusDays(2)->until($e);
        self::assertTrue($back->isNegative());
        self::assertSame('-2.000d', $back->format());
        self::assertSame('-172800000000000', $back->toNanos());
        self::assertTrue($e->plus($d)->minus($d)->equals($e));

        // a span no 64-bit nanosecond count can hold
        $far = Emt::of(-5000, 0)->until(Emt::of(20000, 0));
        self::assertSame((string) ((Calendar::yearStart(20000) - Calendar::yearStart(-5000)) * 864) . '00000000000', $far->toNanos());
        self::assertTrue(Emt::of(-5000, 0)->plus($far)->equals(Emt::of(20000, 0)));
    }

    public function testDurationUnits(): void
    {
        self::assertSame('0.0625d', Duration::ofSeconds(5400)->format('d', 4));
        self::assertSame('62.5md', Duration::ofSeconds(5400)->format('md', 1));
        self::assertSame('62500ud', Duration::ofSeconds(5400)->format('ud', 0));
        self::assertSame('10ud', Duration::ofMicrodays(10)->format('ud', 0));
        self::assertSame('864000000', Duration::ofMicrodays(10)->toNanos());
        self::assertSame('1.000d', Duration::ofMillidays(1000)->format());
        self::assertSame('-0.001d', Duration::ofMillidays(-1)->format());
        self::assertSame('-86400000000', Duration::ofMillidays(-1)->toNanos());
        self::assertSame('-0.000001d', Duration::ofMicrodays(-1)->format('d', 6));
        self::assertSame('0.000d', Duration::ofNanos(-1)->format(), 'no negative zero');
        self::assertSame('0.000000000000011574d', Duration::ofNanos(1)->format('d', 18));
        self::assertSame('1428898.020976215277777777ud', Duration::ofNanos(123456789012345)->format('ud', 18));
        self::assertTrue(Duration::ofDays(1)->minus(Duration::ofMillidays(250))->equals(Duration::ofMillidays(750)));
        self::assertTrue(Duration::ofNanos(-5)->abs()->equals(Duration::ofNanos(5)));
        self::assertTrue(Duration::ofNanos(0)->isZero());
        self::assertSame(1, Duration::ofNanos(1)->compareTo(Duration::ofNanos(-1)));
        self::assertTrue(
            Duration::fromDateTimes(new \DateTimeImmutable('2026-12-10T00:00:00Z'), new \DateTimeImmutable('2026-12-10T12:00:00+00:00'))
                ->equals(Duration::ofMillidays(500))
        );
    }

    public function testIsStamp(): void
    {
        foreach (['2026@346.534', '2026@046.534', '2026@100.5', '2026@346', '-0044@100.25', '10000@000.1'] as $s) {
            self::assertTrue(Emt::isStamp($s), $s);
        }
        foreach (['user@example.com', '2026emt346', 'mjd61384', '2025@364', '2026@346.534 ', '@346.534'] as $s) {
            self::assertFalse(Emt::isStamp($s), $s);
        }
    }

    public function testNowReadsTheClockWithoutFloats(): void
    {
        $before = time();
        $now = Emt::now();
        $after = time();
        self::assertTrue($now->unixSeconds() >= $before && $now->unixSeconds() <= $after);
        self::assertSame(0, $now->nsOfDay() % 1000, 'microsecond resolution');
    }

    public function testParseDuration(): void
    {
        self::assertSame('5400000000000', Duration::parseNanos('0.0625d'));
        self::assertSame(5_400_000_000_000, Duration::parseNanosInt('62.5md'));
        self::assertSame('864000000', Duration::parseNanos("10\u{b5}d"));
        self::assertSame('62500ud', Duration::parse("62500\u{b5}d")->format('ud', 0));
        // draft 5: the smallest magnitude inside the written interval ([1.728, 2.592) ns here), then the sign
        self::assertSame('-2', Duration::parseNanos('-0.00000000000002d'));
        self::assertSame('2', Duration::parseNanos('0.00000000000002d'));
        self::assertSame('1', Duration::parseNanos('0.00000000000001d'));
        // an interval holding no whole nanosecond gives its start truncated toward zero
        self::assertSame('1', Duration::parseNanos('0.000000000000020000d'));
        // the interval is half-open: [day - 0.864 ns, day) holds no whole nanosecond
        self::assertSame('86399999999999', Duration::parseNanos('0.99999999999999d'));
        self::assertSame('86399999999999', Duration::parseNanos('0.999999999999999999d'));
        self::assertSame('0', Duration::parseNanos('-0.000000000000000001d'));
        self::assertFalse(Duration::parse('-0d')->isNegative());
        // the widest fraction: 18 written digits after a microday shift of 6
        self::assertSame('86399999', Duration::parseNanos('0.999999999999999999ud'));
        self::assertSame('86399999999', Duration::parseNanos('999.999999999999999999ud'));
        self::assertSame('86399999999999', Duration::parseNanos('999999.999999999999999999ud'));
        self::assertSame('86400000000000', Duration::parseNanos('1000000ud'));
        self::assertSame('86313600000000', Duration::parseNanos('999md'));
        // format and parse agree on whole units
        foreach (['0.062d', '62.5md', '62500ud', '-1.500d', '1428.8md'] as $w) {
            $d = Duration::parse($w);
            $unit = preg_replace('/[^a-z]/', '', $w);
            $p = str_contains($w, '.') ? \strlen($w) - strpos($w, '.') - 1 - \strlen($unit) : 0;
            self::assertSame($w, $d->format($unit, $p), $w);
        }
        self::assertTrue(Emt::parse('2026@346.5')->plus(Duration::parse('62.5md'))->equals(Emt::parse('2026@346.5625')));
        // in the grammar but outside the supported range: ParseException, as Emt::parse() does (review item 10)
        try {
            Duration::parse('9999999999999d');
            self::fail('accepted a 13-digit day count');
        } catch (ParseException $e) {
            self::assertStringContainsString('"9999999999999d"', $e->getMessage());
        }
        self::assertNull(Duration::tryParse('9999999999999d'));
        foreach (["1d\n", '1 d', '1µ', "1\u{3bc}d", '١d', '1.d', '00d', '1.0000000000000000001d', 'd', ''] as $bad) {
            self::assertNull(Duration::tryParse($bad), json_encode($bad));
        }
    }

    private static function throwsEmt(callable $f): bool
    {
        try {
            $f();
        } catch (EmtException $e) {
            return true;
        }
        return false;
    }
}
