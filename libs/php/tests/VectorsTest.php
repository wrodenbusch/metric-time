<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Calendar;
use EarthMetricTime\Duration;
use EarthMetricTime\Emt;
use EarthMetricTime\EmtException;
use EarthMetricTime\ParseException;
use EarthMetricTime\YearOverflow;
use PHPUnit\Framework\TestCase;

/** Loads the whole of vectors/vectors.json from the repository root. Nothing is skipped. */
final class VectorsTest extends TestCase
{
    /** @var array<string, mixed> */
    private static array $v;

    public static function vectors(): array
    {
        if (!isset(self::$v)) {
            $path = \dirname(__DIR__, 3) . '/vectors/vectors.json';
            self::$v = json_decode((string) file_get_contents($path), true, 512, JSON_THROW_ON_ERROR | JSON_BIGINT_AS_STRING);
        }
        return self::$v;
    }

    public function testFileShape(): void
    {
        $v = self::vectors();
        self::assertSame('1.0-draft3', $v['spec_version']);
        self::assertCount(6576, $v['instants']);
        self::assertCount(29, $v['parse_ok']);
        self::assertCount(41, $v['parse_bad']);
        self::assertCount(3, $v['parse_url_ok']);
        self::assertCount(9, $v['time_ok']);
        self::assertCount(17, $v['time_bad']);
        self::assertCount(863, $v['years']);
        self::assertCount(9, $v['plus_years']);
        self::assertCount(9, $v['durations']);
        self::assertCount(407, $v['roundtrip']);
        self::assertCount(17, $v['duration_ok']);
        self::assertCount(20, $v['duration_bad']);
    }

