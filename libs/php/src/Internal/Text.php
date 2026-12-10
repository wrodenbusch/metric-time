<?php

declare(strict_types=1);

namespace EarthMetricTime\Internal;

/**
 * Error-message helpers shared by the parsers.
 *
 * @internal
 */
final class Text
{
    private function __construct()
    {
    }

    /** The input, quoted, cut to 64 bytes, with control and non-ASCII bytes escaped. */
    public static function quote(string $s): string
    {
        return '"' . addcslashes(substr($s, 0, 64), "\0..\37\"\\\177..\377") . '"';
    }
}
