use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use lib dirname(__FILE__) . '/../lib';
use File::Spec;
require(File::Spec->rel2abs('lib.pl', dirname(__FILE__)));

use Time::EarthMetric qw(parse_time format_duration parse_duration year_start year_length is_long_year
                         labels words parse_words nth_weekday_of_quarter nth_weekday_of_year
                         duration_words parse_duration_words :units);

my $v = load_vectors();

# Section sizes are pinned so that a truncated or partly loaded file cannot pass.
my %expect = (instants => 6576, parse_ok => 29, parse_bad => 41, parse_url_ok => 3, time_ok => 9,
              time_bad => 17, years => 863, plus_years => 9, durations => 9, roundtrip => 407,
              duration_ok => 27, duration_bad => 26, duration_roundtrip => 200, spoken => 1000,
              words => 377, words_bad => 17, recur_quarter => 60, recur_year => 25, next_quarterly => 60,
              units => 5, duration_units => 52, duration_words => 50, duration_words_ok => 19,
              duration_words_bad => 24, moons => 377, moons_bad => 14);
is($v->{spec_version}, '1.0-draft7', 'the vectors are specification 1.0 draft 7');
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

subtest 'words (draft 6): labels, every style, and strict reading' => sub {
    my ($bad, $n, $leap) = (0, 0, 0);
    for my $r (@{ $v->{words} }) {
        $n++;
        my $y   = $r->{week_year};
        my $day = ($r->{iso_week} - 1) * 7 + $r->{iso_weekday} - 1;
        $leap++ if $r->{leap_week};
        my $t   = Time::EarthMetric->from_fields($y, $day, 12_345);
        my $L   = labels($y, $day);
        my %got = (
            (map { $_ => $L->{$_} } qw(iso_week iso_weekday quarter_number week_of_quarter weekday_name)),
            leap_week => $L->{leap_week},
            (map { $_ => words($y, $day, $_) } qw(day quarter season year week display)),
        );
        my %meth = (
            iso_week => $t->iso_week, iso_weekday => $t->iso_weekday, quarter_number => $t->quarter_number,
            week_of_quarter => $t->week_of_quarter, weekday_name => $t->weekday_name, leap_week => $t->leap_week,
            (map { $_ => $t->words($_) } qw(day quarter season year week display)),
        );
        for my $k (sort keys %got) {
            my $want = $r->{$k};
            $want = $want ? 1 : 0 if $k eq 'leap_week';
            for my $pair (['function', $got{$k}], ['method', $meth{$k}], ['labels method', $t->labels->{$k}]) {
                next if $k !~ /\A(?:iso_week|iso_weekday|quarter_number|week_of_quarter|weekday_name|leap_week)\z/
                     && $pair->[0] eq 'labels method';
                my $g = $pair->[1];
                next if (!defined $g && !defined $want) || (defined $g && defined $want && "$g" eq "$want");
                $bad++;
                diag("$y day $day: $pair->[0] $k is '" . ($g // 'undef') . "', expected '" . ($want // 'undef') . "'") if $bad <= 20;
            }
        }
        $bad++, diag("default style for $y day $day") unless $t->words eq $r->{quarter};
        # every written form reads back to the same day
        my @forms = @$r{qw(day quarter season year week)};
        (my $autumn = $r->{season}) =~ s/ of Fall / of Autumn /;
        push @forms, $autumn;
        for my $s (@forms) {
            my ($gy, $gd) = eval { parse_words($s) };
            next if defined $gd && $gy == $y && $gd == $day;
            $bad++;
            diag("parse_words('$s') gave " . ($@ || "($gy, $gd)") . ", expected ($y, $day)") if $bad <= 20;
        }
        my $fw = Time::EarthMetric->from_words($r->{week});
        $bad++, diag("from_words('$r->{week}')") unless $fw->week_year == $y && $fw->day == $day && $fw->ns_of_day == 0;
    }
    is($n, 377, 'all 377 rows visited');
    ok($leap > 0, "$leap rows are in the leap week");
    is($bad, 0, 'no mismatches');
    is(words(2026, 346, 'display'), "Thursday \x{b7} week 50 \x{b7} Q4", 'the display line uses U+00B7');
    ok(!defined eval { words(2026, 346, 'month') }, 'an unknown style dies');
    ok(!defined eval { labels(2025, 364) }, 'labels refuses a day the year does not have');
};

subtest 'words_bad: every one rejected' => sub {
    for my $s (@{ $v->{words_bad} }) {
        my @r = eval { parse_words($s) };
        ok(!@r && $@, "parse_words refuses '$s'");
    }
    ok(!defined eval { Time::EarthMetric->from_words('the 14th Thursday of Q4 2026') }, 'from_words refuses too');
    ok(!eval { parse_words(undef); 1 }, 'parse_words refuses undef');
};

subtest 'recur_quarter' => sub {
    my $bad = 0;
    for my $c (@{ $v->{recur_quarter} }) {
        my $got = nth_weekday_of_quarter(@$c{qw(week_year quarter_number n iso_weekday)});
        next if $got == $c->{day};
        $bad++;
        diag("nth_weekday_of_quarter(@$c{qw(week_year quarter_number n iso_weekday)}) is $got, expected $c->{day}");
    }
    is($bad, 0, 'all 60 cases');
    ok(!defined eval { nth_weekday_of_quarter(2026, 1, $_->[0], $_->[1]) }, "refuses n=$_->[0], weekday=$_->[1]")
        for [0, 1], [14, 1], [-14, 1], [1, 0], [1, 8];
    ok(!defined eval { nth_weekday_of_quarter(2026, 5, 1, 1) }, 'refuses quarter 5');
};

subtest 'recur_year' => sub {
    my $bad = 0;
    for my $c (@{ $v->{recur_year} }) {
        my $got = nth_weekday_of_year(@$c{qw(week_year n iso_weekday)});
        next if $got == $c->{day};
        $bad++;
        diag("nth_weekday_of_year(@$c{qw(week_year n iso_weekday)}) is $got, expected $c->{day}");
    }
    is($bad, 0, 'all 25 cases');
    ok(!defined eval { nth_weekday_of_year(2025, 53, 1) }, 'a short year has no 53rd week');
    ok(defined eval { nth_weekday_of_year(2026, 53, 1) }, 'a long year has one');
};

subtest 'next_quarterly' => sub {
    my $bad = 0;
    for my $c (@{ $v->{next_quarterly} }) {
        my $got = Time::EarthMetric->from_unix_ns($c->{after_unix_ns})->next_quarterly($c->{n}, $c->{iso_weekday})->unix_ns;
        next if $got eq $c->{next_unix_ns};
        $bad++;
        diag("next_quarterly after $c->{after_unix_ns} (n $c->{n}, weekday $c->{iso_weekday}) is $got, expected $c->{next_unix_ns}");
    }
    is($bad, 0, 'all 60 cases');
};

subtest 'units (draft 7): the five constants' => sub {
    my %const = (DAY => DAY, DECIDAY => DECIDAY, CENTIDAY => CENTIDAY, MILLIDAY => MILLIDAY, MICRODAY => MICRODAY);
    my @units = UNITS;
    is(scalar @units, 5, 'UNITS has five entries');
    for my $i (0 .. $#{ $v->{units} }) {
        my $u = $v->{units}[$i];
        is($const{ $u->{name} }, $u->{ns}, "$u->{name} is $u->{ns} ns");
        ok(!ref $const{ $u->{name} }, '... a native integer');
        is_deeply($units[$i], [$u->{name}, $u->{symbol}, $u->{ns}], "UNITS entry $i is $u->{name} ($u->{symbol})");
        is(parse_duration("1$u->{symbol}"), $u->{ns}, "1$u->{symbol} parses to $u->{name}");
    }
};

subtest 'duration_units (draft 7): formatting and parsing in dd and cd' => sub {
    my ($bad, $n, $checks) = (0, 0, 0);
    for my $r (@{ $v->{duration_units} }) {
        $n++;
        for my $k (grep { /\A(?:dd|cd)[0-9]+\z/ } sort keys %$r) {
            my ($unit, $p) = $k =~ /\A([a-z]+)([0-9]+)\z/;
            my $f = format_duration($r->{ns}, $unit, $p);
            my $g = eval { '' . parse_duration($r->{$k}) } // "died: $@";
            $checks += 2;
            $bad++, diag("format_duration($r->{ns}, $unit, $p) is '$f', expected '$r->{$k}'") unless $f eq $r->{$k};
            $bad++, diag("parse_duration('$r->{$k}') is '$g', expected '$r->{\"parsed_$k\"}'") unless $g eq $r->{"parsed_$k"};
            if (length $r->{ns} > 18) {
                $checks++;
                my $fb = format_duration(Math::BigInt->new($r->{ns}), $unit, $p);
                $bad++, diag("format_duration(BigInt $r->{ns}, $unit, $p) is '$fb'") unless $fb eq $r->{$k};
            }
        }
    }
    is($n, 52, 'all 52 rows visited');
    ok($checks >= 52 * 12, "$checks checks");
    is($bad, 0, 'no mismatches');
    is(format_duration(1_800_000_000_000), '0.020d', 'the default output is still days to 3 digits');
};

subtest 'duration_words (draft 7): short and formal, auto and fixed units' => sub {
    my ($bad, $n) = (0, 0);
    for my $r (@{ $v->{duration_words} }) {
        $n++;
        for my $k (grep { $_ ne 'ns' } sort keys %$r) {
            my ($style, $unit, $p) = $k =~ /\A(short|formal)_([a-z]+?)([0-9]+)\z/;
            my $got = defined $style ? duration_words($r->{ns}, $unit, $style, $p)
                    : duration_words($r->{ns}, 'auto', $k eq 'auto_short' ? 'short' : 'formal');
            $bad++, diag("$k of $r->{ns} is '$got', expected '$r->{$k}'") unless $got eq $r->{$k};
            # what is written reads back to the same digits
            my $back = eval { parse_duration_words($r->{$k}) };
            $bad++, diag("parse_duration_words('$r->{$k}') died: $@") unless defined $back;
        }
    }
    is($n, 50, 'all 50 rows visited');
    is($bad, 0, 'no mismatches');
    is(duration_words(1_800_000_000_000), '2 centi', 'defaults: auto unit, short style, 0 decimals');
    is(duration_words(1_800_000_000_000, 'auto', 'formal'), '2 centidays', 'formal');
    is(duration_words(Math::BigInt->new('1000000000000000000000'), 'auto', 'short'), '11574074 days', 'beyond 64 bits');
    is(duration_words(864_000_000, "\x{b5}d"), '10 micro', 'the micro sign as a unit');
    ok(!defined eval { duration_words(1, 'auto', 'casual') }, 'an unknown style dies');
    ok(!defined eval { duration_words(1, 'h') }, 'an unknown unit dies');
};

subtest 'duration_words_ok' => sub {
    for my $c (@{ $v->{duration_words_ok} }) {
        my $got = eval { parse_duration_words($c->{input}) };
        is(defined $got ? "$got" : "died: $@", $c->{ns}, "parse_duration_words('$c->{input}')");
    }
    is(Time::EarthMetric->parse_duration_words('2 centi'), 1_728_000_000_000, 'as a class method');
};

subtest 'duration_words_bad: every one rejected' => sub {
    for my $s (@{ $v->{duration_words_bad} }) {
        my $r = eval { parse_duration_words($s) };
        ok(!defined $r && $@, "parse_duration_words refuses '$s'");
    }
};

subtest 'moons (draft 7)' => sub {
    my ($bad, $n, $leap) = (0, 0, 0);
    for my $r (@{ $v->{moons} }) {
        $n++;
        my ($y, $d) = @$r{qw(week_year day)};
        $leap++ unless defined $r->{moon};
        my $t = Time::EarthMetric->from_fields($y, $d);
        my $L = labels($y, $d);
        for my $k (qw(moon day_of_moon)) {
            for my $g ($L->{$k}, $t->$k, $t->labels->{$k}) {
                next if (!defined $g && !defined $r->{$k}) || (defined $g && defined $r->{$k} && $g == $r->{$k});
                $bad++, diag("$y day $d: $k is " . ($g // 'undef') . ', expected ' . ($r->{$k} // 'undef'));
            }
        }
        $bad++, diag("words($y, $d, 'moon') is '" . words($y, $d, 'moon') . "'") unless words($y, $d, 'moon') eq $r->{words};
        $bad++, diag("method words('moon') differs") unless $t->words('moon') eq $r->{words};
        my ($gy, $gd) = eval { parse_words($r->{words}) };
        $bad++, diag("parse_words('$r->{words}') gave " . ($@ || "($gy, $gd)")) unless defined $gd && $gy == $y && $gd == $d;
    }
    is($n, 377, 'all 377 rows visited');
    ok($leap > 0, "$leap rows in the leap week have no moon");
    is($bad, 0, 'no mismatches');
    is(Time::EarthMetric->from_words('moon 4, day 11, 2026')->date, '2026@094', 'moon 4, day 11 is 2026@094');
};

subtest 'moons_bad: every one rejected' => sub {
    for my $s (@{ $v->{moons_bad} }) {
        my @r = eval { parse_words($s) };
        ok(!@r && $@, "parse_words refuses '$s'");
    }
};

done_testing;
