<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Calendar;
use EarthMetricTime\Duration;
use EarthMetricTime\DurationWordStyle;
use EarthMetricTime\Emt;
use EarthMetricTime\EmtException;
use EarthMetricTime\ParseException;
use EarthMetricTime\WordStyle;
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
            // In the monorepo: vectors/vectors.json at the repository root. In the split package
            // repository (see tools/split-release.sh) a copy sits at tests/vectors.json. No skip path:
            // if neither exists, the suite fails.
            $path = \dirname(__DIR__, 3) . '/vectors/vectors.json';
            if (!is_file($path)) {
                $path = __DIR__ . '/vectors.json';
            }
            self::assertFileExists($path, 'vectors.json not found (run the suite inside the monorepo, or in the split repository)');
            self::$v = json_decode((string) file_get_contents($path), true, 512, JSON_THROW_ON_ERROR | JSON_BIGINT_AS_STRING);
        }
        return self::$v;
    }

    public function testFileShape(): void
    {
        $v = self::vectors();
        self::assertSame('1.0-draft7', $v['spec_version']);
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
        self::assertCount(27, $v['duration_ok']);
        self::assertCount(26, $v['duration_bad']);
        self::assertCount(200, $v['duration_roundtrip']);
        self::assertCount(377, $v['words']);
        self::assertCount(17, $v['words_bad']);
        self::assertCount(60, $v['recur_quarter']);
        self::assertCount(25, $v['recur_year']);
        self::assertCount(60, $v['next_quarterly']);
        self::assertCount(5, $v['units']);
        self::assertCount(52, $v['duration_units']);
        self::assertCount(50, $v['duration_words']);
        self::assertCount(19, $v['duration_words_ok']);
        self::assertCount(24, $v['duration_words_bad']);
        self::assertCount(377, $v['moons']);
        self::assertCount(14, $v['moons_bad']);
        self::assertCount(1000, $v['spoken']);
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
            // draft 6 display labels, from the 0-based fields of the row
            $leap = $r['leap_week'];
            self::assertSame($leap ? null : $r['quarter'] + 1, $e->quarterNumber(), $m);
            self::assertSame($leap ? null : intdiv($r['day'] % 91, 7) + 1, $e->weekOfQuarter(), $m);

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
        self::assertSame(27, $tested);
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
        self::assertSame(26, $rejected);
    }

    /**
     * The draft-5 `duration_roundtrip` section: parsing a duration returns the smallest magnitude
     * inside the written interval, so the 18- and 14-digit day forms, 15-digit millidays and
     * 12-digit microdays all carry the nanoseconds exactly, and format(parse(s)) is s.
     */
    public function testDurationRoundtrip(): void
    {
        $forms = ['d18' => ['d', 18], 'd14' => ['d', 14], 'md15' => ['md', 15], 'ud12' => ['ud', 12], 'd6' => ['d', 6]];
        $rows = 0;
        foreach (self::vectors()['duration_roundtrip'] as $c) {
            $d = Duration::ofNanos($c['ns']);
            foreach ($forms as $key => [$unit, $precision]) {
                $s = $c[$key];
                self::assertSame($s, $d->format($unit, $precision), "$c[ns] as $key");
                $back = Duration::parse($s);
                self::assertSame($c["parsed_$key"], $back->toNanos(), "parse($s)");
                self::assertSame($c["parsed_$key"], Duration::parseNanos($s), "parseNanos($s)");
                self::assertSame($s, $back->format($unit, $precision), "format(parse($s))");
                if ($key !== 'd6') {
                    self::assertSame($c['ns'], $back->toNanos(), "$key carries the nanoseconds exactly");
                }
                if (bccompLike($c["parsed_$key"])) {
                    self::assertSame((int) $c["parsed_$key"], Duration::parseNanosInt($s), $s);
                }
            }
            ++$rows;
        }
        self::assertSame(200, $rows);
    }

    /** format(parse(s)) === s for the microday form at its longest (24 fraction digits of a day). */
    public function testDurationFormatParseIsStableOnEveryDurationRow(): void
    {
        $v = self::vectors();
        $all = array_merge(array_column($v['durations'], 'ns'), array_column($v['duration_roundtrip'], 'ns'));
        self::assertCount(209, $all);
        foreach ($all as $ns) {
            $d = Duration::ofNanos($ns);
            foreach ([['d', 18], ['d', 14], ['d', 13], ['d', 0], ['md', 18], ['md', 11], ['ud', 18], ['ud', 8], ['ud', 0]] as [$unit, $p]) {
                $s = $d->format($unit, $p);
                $back = Duration::parse($s);
                self::assertSame($s, $back->format($unit, $p), "$ns as $unit/$p");
                // never past the original
                self::assertTrue($back->abs()->compareTo($d->abs()) <= 0, "$ns as $unit/$p");
            }
            self::assertTrue(Duration::parse($d->format('md', 18))->equals($d), "$ns md18");
            self::assertTrue(Duration::parse($d->format('ud', 18))->equals($d), "$ns ud18");
        }
    }

    /** The draft-4 `spoken` section: all 1000 millidays. */
    public function testSpoken(): void
    {
        $rows = 0;
        $seen = [];
        foreach (self::vectors()['spoken'] as $c) {
            self::assertSame($c['text'], Emt::spokenMillidays($c['millidays']), (string) $c['millidays']);
            // through an instant: the last nanosecond of that milliday still speaks the same
            $t = Emt::of(2026, 346, $c['millidays'] * 86_400_000_000 + 86_399_999_999);
            self::assertSame($c['text'], $t->spoken(), (string) $c['millidays']);
            $seen[$c['millidays']] = true;
            ++$rows;
        }
        self::assertSame(1000, $rows);
        self::assertCount(1000, $seen);
        foreach ([-1, 1000, PHP_INT_MIN, PHP_INT_MAX] as $bad) {
            try {
                Emt::spokenMillidays($bad);
                self::fail("spokenMillidays($bad) did not throw");
            } catch (EmtException) {
            }
        }
    }

    /**
     * The draft-6 `words` section: every row's labels and every written style, and parseWords()
     * of every parseable style (plus "Autumn" for "Fall") back to the same day.
     */
    public function testWords(): void
    {
        $rows = 0;
        $parsed = 0;
        foreach (self::vectors()['words'] as $r) {
            self::assertSame(1, preg_match('/ day ([0-9]{3})\z/', $r['day'], $mm));
            $day = (int) $mm[1];
            $e = Emt::of($r['week_year'], $day, 123_456_789);
            $m = $r['day'];
            self::assertSame($r['iso_week'], $e->isoWeek(), $m);
            self::assertSame($r['iso_weekday'], $e->isoWeekday(), $m);
            self::assertSame($r['quarter_number'], $e->quarterNumber(), $m);
            self::assertSame($r['week_of_quarter'], $e->weekOfQuarter(), $m);
            self::assertSame($r['weekday_name'], $e->weekdayName(), $m);
            self::assertSame($r['leap_week'], $e->isLeapWeek(), $m);
            foreach (WordStyle::cases() as $style) {
                if ($style === WordStyle::Moon) {
                    continue;   // the words rows carry no moon column; the moons section covers it
                }
                self::assertSame($r[$style->value], $e->toWords($style), "$m {$style->value}");
            }
            self::assertSame($r['quarter'], $e->toWords(), "$m default style");
            $texts = [$r['day'], $r['quarter'], $r['season'], $r['year'], $r['week']];
            if (str_contains($r['season'], ' Fall ')) {
                $texts[] = str_replace(' Fall ', ' Autumn ', $r['season']);
            }
            foreach ($texts as $text) {
                $p = Emt::parseWords($text);
                self::assertSame($r['week_year'], $p->weekYear(), $text);
                self::assertSame($day, $p->day(), $text);
                self::assertSame(0, $p->nsOfDay(), $text);
                ++$parsed;
            }
            // Display is never parsed
            self::assertNull(Emt::tryParseWords($r['display']), $r['display']);
            ++$rows;
        }
        self::assertSame(377, $rows);
        self::assertGreaterThan(5 * 377, $parsed);
    }

    /** The draft-6 `words_bad` section: every string is rejected with ParseException. */
    public function testWordsBad(): void
    {
        $n = 0;
        foreach (self::vectors()['words_bad'] as $s) {
            try {
                $e = Emt::parseWords($s);
                self::fail('accepted ' . json_encode($s) . ' as ' . $e->formatDate());
            } catch (ParseException) {
            }
            self::assertNull(Emt::tryParseWords($s));
            ++$n;
        }
        self::assertSame(17, $n);
    }

    /** The draft-6 `recur_quarter` section. */
    public function testRecurQuarter(): void
    {
        $n = 0;
        foreach (self::vectors()['recur_quarter'] as $r) {
            $e = Emt::nthWeekdayOfQuarter($r['week_year'], $r['quarter_number'], $r['n'], $r['iso_weekday']);
            $m = json_encode($r);
            self::assertSame($r['week_year'], $e->weekYear(), $m);
            self::assertSame($r['day'], $e->day(), $m);
            self::assertSame(0, $e->nsOfDay(), $m);
            self::assertSame($r['iso_weekday'], $e->isoWeekday(), $m);
            self::assertSame($r['quarter_number'], $e->quarterNumber(), $m);
            ++$n;
        }
        self::assertSame(60, $n);
    }

    /** The draft-6 `recur_year` section. */
    public function testRecurYear(): void
    {
        $n = 0;
        foreach (self::vectors()['recur_year'] as $r) {
            $e = Emt::nthWeekdayOfYear($r['week_year'], $r['n'], $r['iso_weekday']);
            $m = json_encode($r);
            self::assertSame($r['week_year'], $e->weekYear(), $m);
            self::assertSame($r['day'], $e->day(), $m);
            self::assertSame($r['iso_weekday'], $e->isoWeekday(), $m);
            ++$n;
        }
        self::assertSame(25, $n);
    }

    /** The draft-6 `next_quarterly` section (instants as decimal strings). */
    public function testNextQuarterly(): void
    {
        $n = 0;
        foreach (self::vectors()['next_quarterly'] as $r) {
            self::assertIsString($r['after_unix_ns']);
            $next = Emt::fromUnixNs($r['after_unix_ns'])->nextQuarterly($r['n'], $r['iso_weekday']);
            self::assertSame($r['next_unix_ns'], $next->unixNs(), json_encode($r));
            ++$n;
        }
        self::assertSame(60, $n);
    }

    /** The draft-7 `units` section: the five constants, by name and by symbol. */
    public function testUnits(): void
    {
        $n = 0;
        foreach (self::vectors()['units'] as $u) {
            self::assertSame((int) $u['ns'], \constant(Duration::class . '::' . $u['name']), $u['name']);
            self::assertSame((int) $u['ns'], Duration::UNITS[$u['symbol']], $u['symbol']);
            self::assertSame($u['ns'], Duration::parse('1' . $u['symbol'])->toNanos(), $u['symbol']);
            ++$n;
        }
        self::assertSame(5, $n);
        self::assertSame(['d', 'dd', 'cd', 'md', 'ud'], array_keys(Duration::UNITS));
    }

    /** The draft-7 `duration_units` section: formatting and parsing in dd and cd at three precisions each. */
    public function testDurationUnits(): void
    {
        $cells = 0;
        foreach (self::vectors()['duration_units'] as $r) {
            $d = Duration::ofNanos($r['ns']);
            foreach ($r as $key => $text) {
                if ($key === 'ns' || str_starts_with($key, 'parsed_')) {
                    continue;
                }
                self::assertSame(1, preg_match('/\A(dd|cd)([0-9]+)\z/', $key, $m), $key);
                self::assertSame($text, $d->format($m[1], (int) $m[2]), "{$r['ns']} $key");
                $back = Duration::parse($text);
                self::assertSame($r["parsed_$key"], $back->toNanos(), "$text");
                self::assertSame($text, $back->format($m[1], (int) $m[2]), "$text round trip");
                ++$cells;
            }
        }
        self::assertSame(52 * 6, $cells);
    }

    /** The draft-7 `duration_words` section: every column, both styles, and reading each back. */
    public function testDurationWords(): void
    {
        $cells = 0;
        foreach (self::vectors()['duration_words'] as $r) {
            $d = Duration::ofNanos($r['ns']);
            foreach ($r as $key => $text) {
                if ($key === 'ns') {
                    continue;
                }
                self::assertSame(1, preg_match('/\A(?:auto_(short|formal)|(short|formal)_(d|dd|cd|md|ud)([0-9]+))\z/', $key, $m), $key);
                $style = DurationWordStyle::from($m[1] !== '' ? $m[1] : $m[2]);
                $got = $m[1] !== '' ? $d->toWords('auto', $style) : $d->toWords($m[3], $style, (int) $m[4]);
                self::assertSame($text, $got, "{$r['ns']} $key");
                // read back, then written again in the same unit and precision: unchanged
                $back = Duration::parseWords($text);
                self::assertSame($text, $back->toWords(self::unitOfWords($text), $style, self::decimals($text)), "$text round trip");
                ++$cells;
            }
        }
        self::assertSame(50 * 14, $cells);
        self::assertSame('2 centi', Duration::ofSeconds(1800)->toWords());
        self::assertSame('1 deci', Duration::ofSeconds(3 * 3600)->toWords());
        self::assertSame('1 day', Duration::ofSeconds(36 * 3600)->toWords());
    }

    private static function unitOfWords(string $text): string
    {
        $w = substr($text, strpos($text, ' ') + 1);
        return ['day' => 'd', 'days' => 'd', 'deci' => 'dd', 'deciday' => 'dd', 'decidays' => 'dd', 'centi' => 'cd', 'centiday' => 'cd',
            'centidays' => 'cd', 'milli' => 'md', 'milliday' => 'md', 'millidays' => 'md', 'micro' => 'ud', 'microday' => 'ud', 'microdays' => 'ud'][$w];
    }

    private static function decimals(string $text): int
    {
        $num = substr($text, 0, strpos($text, ' '));
        return str_contains($num, '.') ? \strlen($num) - strpos($num, '.') - 1 : 0;
    }

    /** The draft-7 `duration_words_ok` section. */
    public function testDurationWordsOk(): void
    {
        $n = 0;
        foreach (self::vectors()['duration_words_ok'] as $c) {
            self::assertSame($c['ns'], Duration::parseWords($c['input'])->toNanos(), $c['input']);
            self::assertNotNull(Duration::tryParseWords($c['input']));
            ++$n;
        }
        self::assertSame(19, $n);
    }

    /** The draft-7 `duration_words_bad` section: every string is rejected with ParseException. */
    public function testDurationWordsBad(): void
    {
        $n = 0;
        foreach (self::vectors()['duration_words_bad'] as $s) {
            try {
                Duration::parseWords($s);
                self::fail('accepted ' . json_encode($s));
            } catch (ParseException) {
            }
            self::assertNull(Duration::tryParseWords($s));
            ++$n;
        }
        self::assertSame(24, $n);
    }

    /** The draft-7 `moons` section: labels, the moon words style, and reading it back. */
    public function testMoons(): void
    {
        $n = 0;
        foreach (self::vectors()['moons'] as $r) {
            $e = Emt::of($r['week_year'], $r['day'], 1);
            $m = "{$r['week_year']} day {$r['day']}";
            self::assertSame($r['moon'], $e->moon(), $m);
            self::assertSame($r['day_of_moon'], $e->dayOfMoon(), $m);
            self::assertSame($r['words'], $e->toWords(WordStyle::Moon), $m);
            $p = Emt::parseWords($r['words']);
            self::assertTrue($p->equals($e->startOfDay()), $m);
            ++$n;
        }
        self::assertSame(377, $n);
    }

    /** The draft-7 `moons_bad` section. */
    public function testMoonsBad(): void
    {
        $n = 0;
        foreach (self::vectors()['moons_bad'] as $s) {
            try {
                Emt::parseWords($s);
                self::fail('accepted ' . json_encode($s));
            } catch (ParseException) {
            }
            ++$n;
        }
        self::assertSame(14, $n);
    }

    /**
     * DateInterval adapter: exact on every vector duration that is a whole number of microseconds
     * and fits the 64-bit day count; sub-microsecond values throw unless truncation is asked for.
     */
    public function testDateIntervalAdapter(): void
    {
        $v = self::vectors();
        $all = array_merge(array_column($v['durations'], 'ns'), array_column($v['duration_ok'], 'ns'), array_column($v['duration_roundtrip'], 'ns'));
        $epoch = new \DateTimeImmutable('2026-12-10T00:00:00.000000', new \DateTimeZone('UTC'));
        $exact = 0;
        $truncated = 0;
        foreach ($all as $ns) {
            $d = Duration::ofNanos($ns);
            $whole = $d->abs()->nsOfDay() % 1000 === 0;
            if (!$whole) {
                try {
                    $d->toDateInterval();
                    self::fail("toDateInterval() accepted $ns ns without truncate");
                } catch (EmtException) {
                }
            }
            $i = $d->toDateInterval(truncate: true);
            self::assertSame(0, $i->y);
            self::assertSame(0, $i->m);
            // expected: the magnitude truncated to the microsecond, then the sign
            $a = $d->abs();
            $expected = Duration::ofDaysAndNanos($a->days(), $a->nsOfDay() - $a->nsOfDay() % 1000);
            $expected = $d->isNegative() ? $expected->negated() : $expected;
            self::assertTrue(Duration::fromDateInterval($i)->equals($expected), "$ns ns through DateInterval");
            self::assertSame($expected->isNegative() ? 1 : 0, $expected->isZero() ? 0 : $i->invert);
            // and PHP itself moves a UTC DateTime by exactly that much (within DateTime's year range)
            if ($a->days() < 3_000_000) {
                $moved = $epoch->add($i);
                self::assertTrue(Emt::fromDateTime($epoch)->until(Emt::fromDateTime($moved))->equals($expected), "$ns ns added by PHP");
            }
            $whole ? ++$exact : ++$truncated;
        }
        self::assertSame(236, \count($all));
        self::assertSame(236, $exact + $truncated);
        self::assertGreaterThan(20, $exact);
        self::assertGreaterThan(100, $truncated);
        // every microsecond value of f is stored exactly
        foreach ([1, 9, 10, 99, 123456, 499999, 500000, 999998, 999999] as $us) {
            $i = Duration::ofNanos($us * 1000)->toDateInterval();
            self::assertSame($us * 1000, Duration::fromDateInterval($i)->toNanosInt());
        }
        for ($us = 0; $us < 1_000_000; $us += 7) {
            self::assertSame($us * 1000, Duration::fromDateInterval(Duration::ofNanos($us * 1000)->toDateInterval())->toNanosInt());
        }
        // intervals with no fixed length are refused; diff() results use their total day count
        try {
            Duration::fromDateInterval(new \DateInterval('P1M'));
            self::fail('P1M accepted');
        } catch (EmtException) {
        }
        $later = new \DateTimeImmutable('2027-03-01T06:00:00.250000', new \DateTimeZone('UTC'));
        self::assertSame('81.250002893d', Duration::fromDateInterval($epoch->diff($later))->format('d', 9));
        self::assertTrue(Duration::fromDateInterval($later->diff($epoch))->equals(Duration::fromDateTimes($later, $epoch)));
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