    public function testInstantsFieldForField(): void
    {
        $tested = 0;
        $int64 = 0;
        foreach (self::vectors()['instants'] as $r) {
            $ns = $r['unix_ns'];
            self::assertIsString($ns);
            $e = Emt::fromUnixNs($ns);
            $m = "unix_ns $ns";

            self::assertSame($r['week_year'], $e->weekYear(), $m);
            self::assertSame($r['day'], $e->day(), $m);
            self::assertSame((int) $r['ns_of_day'], $e->nsOfDay(), $m);
            self::assertSame($r['ns_of_day'], (string) $e->nsOfDay(), $m);
            self::assertSame($r['weekday'], $e->weekday(), $m);
            self::assertSame($r['week'], $e->week(), $m);
            self::assertSame($r['quarter'], $e->quarter(), $m);
            self::assertSame($r['leap_week'], $e->isLeapWeek(), $m);
            self::assertSame($r['long_year'], $e->isLongYear(), $m);
            self::assertSame($r['mjd_day'], $e->mjdDay(), $m);
            self::assertSame($r['week'] + 1, $e->isoWeek(), $m);
            self::assertSame($r['weekday'] + 1, $e->isoWeekday(), $m);

            self::assertSame($r['date'], $e->format(0), $m);
            self::assertSame($r['date'], $e->formatDate(), $m);
            self::assertSame($r['stamp3'], $e->format(3), $m);
            self::assertSame($r['stamp5'], $e->format(5), $m);
            self::assertSame($r['stamp5'], $e->format(), $m);
            self::assertSame($r['stamp5'], (string) $e, $m);
            self::assertSame($r['stamp9'], $e->format(9), $m);
            self::assertSame($r['restricted3'], $e->formatRestricted(3), $m);
            self::assertSame($r['url3'], $e->formatUrl(3), $m);
            self::assertSame($r['short3'], $e->formatShort(3), $m);
            self::assertSame($r['short3'], $e->formatShort(), $m);
            self::assertSame($r['time3'], $e->formatTime(3), $m);
            self::assertSame($r['time3'], $e->formatTime(), $m);
            self::assertSame($r['time5'], $e->formatTime(5), $m);
            self::assertSame($r['clock3'], $e->formatClock(3), $m);
            self::assertSame($r['clock5'], $e->formatClock(5), $m);
            self::assertSame($r['mjd0'], $e->formatMjd(0), $m);
            self::assertSame($r['mjd3'], $e->formatMjd(3), $m);
            self::assertSame($r['mjd5'], $e->formatMjd(5), $m);
            self::assertSame($r['mjd5'], $e->formatMjd(), $m);

            // the nanosecond count survives the round trip through (day, ns of day), as a string
            self::assertSame($ns, $e->unixNs(), $m);
            // fields -> instant
            $back = Emt::of($r['week_year'], $r['day'], (int) $r['ns_of_day']);
            self::assertTrue($e->equals($back), $m);
            self::assertSame($ns, $back->unixNs(), $m);
            self::assertTrue($e->equals(Emt::fromMjdDay($r['mjd_day'], (int) $r['ns_of_day'])), $m);

            // parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, for every parsed form
            foreach ([
                [$r['date'], 0, 'parse'], [$r['stamp3'], 3, 'parse'], [$r['stamp5'], 5, 'parse'], [$r['stamp9'], 9, 'parse'],
                [$r['restricted3'], 3, 'parse'], [$r['url3'], 3, 'parseUrl'],
                [$r['mjd0'], 0, 'parse'], [$r['mjd3'], 3, 'parse'], [$r['mjd5'], 5, 'parse'],
                [$e->format(18), 18, 'parse'], [$e->formatMjd(18), 18, 'parse'],
            ] as [$text, $p, $fn]) {
                $lo = Emt::$fn($text);
                $hi = $lo->plus(Duration::ofNanos(intdiv(Calendar::NS_PER_DAY, 10 ** min($p, 13)) + ($p > 13 ? 1 : 0)));
                self::assertTrue($lo->compareTo($e) <= 0, "$m: $text parses after the instant");
                self::assertTrue($e->compareTo($hi) < 0, "$m: $text parses too early");
                if ($p >= 14) {
                    self::assertTrue($lo->equals($e), "$m: $text must carry the nanosecond exactly");
                }
                if ($p <= 9) {
                    self::assertTrue($lo->equals($e->truncatedTo($p)), "$m: $text is not the start of its interval");
                }
            }
            // draft 2: parsing returns the earliest nanosecond in the interval, so 14+ digits are lossless
            self::assertSame($e->nsOfDay(), Emt::parseTime($e->formatTime(18)), $m);
            self::assertSame($ns, Emt::parse($e->format(14))->unixNs(), $m);
            self::assertSame($ns, Emt::parse($e->formatMjd(14))->unixNs(), $m);
            self::assertSame($ns, Emt::parse($e->formatRestricted(14))->unixNs(), $m);
            self::assertSame($ns, Emt::parseUrl($e->formatUrl(14))->unixNs(), $m);
            self::assertSame($e->nsOfDay(), $e->truncatedTo(14)->nsOfDay(), $m);
            // format(parse(s), p) === s at every precision
            foreach ([10, 12, 13, 16] as $p) {
                $s1 = $e->format($p);
                self::assertSame($s1, Emt::parse($s1)->format($p), $m);
                $s2 = $e->formatMjd($p);
                self::assertSame($s2, Emt::parse($s2)->formatMjd($p), $m);
            }

            // the int path, for the rows a 64-bit nanosecond count can hold
            $fits = bccompLike($ns);
            self::assertSame($fits, $e->fitsUnixNsInt(), $m);
            if ($fits) {
                ++$int64;
                self::assertSame($ns, (string) $e->unixNsInt(), $m);
                self::assertTrue($e->equals(Emt::fromUnixNs((int) $ns)), $m);
            } else {
                try {
                    $e->unixNsInt();
                    self::fail("$m: unixNsInt() should refuse");
                } catch (EmtException) {
                }
            }
            ++$tested;
        }
        self::assertSame(6576, $tested, 'every instants row is tested; none skipped');
        self::assertSame(5297, $int64, 'rows that also fit a 64-bit nanosecond count');
    }

