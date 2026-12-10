<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use Carbon\Carbon;
use Carbon\CarbonImmutable;
use EarthMetricTime\CarbonAdapter;
use EarthMetricTime\Emt;
use PHPUnit\Framework\TestCase;

final class CarbonAdapterTest extends TestCase
{
    protected function tearDown(): void
    {
        Carbon::setTestNow();
        CarbonImmutable::setTestNow();
    }

    public function testEveryVectorRowThroughCarbon(): void
    {
        $rows = 0;
        foreach (VectorsTest::vectors()['instants'] as $r) {
            $e = Emt::fromUnixNs($r['unix_ns']);
            $floored = $e->withNsOfDay($e->nsOfDay() - $e->nsOfDay() % 1000);
            $ci = CarbonAdapter::toCarbonImmutable($e);
            self::assertInstanceOf(CarbonImmutable::class, $ci);
            self::assertTrue(CarbonAdapter::fromCarbon($ci)->equals($floored), $r['unix_ns']);
            self::assertTrue(Emt::fromDateTime($ci)->equals($floored), $r['unix_ns']);
            $c = CarbonAdapter::toCarbon($e);
            self::assertInstanceOf(Carbon::class, $c);
            self::assertTrue(CarbonAdapter::fromCarbon($c)->equals($floored), $r['unix_ns']);
            ++$rows;
        }
        self::assertSame(6576, $rows);
    }

    public function testCarbonInAnotherZone(): void
    {
        $c = Carbon::parse('2026-12-10 21:48:57.6', 'Asia/Tokyo');
        self::assertSame('2026@346.534', CarbonAdapter::fromCarbon($c)->format(3));
    }

    public function testNowHonoursCarbonTestNow(): void
    {
        CarbonImmutable::setTestNow(CarbonImmutable::parse('2027-01-01T00:00:00Z'));
        Carbon::setTestNow(Carbon::parse('2027-01-01T00:00:00Z'));
        self::assertSame('2026@368.00000', CarbonAdapter::now()->format());
    }

    public function testMacrosAreOptIn(): void
    {
        self::assertFalse(Carbon::hasMacro('toEmt'), 'nothing is added to Carbon until registerMacros()');
        self::assertFalse(CarbonImmutable::hasMacro('toEmt'));
        CarbonAdapter::registerMacros();
        self::assertTrue(Carbon::hasMacro('toEmt'));
        $c = Carbon::parse('2026-12-10T12:48:57.6Z');
        self::assertInstanceOf(Emt::class, $c->toEmt());
        self::assertSame('2026@346.53400', $c->emtStamp());
        self::assertSame('2026@346.534', CarbonImmutable::parse('2026-12-10T12:48:57.6Z')->emtStamp(3));
        self::assertSame('2026@346.534', CarbonImmutable::parse('2026-12-10T12:48:57.6Z')->toEmt()->format(3));
        self::assertFalse(Carbon::hasMacro('emtYear'));
    }
}
