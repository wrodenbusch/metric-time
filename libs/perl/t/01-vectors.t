use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use lib dirname(__FILE__) . '/../lib';
use File::Spec;
require(File::Spec->rel2abs('lib.pl', dirname(__FILE__)));

use Time::EarthMetric qw(parse_time format_duration parse_duration year_start year_length is_long_year);

my $v = load_vectors();

# Section sizes are pinned so that a truncated or partly loaded file cannot pass.
my %expect = (instants => 6576, parse_ok => 29, parse_bad => 41, parse_url_ok => 3, time_ok => 9,
              time_bad => 17, years => 863, plus_years => 9, durations => 9, roundtrip => 407,
              duration_ok => 17, duration_bad => 20, duration_roundtrip => 200, spoken => 1000);
is($v->{spec_version}, '1.0-draft5', 'the vectors are specification 1.0 draft 5');
is(scalar @{ $v->{$_} }, $expect{$_}, "$_ has $expect{$_} cases") for sort keys %expect;

subtest 'instants: every row, field for field' => sub {
    require Math::BigInt;
    my ($int64_max, $int64_min) = map { Math::BigInt->new($_) } '9223372036854775807', '-9223372036854775808';
    my ($bad, $n, $beyond64) = (0, 0, 0);
    for my $r (@{ $v->{instants} }) {
        $n++;
        $beyond64++ if $int64_max->bcmp($r->{unix_ns}) < 0 || $int64_min->bcmp($r->{unix_ns}) > 0;
        my $t = Time::EarthMetric->from_unix_ns($r->{unix_ns});
        my %got = (
            unix_ns   => $t->unix_ns,
            week_year => $t->week_year, day => $t->day, ns_of_day => $t->ns_of_day,
            weekday   => $t->weekday, week => $t->week, quarter => $t->quarter,
            leap_week => $t->leap_week, long_year => $t->long_year, mjd_day => $t->mjd_day,
            date      => $t->date, stamp3 => $t->stamp(3), stamp5 => $t->stamp, stamp9 => $t->stamp(9),
            restricted3 => $t->restricted(3), url3 => $t->url(3), short3 => $t->short,
            time3 => $t->time, time5 => $t->time(5), clock3 => $t->clock, clock5 => $t->clock(5),
            mjd0 => $t->mjd(0), mjd3 => $t->mjd(3), mjd5 => $t->mjd,
        );
        for my $k (sort keys %got) {
            my $want = $r->{$k};
            $want = $want ? 1 : 0 if $k eq 'leap_week' || $k eq 'long_year';
            next if "$got{$k}" eq "$want";
            $bad++;
            diag("unix_ns $r->{unix_ns}: $k is '$got{$k}', expected '$want'") if $bad <= 20;
        }
        # the same instant through the other constructors
        my $f = Time::EarthMetric->from_fields($r->{week_year}, $r->{day}, $r->{ns_of_day});
        $bad++, diag("from_fields differs for $r->{unix_ns}") unless $f == $t && $f->unix_ns eq $r->{unix_ns};
        # spec section 3: parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day
        # 14 or more digits carry a nanosecond exactly; format(parse(s), p) eq s at every precision
        for my $p (14, 18) {
            for my $form ($t->stamp($p), $t->restricted($p), $t->mjd($p)) {
                $bad++, diag("parse('$form') is not exactly $r->{unix_ns}") unless Time::EarthMetric->parse($form) == $t;
            }
        }
        for my $p (11, 12, 13) {
            my ($s1, $m1) = ($t->stamp($p), $t->mjd($p));
            $bad++, diag("format(parse('$s1'), $p) changed") unless Time::EarthMetric->parse($s1)->stamp($p) eq $s1;
            $bad++, diag("format(parse('$m1'), $p) changed") unless Time::EarthMetric->parse($m1)->mjd($p) eq $m1;
            $bad++, diag("parse('$s1') is later than the instant") unless Time::EarthMetric->parse($s1) <= $t;
        }
        for my $form ($t->stamp(9), $t->restricted(9), $t->mjd(9)) {
            my $p = Time::EarthMetric->parse($form);
            my $d = $t->diff_ns($p);
            $bad++, diag("parse('$form') is not within [0, 86400) ns below $r->{unix_ns}: $d")
                unless $d >= 0 && $d < 86_400;
        }
        my $p0 = Time::EarthMetric->parse($r->{date});
        $bad++, diag("parse('$r->{date}') is not the start of the day")
            unless $p0->unix_day == $t->unix_day && $p0->ns_of_day == 0;
        $bad++, diag("parse_url('$r->{url3}') disagrees with parse('$r->{stamp3}')")
            unless Time::EarthMetric->parse_url($r->{url3}) == Time::EarthMetric->parse($r->{stamp3});
    }
    is($n, 6576, 'all 6576 rows were visited, none skipped');
    is($beyond64, 1279, '1279 of them lie outside a signed 64-bit nanosecond count');
    is($bad, 0, 'no mismatches');
};

