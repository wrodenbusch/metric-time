<?php

declare(strict_types=1);

namespace EarthMetricTime;

/** Any invalid argument to this library: a day that does not exist, an out-of-range value, a bad precision. */
class EmtException extends \InvalidArgumentException
{
}
