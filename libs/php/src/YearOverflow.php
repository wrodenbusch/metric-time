<?php

declare(strict_types=1);

namespace EarthMetricTime;

/** What plusYears() does when a leap-week day (364-370) lands in a short week-year. */
enum YearOverflow
{
    /** Clamp to day 363, the last day of the short year (the default). */
    case Clamp;
    /** Throw an EmtException. */
    case Reject;
}