subtest 'roundtrip (draft 2: parsing returns the earliest nanosecond in the named interval)' => sub {
    my ($bad, $n) = (0, 0);
    for my $r (@{ $v->{roundtrip} }) {
        $n++;
        my $t = Time::EarthMetric->from_unix_ns($r->{unix_ns});
        for my $p (12, 14, 18) {
            my ($stamp, $mjd, $want) = @$r{"stamp$p", "mjd$p", "parsed$p"};
            my %got = (
                "stamp$p"             => $t->stamp($p),
                "mjd$p"               => $t->mjd($p),
                "parse(stamp$p)"      => Time::EarthMetric->parse($stamp)->unix_ns,
                "parse(mjd$p)"        => Time::EarthMetric->parse($mjd)->unix_ns,
                "parse(restricted$p)" => Time::EarthMetric->parse($t->restricted($p))->unix_ns,
                "parse_url(url$p)"    => Time::EarthMetric->parse_url($t->url($p))->unix_ns,
                "format(parse(stamp$p))" => Time::EarthMetric->parse($stamp)->stamp($p),
                "format(parse(mjd$p))"   => Time::EarthMetric->parse($mjd)->mjd($p),
            );
            my %want = ("stamp$p" => $stamp, "mjd$p" => $mjd, "format(parse(stamp$p))" => $stamp, "format(parse(mjd$p))" => $mjd);
            for my $k (sort keys %got) {
                my $w = $want{$k} // $want;
                next if $got{$k} eq $w;
                $bad++;
                diag("unix_ns $r->{unix_ns}: $k is '$got{$k}', expected '$w'") if $bad <= 20;
            }
        }
        $bad++, diag("time18 of $r->{unix_ns} is " . $t->time(18)) unless $t->time(18) eq $r->{time18};
        $bad++, diag("parse_time('$r->{time18}') is not " . $t->ns_of_day) unless parse_time($r->{time18}) == $t->ns_of_day;
    }
    is($n, 407, 'all 407 rows visited');
    is($bad, 0, 'no mismatches');
};

subtest 'parse_ok' => sub {
    for my $c (@{ $v->{parse_ok} }) {
        my $t = eval { Time::EarthMetric->parse($c->{input}) };
        is($t && $t->unix_ns, $c->{unix_ns}, "parse('$c->{input}')");
    }
};

subtest 'parse_bad' => sub {
    for my $s (@{ $v->{parse_bad} }) {
        my $t = eval { Time::EarthMetric->parse($s) };
        (my $shown = $s) =~ s/([^\x20-\x7e])/sprintf('\\x{%x}', ord $1)/ge;
        ok(!defined $t && $@, "parse rejects '$shown'");
    }
};

subtest 'parse_url_ok' => sub {
    for my $c (@{ $v->{parse_url_ok} }) {
        my $t = eval { Time::EarthMetric->parse_url($c->{input}) };
        is($t && $t->unix_ns, $c->{unix_ns}, "parse_url('$c->{input}')");
    }
};

subtest 'time_ok' => sub {
    for my $c (@{ $v->{time_ok} }) {
        is(eval { parse_time($c->{input}) }, $c->{ns_of_day}, "parse_time('$c->{input}')");
        is(eval { Time::EarthMetric->parse_time($c->{input}) }, $c->{ns_of_day}, '... and as a class method');
    }
};

subtest 'time_bad' => sub {
    for my $s (@{ $v->{time_bad} }) {
        my $r = eval { parse_time($s) };
        ok(!defined $r && $@, "parse_time rejects '$s'");
    }
};

subtest 'years' => sub {
    my $bad = 0;
    for my $y (@{ $v->{years} }) {
        $bad++ unless year_start($y->{week_year}) == $y->{start_unix_day}
            && year_length($y->{week_year}) == $y->{length}
            && is_long_year($y->{week_year}) == ($y->{length} == 371 ? 1 : 0);
    }
    is($bad, 0, 'all 863 year starts and lengths');
};

subtest 'plus_years' => sub {
    for my $c (@{ $v->{plus_years} }) {
        my $t = Time::EarthMetric->from_fields($c->{week_year}, $c->{day}, 12_345);
        my $u = $t->plus_years($c->{years});
        is_deeply([$u->week_year, $u->day, $u->ns_of_day], [$c->{result_week_year}, $c->{result_day}, 12_345],
            "$c->{week_year}\@$c->{day} + $c->{years} years");
        my $strict = eval { $t->plus_years($c->{years}, overflow => 'error') };
        if ($c->{clamped}) { ok(!defined $strict && $@ =~ /no such day/, '... dies in error mode') }
        else               { ok($strict && $strict == $u, '... same in error mode') }
    }
};