    /** The draft-2 `roundtrip` section: 407 rows at 12, 14 and 18 digits. */
    public function testRoundtrip(): void
    {
        $tested = 0;
        foreach (self::vectors()['roundtrip'] as $r) {
            $ns = (string) $r['unix_ns'];
            $e = Emt::fromUnixNs($ns);
            foreach ([12, 14, 18] as $p) {
                $stamp = $r["stamp$p"];
                $mjd = $r["mjd$p"];
                $want = (string) $r["parsed$p"];
                self::assertSame($stamp, $e->format($p), "$ns stamp$p");
                self::assertSame($mjd, $e->formatMjd($p), "$ns mjd$p");
                self::assertSame($want, Emt::parse($stamp)->unixNs(), "parse($stamp)");
                self::assertSame($want, Emt::parse($mjd)->unixNs(), "parse($mjd)");
                self::assertSame($want, Emt::parse(str_replace('@', 'emt', $stamp))->unixNs(), "restricted $stamp");
                self::assertSame($want, Emt::parseUrl(str_replace('@', '%40', $stamp))->unixNs(), "url $stamp");
                self::assertSame($stamp, Emt::parse($stamp)->format($p), "format(parse($stamp))");
                self::assertSame($mjd, Emt::parse($mjd)->formatMjd($p), "format(parse($mjd))");
                self::assertSame($want, $e->truncatedTo($p)->unixNs(), "$ns truncatedTo($p)");
            }
            self::assertSame($ns, (string) $r['parsed14'], "$ns: 14 digits are lossless");
            self::assertSame($ns, (string) $r['parsed18'], "$ns: 18 digits are lossless");
            self::assertSame($r['time18'], $e->formatTime(18), "$ns time18");
            self::assertSame($e->nsOfDay(), Emt::parseTime($r['time18']), "parseTime({$r['time18']})");
            ++$tested;
        }
        self::assertSame(407, $tested, 'every roundtrip row is tested; none skipped');
    }

    public function testParseOk(): void
    {
        foreach (self::vectors()['parse_ok'] as $c) {
            self::assertSame($c['unix_ns'], Emt::parse($c['input'])->unixNs(), $c['input']);
            self::assertSame($c['unix_ns'], Emt::tryParse($c['input'])?->unixNs(), $c['input']);
        }
    }

    public function testParseBad(): void
    {
        $n = 0;
        foreach (self::vectors()['parse_bad'] as $s) {
            try {
                $e = Emt::parse($s);
                self::fail('accepted ' . json_encode($s) . ' as ' . $e->unixNs());
            } catch (ParseException) {
                ++$n;
            }
            self::assertNull(Emt::tryParse($s));
            self::assertFalse(Emt::isStamp($s));
        }
        self::assertSame(41, $n);
    }

    public function testParseUrlOk(): void
    {
        foreach (self::vectors()['parse_url_ok'] as $c) {
            self::assertSame($c['unix_ns'], Emt::parseUrl($c['input'])->unixNs(), $c['input']);
        }
    }

    public function testParseUrlReplacesOnlyTheFirstEscape(): void
    {
        $this->expectException(ParseException::class);
        Emt::parseUrl('2026%40346%40534');
    }

    public function testTimeOk(): void
    {
        foreach (self::vectors()['time_ok'] as $c) {
            $ns = Emt::parseTime($c['input']);
            self::assertIsInt($ns);
            self::assertSame($c['ns_of_day'], (string) $ns, $c['input']);
        }
    }

    public function testTimeBad(): void
    {
        $n = 0;
        foreach (self::vectors()['time_bad'] as $s) {
            try {
                $ns = Emt::parseTime($s);
                self::fail('accepted ' . json_encode($s) . ' as ' . $ns);
            } catch (ParseException) {
                ++$n;
            }
        }
        self::assertSame(17, $n);
    }

    public function testYears(): void
    {
        $long = 0;
        foreach (self::vectors()['years'] as $y) {
            self::assertSame($y['start_unix_day'], Calendar::yearStart($y['week_year']));
            self::assertSame($y['length'], Calendar::yearLength($y['week_year']));
            self::assertSame($y['length'] === 371, Calendar::isLongYear($y['week_year']));
            self::assertSame($y['start_unix_day'], Emt::of($y['week_year'], 0)->unixDay());
            $last = Emt::of($y['week_year'], $y['length'] - 1, Calendar::NS_PER_DAY - 1);
            self::assertSame($y['week_year'], $last->weekYear());
            self::assertSame($y['week_year'] + 1, $last->plusNanos(1)->weekYear());
            self::assertSame(0, $last->plusNanos(1)->day());
            $long += $y['length'] === 371 ? 1 : 0;
        }
        self::assertGreaterThan(0, $long);
    }

    public function testSeventyOneLongYearsInFourHundred(): void
    {
        $long = 0;
        for ($y = 2000; $y < 2400; ++$y) {
            $long += Calendar::isLongYear($y) ? 1 : 0;
        }
        self::assertSame(71, $long);
    }

