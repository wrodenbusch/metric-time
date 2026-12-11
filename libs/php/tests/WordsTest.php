<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Emt;
use EarthMetricTime\EmtException;
use EarthMetricTime\ParseException;
use EarthMetricTime\WordStyle;
use PHPUnit\Framework\TestCase;

/** SPEC section 3a beyond the vectors: the spec's own examples, edge cases and argument checks. */
final class WordsTest extends TestCase
{
    public function testSpecExamplesFor2026Day346(): void
    {
        $e = Emt::parse('2026@346.534');
        self::assertSame('2026 day 346', $e->toWords(WordStyle::Day));
        self::assertSame('the 11th Thursday of Q4 2026', $e->toWords(WordStyle::Quarter));
        self::assertSame('the 11th Thursday of Fall 2026', $e->toWords(WordStyle::Season));
        self::assertSame('the 50th Thursday of 2026', $e->toWords(WordStyle::Year));
        self::assertSame('Thursday of week 50, 2026', $e->toWords(WordStyle::Week));
        self::assertSame('Thursday · week 50 · Q4', $e->toWords(WordStyle::Display));
        self::assertSame(4, $e->quarterNumber());
        self::assertSame(11, $e->weekOfQuarter());
        self::assertSame(50, $e->isoWeek());
        self::assertSame('Thursday', $e->weekdayName());
        // 0-based arithmetic fields are unchanged
        self::assertSame(3, $e->quarter());
        self::assertSame(49, $e->week());
        self::assertSame(3, $e->weekday());
        // "the first Thursday of Spring 2026" is 2026@094
        self::assertSame('2026@094', Emt::parseWords('the 1st Thursday of Spring 2026')->formatDate());
    }

    public function testLeapWeek(): void
    {
        $e = Emt::of(2026, 367);
        self::assertTrue($e->isLeapWeek());
        self::assertNull($e->quarterNumber());
        self::assertNull($e->weekOfQuarter());
        self::assertSame(53, $e->isoWeek());
        self::assertSame('leap Thursday 2026', $e->toWords());
        self::assertSame('leap Thursday 2026', $e->toWords(WordStyle::Season));
        self::assertSame('Thursday · leap week', $e->toWords(WordStyle::Display));
        self::assertTrue(Emt::parseWords('leap Thursday 2026')->equals($e));
        self::assertNull(Emt::tryParseWords('leap Thursday 2025'));
    }

    public function testNegativeAndWideYears(): void
    {
        self::assertSame('the 1st Monday of Q1 -0001', Emt::of(-1, 0)->toWords());
        self::assertSame('-0001 day 000', Emt::of(-1, 0)->toWords(WordStyle::Day));
        self::assertTrue(Emt::parseWords('-0001 day 000')->equals(Emt::of(-1, 0)));
        self::assertSame('12345 day 007', Emt::of(12345, 7)->toWords(WordStyle::Day));
        self::assertTrue(Emt::parseWords('Monday of week 1, 999999999')->equals(Emt::of(999_999_999, 0)));
        foreach (['-0000 day 000', '012345 day 000', '1000000000 day 000', '2026 day 000\n', "2026 day 000\n", '２０２６ day 000'] as $bad) {
            self::assertNull(Emt::tryParseWords($bad), json_encode($bad));
        }
    }

    public function testOrdinalSuffixesAreStrict(): void
    {
        $ok = ['the 1st Monday of 2026', 'the 2nd Monday of 2026', 'the 3rd Monday of 2026', 'the 4th Monday of 2026',
            'the 11th Monday of 2026', 'the 12th Monday of 2026', 'the 13th Monday of 2026', 'the 21st Monday of 2026',
            'the 22nd Monday of 2026', 'the 23rd Monday of 2026', 'the 52nd Monday of 2026', 'the 53rd Monday of 2026'];
        foreach ($ok as $s) {
            self::assertNotNull(Emt::tryParseWords($s), $s);
        }
        foreach (['the 1th Monday of 2026', 'the 11st Monday of 2026', 'the 12nd Monday of 2026', 'the 13rd Monday of 2026',
            'the 21th Monday of 2026', 'the 01st Monday of 2026', 'the 54th Monday of 2026'] as $s) {
            self::assertNull(Emt::tryParseWords($s), $s);
        }
        try {
            Emt::parseWords('the 11st Thursday of Q4 2026');
            self::fail('accepted 11st');
        } catch (ParseException $e) {
            self::assertStringContainsString('ordinal', $e->getMessage());
        }
    }

