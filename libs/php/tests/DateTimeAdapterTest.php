<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Emt;
use PHPUnit\Framework\TestCase;

/**
 * DateTimeImmutable/DateTime adapters, over every vectors row.
 *
 * DateTime has microsecond resolution: Emt -> DateTime floors to the microsecond. PHP's own ISO
 * week fields ("o", "W", "N") are an independent implementation of the same calendar, so they are
 * compared with ours wherever PHP formats them in the same notation.
 */
final class DateTimeAdapterTest extends TestCase
{
    public function testEveryVectorRowThroughDateTimeImmutable(): void
    {
        $rows = 0;
        $wholeMicro = 0;
        $isoChecked = 0;
        foreach (VectorsTest::vectors()['instants'] as $r) {
            $e = Emt::fromUnixNs($r['unix_ns']);
            $m = 'unix_ns ' . $r['unix_ns'];
            $dt = $e->toDateTimeImmutable();
            self::assertSame('UTC', $dt->getTimezone()->getName(), $m);

            // DateTime agrees on the instant, floored to the microsecond
            self::assertSame($e->unixSeconds(), $dt->getTimestamp(), $m);
            self::assertSame(intdiv($e->nsOfDay() % 1_000_000_000, 1000), (int) $dt->format('u'), $m);
            $secOfDay = intdiv($e->nsOfDay(), 1_000_000_000);
            self::assertSame(sprintf('%02d:%02d:%02d', intdiv($secOfDay, 3600), intdiv($secOfDay, 60) % 60, $secOfDay % 60), $dt->format('H:i:s'), $m);

            // and back: equal to the original floored to the microsecond
            $back = Emt::fromDateTime($dt);
            $floored = $e->withNsOfDay($e->nsOfDay() - $e->nsOfDay() % 1000);
            self::assertTrue($back->equals($floored), $m);
            self::assertTrue($back->compareTo($e) <= 0, $m);
            if ((int) $r['ns_of_day'] % 1000 === 0) {
                ++$wholeMicro;
                self::assertSame($r['unix_ns'], $back->unixNs(), $m);
                self::assertSame($r['stamp9'], $back->format(9), $m);
            }

            // the mutable class and a non-UTC zone give the same instant
            self::assertTrue(Emt::fromDateTime($e->toDateTime())->equals($floored), $m);
            if ($rows % 50 === 0) {
                $tokyo = $dt->setTimezone(new \DateTimeZone('Asia/Tokyo'));
                self::assertTrue(Emt::fromDateTime($tokyo)->equals($floored), $m);
                $ny = \DateTime::createFromImmutable($dt)->setTimezone(new \DateTimeZone('America/New_York'));
                self::assertTrue(Emt::fromDateTime($ny)->equals($floored), $m);
            }

            // PHP's independent ISO 8601 week-date fields
            if ($r['week_year'] >= 1 && $r['week_year'] <= 9999) {
                ++$isoChecked;
                self::assertSame($r['week_year'], (int) $dt->format('o'), $m);
                self::assertSame($r['week'] + 1, (int) $dt->format('W'), $m);
                self::assertSame($r['weekday'] + 1, (int) $dt->format('N'), $m);
            }
            ++$rows;
        }
        self::assertSame(6576, $rows, 'no row is outside DateTimeImmutable\'s range on 64-bit PHP');
        self::assertSame(self::EXPECTED_WHOLE_MICRO, $wholeMicro, 'rows that are whole microseconds round-trip exactly');
        self::assertSame(self::EXPECTED_ISO, $isoChecked, 'rows cross-checked against PHP\'s o/W/N');
    }

    private const EXPECTED_WHOLE_MICRO = 2769;
    private const EXPECTED_ISO = 6214;

    public function testTimeZoneOfTheInputIsIrrelevant(): void
    {
        $a = Emt::fromDateTime(new \DateTimeImmutable('2026-12-10T12:48:57.600000+00:00'));
        $b = Emt::fromDateTime(new \DateTimeImmutable('2026-12-10T21:48:57.600000+09:00'));
        $c = Emt::fromDateTime(new \DateTime('2026-12-10T06:48:57.600000', new \DateTimeZone('America/Chicago')));
        self::assertSame('2026@346.53400', $a->format());
        self::assertTrue($a->equals($b));
        self::assertTrue($a->equals($c));
    }

    public function testMicrosecondsBeforeTheEpochFloor(): void
    {
        $dt = new \DateTimeImmutable('1969-12-31T23:59:59.999999Z');
        $e = Emt::fromDateTime($dt);
        self::assertSame('-1000', $e->unixNs());
        self::assertSame('1969-12-31T23:59:59.999999', $e->toDateTimeImmutable()->format('Y-m-d\TH:i:s.u'));
        // -1 ns floors to the microsecond below, never rounds up to the epoch
        self::assertSame('1969-12-31T23:59:59.999999', Emt::fromUnixNs(-1)->toDateTimeImmutable()->format('Y-m-d\TH:i:s.u'));
        self::assertSame('1970-01-01T00:00:00.000000', Emt::fromUnixNs(999)->toDateTimeImmutable()->format('Y-m-d\TH:i:s.u'));
    }

    public function testWeekYearIsNotTheGregorianYear(): void
    {
        $e = Emt::fromDateTime(new \DateTimeImmutable('2027-01-01T00:00:00Z'));
        self::assertSame(2026, $e->weekYear());
        self::assertSame(368, $e->day());
        self::assertSame('2027', $e->toDateTimeImmutable()->format('Y'));
        self::assertSame('2026', $e->toDateTimeImmutable()->format('o'));
    }
}
