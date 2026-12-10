<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Calendar;
use EarthMetricTime\Duration;
use EarthMetricTime\Emt;
use EarthMetricTime\EmtException;
use EarthMetricTime\ParseException;
use PHPUnit\Framework\TestCase;

/** Regression tests for the 2026-12-10 pre-release review (research/reviews/php.md). */
final class ReviewFixesTest extends TestCase
{
    /** Item 3: json_encode() used to give "{}" and lose the value silently. */
    public function testJsonEncodingIsLossless(): void
    {
        $e = Emt::fromUnixNs('1765370937600000001');
        $json = json_encode($e, JSON_THROW_ON_ERROR);
        self::assertSame('"' . $e->format(18) . '"', $json);
        self::assertTrue(Emt::parse(json_decode($json))->equals($e));
        self::assertSame('{"at":"2026@346.534000000000000000"}', json_encode(['at' => Emt::parse('2026@346.534')]));

        foreach (['1', '-1', '5400000000000', '-129600000000001', '10666666580266666569600'] as $ns) {
            $d = Duration::ofNanos($ns);
            $json = json_encode($d, JSON_THROW_ON_ERROR);
            self::assertSame('"' . $d->format('d', 14) . '"', $json);
            self::assertTrue(Duration::parse(json_decode($json))->equals($d), $ns);
        }
    }

    /** Item 4: integer overflow used to surface as TypeError instead of EmtException. */
    public function testOverflowThrowsEmtException(): void
    {
        $t = Emt::parse('2026@346.534');
        $cases = [
            'plusDays max' => fn () => $t->plusDays(PHP_INT_MAX),
            'plusDays min' => fn () => $t->plusDays(PHP_INT_MIN),
            'plusWeeks max' => fn () => $t->plusWeeks(PHP_INT_MAX),
            'plusWeeks min' => fn () => $t->plusWeeks(PHP_INT_MIN),
            'plusWeeks big' => fn () => $t->plusWeeks(intdiv(PHP_INT_MAX, 7)),
            'plusYears max' => fn () => $t->plusYears(PHP_INT_MAX),
            'plusYears min' => fn () => $t->plusYears(PHP_INT_MIN),
            'Calendar::plusYears' => fn () => Calendar::plusYears(2026, 0, PHP_INT_MAX),
            'ofDaysAndNanos' => fn () => Duration::ofDaysAndNanos(PHP_INT_MAX, PHP_INT_MAX),
            'ofDaysAndNanos min' => fn () => Duration::ofDaysAndNanos(PHP_INT_MIN, PHP_INT_MIN),
            'ofDays' => fn () => Duration::ofDays(PHP_INT_MAX),
        ];
        foreach ($cases as $name => $f) {
            try {
                $f();
                self::fail("$name did not throw");
            } catch (EmtException) {
                self::addToAssertionCount(1);
            }
        }
        // in range still works
        self::assertSame('2027@346.534', $t->plusYears(1)->format(3));
    }

    /** Item 9: unserialize() re-validates instead of trusting the payload. */
    public function testSerializeRoundTripsAndUnserializeValidates(): void
    {
        $e = Emt::fromUnixNs('-1');
        self::assertTrue(unserialize(serialize($e))->equals($e));
        $d = Duration::ofNanos('-129600000000001');
        self::assertTrue(unserialize(serialize($d))->equals($d));

        $good = serialize(Emt::of(2026, 0));
        $bad = [
            str_replace('i:0;}', 'i:-1;}', $good),                                    // ns of day < 0
            str_replace('i:0;}', 'i:86400000000000;}', $good),                        // ns of day = one day
            preg_replace('/s:7:"unixDay";i:-?[0-9]+;/', 's:7:"unixDay";i:999999999999;', $good), // beyond the range
            preg_replace('/s:7:"unixDay";i:-?[0-9]+;/', 's:7:"unixDay";s:1:"x";', $good),
        ];
        foreach ($bad as $i => $payload) {
            self::assertNotSame($good, $payload, "payload $i was not modified");
            try {
                unserialize($payload);
                self::fail("payload $i accepted");
            } catch (EmtException) {
                self::addToAssertionCount(1);
            }
        }
        $goodD = serialize(Duration::ofDays(1));
        foreach ([str_replace('i:0;}', 'i:-5;}', $goodD), preg_replace('/s:4:"days";i:1;/', 's:4:"days";i:9999999999999;', $goodD)] as $i => $payload) {
            self::assertNotSame($goodD, $payload);
            try {
                unserialize($payload);
                self::fail("duration payload $i accepted");
            } catch (EmtException) {
                self::addToAssertionCount(1);
            }
        }
    }

    /** Item 10: an out-of-range duration is a ParseException, like an out-of-range stamp. */
    public function testDurationOutOfRangeIsParseException(): void
    {
        $this->expectException(ParseException::class);
        Duration::parse('9999999999999d');
    }

    /** Item 11: both parsers quote the input the same way. */
    public function testErrorMessagesQuoteTheInputAlike(): void
    {
        foreach ([fn () => Emt::parse("x\n"), fn () => Duration::parse("x\n")] as $f) {
            try {
                $f();
                self::fail('accepted');
            } catch (ParseException $e) {
                self::assertStringEndsWith(': "x\\n"', $e->getMessage());
            }
        }
    }

    /** Items 2, 5, 6, 7, 8: packaging facts that must not drift back. */
    public function testPackaging(): void
    {
        $root = \dirname(__DIR__);
        $composer = json_decode((string) file_get_contents("$root/composer.json"), true, 512, JSON_THROW_ON_ERROR);
        self::assertSame(['MIT', 'Apache-2.0'], $composer['license']);
        self::assertFileExists("$root/LICENSE-MIT");
        self::assertFileExists("$root/LICENSE-APACHE");
        self::assertArrayHasKey('php-64bit', $composer['require']);
        self::assertArrayNotHasKey('php', $composer['require']);
        self::assertArrayHasKey('issues', $composer['support']);
        self::assertArrayHasKey('source', $composer['support']);
        self::assertStringContainsString('@internal', (string) (new \ReflectionClass(Calendar::class))->getDocComment());
        $attributes = (string) file_get_contents("$root/.gitattributes");
        foreach (['/tests', '/phpunit.xml.dist', '/STATUS.md', '/.gitignore', '/.gitattributes', '/tools'] as $path) {
            self::assertMatchesRegularExpression('#^' . preg_quote($path, '#') . '\s+export-ignore$#m', $attributes, $path);
        }
        foreach (['README.md', 'STATUS.md'] as $doc) {
            $text = (string) file_get_contents("$root/$doc");
            self::assertStringNotContainsStringIgnoringCase('proprietary', $text, $doc);
            self::assertStringContainsString('MIT OR Apache-2.0', $text, $doc);
        }
    }
}