    public function testRecurrences(): void
    {
        // "every third Monday of the quarter" falls on days 014, 105, 196, 287 every year
        foreach ([2025, 2026, -1, 9999] as $y) {
            foreach ([1 => 14, 2 => 105, 3 => 196, 4 => 287] as $q => $day) {
                self::assertSame($day, Emt::nthWeekdayOfQuarter($y, $q, 3, 1)->day());
            }
        }
        // the last Friday of a quarter is its 13th
        self::assertTrue(Emt::nthWeekdayOfQuarter(2026, 2, -1, 5)->equals(Emt::nthWeekdayOfQuarter(2026, 2, 13, 5)));
        self::assertTrue(Emt::nthWeekdayOfQuarter(2026, 2, -13, 5)->equals(Emt::nthWeekdayOfQuarter(2026, 2, 1, 5)));
        // the nth Thursday of the year is in ISO week n; a long year has a 53rd
        self::assertSame(50, Emt::nthWeekdayOfYear(2026, 50, 4)->isoWeek());
        self::assertSame(367, Emt::nthWeekdayOfYear(2026, 53, 4)->day());
        self::assertSame(367, Emt::nthWeekdayOfYear(2026, -1, 4)->day());
        self::assertSame(360, Emt::nthWeekdayOfYear(2025, -1, 4)->day());
        foreach ([
            fn () => Emt::nthWeekdayOfQuarter(2026, 0, 1, 1), fn () => Emt::nthWeekdayOfQuarter(2026, 5, 1, 1),
            fn () => Emt::nthWeekdayOfQuarter(2026, 1, 0, 1), fn () => Emt::nthWeekdayOfQuarter(2026, 1, 14, 1),
            fn () => Emt::nthWeekdayOfQuarter(2026, 1, -14, 1), fn () => Emt::nthWeekdayOfQuarter(2026, 1, 1, 0),
            fn () => Emt::nthWeekdayOfQuarter(2026, 1, 1, 8), fn () => Emt::nthWeekdayOfYear(2025, 53, 1),
            fn () => Emt::nthWeekdayOfYear(2025, -53, 1), fn () => Emt::nthWeekdayOfYear(2026, 0, 1),
            fn () => Emt::nthWeekdayOfYear(1_000_000_000, 1, 1), fn () => Emt::nthWeekdayOfQuarter(2026, 1, PHP_INT_MIN, 1),
        ] as $i => $f) {
            try {
                $f();
                self::fail("case $i did not throw");
            } catch (EmtException) {
            }
        }
    }

    public function testNextQuarterlyIsStrictlyAfter(): void
    {
        $third = Emt::nthWeekdayOfQuarter(2026, 4, 3, 1);           // 2026@287
        self::assertSame('2027@014', $third->nextQuarterly(3, 1)->formatDate());
        self::assertSame('2026@287', $third->plusNanos(-1)->nextQuarterly(3, 1)->formatDate());
        // from the leap week, into the next year
        self::assertSame('2027@000', Emt::of(2026, 370)->nextQuarterly(1, 1)->formatDate());
        // the last of the quarter
        self::assertSame('2026@360', Emt::of(2026, 346)->nextQuarterly(-1, 4)->formatDate());
    }

    /** Draft 7: SPEC section 3a's moon examples and invariants. */
    public function testMoons(): void
    {
        self::assertSame('moon 13, day 11, 2026', Emt::of(2026, 346)->toWords(WordStyle::Moon));
        self::assertSame('moon 4, day 11, 2026', Emt::of(2026, 94)->toWords(WordStyle::Moon));
        self::assertSame('leap Thursday 2026', Emt::of(2026, 367)->toWords(WordStyle::Moon));
        self::assertNull(Emt::of(2026, 367)->moon());
        self::assertNull(Emt::of(2026, 367)->dayOfMoon());
        self::assertTrue(Emt::parseWords('moon 13, day 28, 2025')->equals(Emt::of(2025, 363)));
        for ($moon = 1; $moon <= 13; ++$moon) {
            $first = Emt::parseWords("moon $moon, day 1, 2026");
            self::assertSame(1, $first->isoWeekday(), "moon $moon begins on a Monday");
            self::assertSame('Saturday', $first->plusDays(12)->weekdayName(), "the 13th of moon $moon");
        }
        self::assertSame(84, Emt::parseWords('moon 4, day 1, 2026')->day());
        foreach (['moon 1, day 1, -0000', 'moon 1, day 1, 1000000000', 'moon 99, day 1, 2026', 'moon 1, day 99, 2026'] as $bad) {
            self::assertNull(Emt::tryParseWords($bad), $bad);
        }
    }
}