    public function testPlusYears(): void
    {
        foreach (self::vectors()['plus_years'] as $c) {
            [$y, $d] = Calendar::plusYears($c['week_year'], $c['day'], $c['years']);
            self::assertSame($c['result_week_year'], $y);
            self::assertSame($c['result_day'], $d);

            $e = Emt::of($c['week_year'], $c['day'], 46_137_600_000_000);
            $r = $e->plusYears($c['years']);
            self::assertSame($c['result_week_year'], $r->weekYear());
            self::assertSame($c['result_day'], $r->day());
            self::assertSame(46_137_600_000_000, $r->nsOfDay());

            if ($c['clamped']) {
                try {
                    $e->plusYears($c['years'], YearOverflow::Reject);
                    self::fail('Reject mode did not throw');
                } catch (EmtException) {
                }
            } else {
                self::assertTrue($r->equals($e->plusYears($c['years'], YearOverflow::Reject)));
            }
        }
    }

    public function testDurations(): void
    {
        foreach (self::vectors()['durations'] as $c) {
            foreach ([$c['ns'], (int) $c['ns']] as $in) {
                $d = Duration::ofNanos($in);
                self::assertSame($c['d3'], $d->format('d', 3), $c['ns']);
                self::assertSame($c['d3'], $d->format(), $c['ns']);
                self::assertSame($c['d3'], (string) $d, $c['ns']);
                self::assertSame($c['d6'], $d->format('d', 6), $c['ns']);
                self::assertSame($c['md1'], $d->format('md', 1), $c['ns']);
                self::assertSame($c['md0'], $d->format('md', 0), $c['ns']);
                self::assertSame($c['ud0'], $d->format('ud', 0), $c['ns']);
                self::assertSame($c['ud0'], $d->format('µd', 0), $c['ns']);
                self::assertSame($c['ns'], $d->toNanos(), $c['ns']);
                self::assertSame((int) $c['ns'], $d->toNanosInt(), $c['ns']);
            }
        }
    }

    /** The draft-3 `duration_ok` section: every row, as a decimal string and (where it fits) as an int. */
    public function testDurationOk(): void
    {
        $tested = 0;
        $beyondInt = 0;
        foreach (self::vectors()['duration_ok'] as $c) {
            $in = $c['input'];
            $d = Duration::parse($in);
            self::assertSame($c['ns'], $d->toNanos(), $in);
            self::assertSame($c['ns'], Duration::parseNanos($in), $in);
            self::assertTrue(Duration::ofNanos($c['ns'])->equals($d), $in);
            self::assertNotNull(Duration::tryParse($in), $in);
            if (bccompLike($c['ns'])) {
                $n = Duration::parseNanosInt($in);
                self::assertIsInt($n);
                self::assertSame((int) $c['ns'], $n, $in);
            } else {
                ++$beyondInt;
                try {
                    Duration::parseNanosInt($in);
                    self::fail("parseNanosInt accepted $in, which does not fit in 64 bits");
                } catch (EmtException $e) {
                    self::assertNotInstanceOf(ParseException::class, $e);
                }
            }
            ++$tested;
        }
        self::assertSame(17, $tested);
        self::assertSame(1, $beyondInt, 'one row exceeds 64 bits and is tested through the string API');
    }

    /** The draft-3 `duration_bad` section: every string is rejected. */
    public function testDurationBad(): void
    {
        $rejected = 0;
        foreach (self::vectors()['duration_bad'] as $s) {
            self::assertNull(Duration::tryParse($s), json_encode($s));
            try {
                Duration::parse($s);
                self::fail('accepted ' . json_encode($s));
            } catch (ParseException) {
                ++$rejected;
            }
        }
        self::assertSame(20, $rejected);
    }
}

/** Does a decimal string fit in int64? Independent of the library: string comparison only. */
function bccompLike(string $n): bool
{
    $neg = $n[0] === '-';
    $digits = ltrim($neg ? substr($n, 1) : $n, '0');
    $limit = $neg ? '9223372036854775808' : '9223372036854775807';
    return \strlen($digits) < 19 || (\strlen($digits) === 19 && strcmp($digits, $limit) <= 0);
}