subtest 'durations' => sub {
    require Math::BigInt;
    for my $c (@{ $v->{durations} }) {
        my %got = (d3 => format_duration($c->{ns}), d6 => format_duration($c->{ns}, 'd', 6),
                   md1 => format_duration($c->{ns}, 'md', 1), md0 => format_duration($c->{ns}, 'md', 0),
                   ud0 => format_duration($c->{ns}, 'ud', 0));
        is($got{$_}, $c->{$_}, "$c->{ns} ns as $_") for sort keys %got;
        # the Math::BigInt path must agree with the native path
        my $big = Math::BigInt->new($c->{ns});
        is(format_duration($big, 'd', 6), $c->{d6}, '... d6 via Math::BigInt');
        is(format_duration($big, 'md', 1), $c->{md1}, '... md1 via Math::BigInt');
        is(format_duration($big, 'ud', 0), $c->{ud0}, '... ud0 via Math::BigInt');
    }
};

subtest 'duration_ok' => sub {
    for my $c (@{ $v->{duration_ok} }) {
        (my $shown = $c->{input}) =~ s/\x{b5}/u+00b5 /;
        my $got = eval { parse_duration($c->{input}) };
        is(defined $got ? "$got" : undef, $c->{ns}, "parse_duration('$shown')");
        is(eval { '' . Time::EarthMetric->parse_duration($c->{input}) }, $c->{ns}, '... and as a class method');
        ok(!ref $got || length($c->{ns}) > 18, '... a native integer unless it needs more than 18 digits');
    }
    my $bytes = "10\xc2\xb5d";
    is(parse_duration($bytes), 864_000_000, 'the micro sign is also accepted as UTF-8 bytes');
};

subtest 'duration_bad' => sub {
    for my $s (@{ $v->{duration_bad} }) {
        my $r = eval { parse_duration($s) };
        (my $shown = $s) =~ s/([^\x20-\x7e])/sprintf('\\x{%x}', ord $1)/ge;
        ok(!defined $r && $@, "parse_duration rejects '$shown'");
    }
    ok(!defined eval { parse_duration(undef) }, 'parse_duration rejects undef');
    ok(!defined eval { parse_duration("1d\n") }, 'parse_duration rejects a trailing newline');
};

subtest 'duration_roundtrip (draft 5: the earliest rule on the magnitude)' => sub {
    my ($bad, $n) = (0, 0);
    my %form = (d18 => ['d', 18], d14 => ['d', 14], md15 => ['md', 15], ud12 => ['ud', 12], d6 => ['d', 6]);
    for my $r (@{ $v->{duration_roundtrip} }) {
        $n++;
        for my $k (sort keys %form) {
            my ($unit, $p) = @{ $form{$k} };
            my %got = (
                "format $k"        => format_duration($r->{ns}, $unit, $p),
                "parse $k"         => '' . parse_duration($r->{$k}),
                "format(parse) $k" => format_duration(parse_duration($r->{$k}), $unit, $p),
            );
            my %want = ("format $k" => $r->{$k}, "parse $k" => $r->{"parsed_$k"}, "format(parse) $k" => $r->{$k});
            for my $c (sort keys %got) {
                next if $got{$c} eq $want{$c};
                $bad++;
                diag("ns $r->{ns}: $c is '$got{$c}', expected '$want{$c}'") if $bad <= 20;
            }
        }
        for my $k (qw(d18 d14 md15 ud12)) {
            $bad++, diag("parsed_$k of $r->{ns} is not the original") unless $r->{"parsed_$k"} eq $r->{ns};
        }
    }
    is($n, 200, 'all 200 rows visited');
    is($bad, 0, 'no mismatches');
    for my $c (@{ $v->{durations} }) {
        is('' . parse_duration(format_duration($c->{ns}, 'd', 14)), $c->{ns}, "$c->{ns} ns survives 14 digits of a day");
    }
};

subtest 'spoken' => sub {
    my $bad = 0;
    for my $r (@{ $v->{spoken} }) {
        my $got = Time::EarthMetric::spoken($r->{millidays});
        $bad++, diag("spoken($r->{millidays}) is '$got', expected '$r->{text}'") unless $got eq $r->{text};
    }
    is($bad, 0, 'all 1000 spoken forms');
    is(Time::EarthMetric->parse('2026@346.534999')->spoken, 'five thirty-four E M T', 'as a method: truncated, never rounded');
    ok(!defined eval { Time::EarthMetric::spoken($_) }, "spoken refuses '$_'") for -1, 1000, '5.5', 'abc';
};

done_testing;
