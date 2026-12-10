<?php

declare(strict_types=1);

namespace EarthMetricTime\Tests;

use EarthMetricTime\Emt;
use PHPUnit\Framework\TestCase;

/**
 * SPEC section 4: a stamp has the shape of an e-mail address and of user@host. These tests pin
 * what PHP's own validators do with one, so a change in PHP's behaviour is noticed.
 */
final class GuardTest extends TestCase
{
    private const STAMPS = ['2026@346.534', '2026@046.534', '2026@100.5', '2026@346', '-0044@100.25', '10000@000.1'];

    public function testPhpDoesNotClassifyAStampAsEmailUrlHostOrIp(): void
    {
        foreach (self::STAMPS as $s) {
            self::assertTrue(Emt::isStamp($s), $s);
            self::assertFalse(filter_var($s, FILTER_VALIDATE_EMAIL), "$s validated as an e-mail address");
            self::assertFalse(filter_var($s, FILTER_VALIDATE_EMAIL, FILTER_FLAG_EMAIL_UNICODE), "$s validated as an e-mail address (unicode)");
            self::assertFalse(filter_var($s, FILTER_VALIDATE_URL), "$s validated as a URL");
            self::assertFalse(filter_var($s, FILTER_VALIDATE_DOMAIN, FILTER_FLAG_HOSTNAME), "$s validated as a host name");
            self::assertFalse(filter_var($s, FILTER_VALIDATE_IP), "$s validated as an IP address");
        }
    }

    /**
     * The hazard is real, not hypothetical: straight after "//" PHP accepts the stamp as
     * credentials and a host. This test documents that; never build such a URL.
     */
    public function testAStampAfterTheSlashesIsReadAsUserAtHost(): void
    {
        $bad = 'http://2026@046.534/';
        self::assertSame($bad, filter_var($bad, FILTER_VALIDATE_URL), 'PHP considers this a valid URL');
        $parts = parse_url($bad);
        self::assertSame('2026', $parts['user']);
        self::assertSame('046.534', $parts['host']);
    }

    public function testTheUrlHelperIsSafeInPathAndQuery(): void
    {
        $e = Emt::parse('2026@346.534');
        self::assertSame('2026%40346.534', $e->formatUrl(3));
        self::assertSame(rawurlencode($e->format(3)), $e->formatUrl(3), 'same bytes as rawurlencode()');
        $url = 'https://example.com/at/' . $e->formatUrl(3) . '?t=' . $e->formatUrl(3);
        self::assertSame($url, filter_var($url, FILTER_VALIDATE_URL));
        $parts = parse_url($url);
        self::assertSame('example.com', $parts['host']);
        self::assertArrayNotHasKey('user', $parts);
        self::assertTrue(Emt::parseUrl(basename($parts['path']))->equals($e));
        parse_str($parts['query'], $q);
        self::assertTrue(Emt::parse($q['t'])->equals($e), 'PHP decodes %40 in the query for us');
        foreach (VectorsTest::vectors()['instants'] as $r) {
            self::assertSame($r['url3'], rawurlencode($r['stamp3']));
        }
    }

    public function testRestrictedFormIsAValidDnsLabelAndContainerTag(): void
    {
        $r = Emt::parse('2026@346.534')->formatRestricted(0);
        self::assertSame('2026emt346', $r);
        self::assertSame(1, preg_match('/\A[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\z/', $r));
        self::assertSame(1, preg_match('/\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}\z/', Emt::parse('2026@346.534')->formatRestricted(3)));
    }
}
