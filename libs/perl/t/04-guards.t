use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use lib dirname(__FILE__) . '/../lib';

use Time::EarthMetric qw(looks_like_stamp);

# SPEC section 4: a stamp has the shape of an e-mail address.
my @stamps = ('2026@346.534', '2026@046.534', '2026@100.5');

ok(looks_like_stamp($_), "looks_like_stamp recognises $_") for @stamps;
ok(!looks_like_stamp($_), "looks_like_stamp does not claim $_")
    for 'user@example.com', '2026@example.com', 'a@346.534', '2026@346.534.com', '@346.534', '2026emt346.534';

subtest 'Email::Valid' => sub {
    plan skip_all => 'Email::Valid is not installed' unless eval { require Email::Valid; 1 };
    # FINDING, pinned so that a change is noticed: Email::Valid's default (RFC 822 syntax only)
    # ACCEPTS every stamp as an address. This distribution ships no validator of its own, so the
    # guard it offers is looks_like_stamp(): test for a stamp BEFORE asking Email::Valid.
    for my $s (@stamps) {
        ok(defined Email::Valid->address($s), "HAZARD: Email::Valid->address accepts $s");
        ok(!(!looks_like_stamp($s) && Email::Valid->address($s)), "... but the guarded check rejects $s");
    }
    # With a top-level-domain check the numeric 'domain' is refused, when Net::Domain::TLD is available.
    SKIP: {
        skip 'Net::Domain::TLD is not installed', scalar @stamps unless eval { require Net::Domain::TLD; 1 };
        ok(!defined Email::Valid->address(-address => $_, -tldcheck => 1), "Email::Valid with -tldcheck rejects $_")
            for @stamps;
    }
};

done_testing;
