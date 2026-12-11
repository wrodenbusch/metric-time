<?php

declare(strict_types=1);

namespace EarthMetricTime;

/**
 * Styles of a duration in words (SPEC section 3b):
 *
 *     Short   the everyday form: "1 day", "2 days", "2 deci", "2 centi", "2 milli", "2 micro"
 *             (deci, centi, milli and micro have no plural)
 *     Formal  "2 days", "2 decidays", "2 centidays", "2 millidays", "2 microdays"
 *
 * In both, the singular is used only when the written number is exactly 1 or -1.
 */
enum DurationWordStyle: string
{
    case Short = 'short';
    case Formal = 'formal';
}
