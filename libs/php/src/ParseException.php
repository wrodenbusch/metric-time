<?php

declare(strict_types=1);

namespace EarthMetricTime;

/** A string that is not a valid Earth Metric Time written form (parsing is strict, SPEC section 3). */
class ParseException extends EmtException
{
}
