<?php
// Batch-protocol driver (see PROTOCOL.md) for libs/php. Calls only the public API.
declare(strict_types=1);

spl_autoload_register(function (string $c): void {
    $p = 'EarthMetricTime\\';
    if (str_starts_with($c, $p)) {
        require __DIR__ . '/../../../php/src/' . str_replace('\\', '/', substr($c, strlen($p))) . '.php';
    }
});

use EarthMetricTime\{Emt, Calendar, Duration, EmtException, YearOverflow};

function answer(array $f): string
{
    switch ($f[0]) {
        case 'format':
            [, $form, $p, $ns] = $f;
            $t = Emt::fromUnixNs($ns);
            $p = (int) $p;
            return match ($form) {
                'stamp' => $t->format($p),
                'date' => $t->formatDate(),
                'restricted' => $t->formatRestricted($p),
                'url' => $t->formatUrl($p),
                'short' => $t->formatShort($p),
                'time' => $t->formatTime($p),
                'clock' => $t->formatClock($p),
                'mjd' => $t->formatMjd($p),
                default => 'ERR',
            };
        case 'parse': return Emt::parse($f[1])->unixNs();
        case 'parseurl': return Emt::parseUrl($f[1])->unixNs();
        case 'time': return (string) Emt::parseTime($f[1]);
        case 'fields':
            $t = Emt::fromUnixNs($f[1]);
            return implode(' ', [$t->weekYear(), $t->day(), $t->nsOfDay(), $t->weekday(), $t->week(), $t->quarter(),
                $t->isLeapWeek() ? 1 : 0, $t->isLongYear() ? 1 : 0, $t->mjdDay()]);
        case 'duration': return Duration::ofNanos($f[3])->format($f[1], (int) $f[2]);
        case 'parseduration': return (string) Duration::parseNanosInt($f[1]);
        case 'spoken': return Emt::spokenMillidays((int) $f[1]);
        case 'plusyears':
            $mode = match ($f[3]) { 'clamp' => YearOverflow::Clamp, 'error' => YearOverflow::Reject };
            return Emt::fromUnixNs($f[1])->plusYears((int) $f[2], $mode)->unixNs();
        case 'yearinfo':
            return Calendar::yearStart((int) $f[1]) . ' ' . Calendar::yearLength((int) $f[1]);
        case 'fromfields': return Emt::of((int) $f[1], (int) $f[2], (int) $f[3])->unixNs();
        case 'native': return Emt::fromDateTime(Emt::fromUnixNs($f[1])->toDateTimeImmutable())->format(18);
    }
    return 'ERR';
}

$out = [];
while (($line = fgets(STDIN)) !== false) {
    $f = explode("\t", rtrim($line, "\n"));
    try {
        $out[] = answer($f);
    } catch (EmtException) {
        $out[] = 'ERR';
    } catch (\Throwable $e) {
        // Not an error the library reports as such: surface it so the cross-check flags it.
        $out[] = 'EXCEPTION ' . get_class($e) . ': ' . str_replace(["\n", "\t"], ' ', $e->getMessage());
    }
}
echo $out ? implode("\n", $out) . "\n" : '';
