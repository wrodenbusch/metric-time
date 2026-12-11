<?php

declare(strict_types=1);

namespace EarthMetricTime;

/**
 * Styles of the English written-out date (SPEC section 3a), shown here for 2026@346:
 *
 *     Day      "2026 day 346"
 *     Quarter  "the 11th Thursday of Q4 2026"        (leap week: "leap Thursday 2026")
 *     Season   "the 11th Thursday of Fall 2026"      (leap week: "leap Thursday 2026"); casual use only
 *     Year     "the 50th Thursday of 2026"
 *     Week     "Thursday of week 50, 2026"
 *     Display  "Thursday · week 50 · Q4"             (leap week: "Thursday · leap week"); display only, never parsed
 *     Moon     "moon 13, day 11, 2026"               (leap week: "leap Thursday 2026"); draft 7, optional
 */
enum WordStyle: string
{
    case Day = 'day';
    case Quarter = 'quarter';
    case Season = 'season';
    case Year = 'year';
    case Week = 'week';
    case Display = 'display';
    case Moon = 'moon';
}
