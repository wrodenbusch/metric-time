<?php

declare(strict_types=1);

namespace EarthMetricTime;

use Carbon\Carbon;
use Carbon\CarbonImmutable;
use Carbon\CarbonInterface;

/**
 * Carbon <-> Emt. Requires nesbot/carbon (2.72+ or 3.x), which this package only suggests.
 *
 * Carbon objects are DateTimeInterface, so Emt::fromDateTime($carbon) already works without this
 * class. Nothing is added to Carbon unless you call registerMacros().
 */
final class CarbonAdapter
{
    private function __construct()
    {
    }

    public static function fromCarbon(CarbonInterface $carbon): Emt
    {
        return Emt::fromDateTime($carbon);
    }

    /** UTC, floored to the microsecond. */
    public static function toCarbonImmutable(Emt $emt): CarbonImmutable
    {
        return CarbonImmutable::instance($emt->toDateTimeImmutable());
    }

    /** UTC, floored to the microsecond. */
    public static function toCarbon(Emt $emt): Carbon
    {
        return Carbon::instance($emt->toDateTimeImmutable());
    }

    /** Emt for Carbon's idea of "now" (honours Carbon::setTestNow()). */
    public static function now(): Emt
    {
        return Emt::fromDateTime(CarbonImmutable::now());
    }

    /**
     * Opt-in: adds ->toEmt() and ->emtStamp($precision = 5) to Carbon and CarbonImmutable.
     * Deliberately no emtYear macro: the week-year is not a Gregorian year.
     */
    public static function registerMacros(): void
    {
        foreach ([Carbon::class, CarbonImmutable::class] as $class) {
            $class::macro('toEmt', function (): Emt {
                /** @var CarbonInterface $this */
                return Emt::fromDateTime($this);
            });
            $class::macro('emtStamp', function (int $precision = 5): string {
                /** @var CarbonInterface $this */
                return Emt::fromDateTime($this)->format($precision);
            });
        }
    }
}
