use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use lib dirname(__FILE__) . '/../lib';

use File::Spec;
use Time::EarthMetric qw(parse_time format_time_of_day format_duration looks_like_stamp year_start year_length);

my $t = Time::EarthMetric->parse('2026@346.534');

ok(!Time::EarthMetric->can('year'), 'there is no bare year accessor');
is($t->week_year, 2026, 'week_year');
is("$t", '2026@346.53400', 'stringifies as a five-digit stamp');
is($t->unix_ns, '1796906937600000000', 'unix_ns is a decimal string');
is($t->epoch, 1796906937, 'epoch floors to the second');
is($t->nanosecond, 600_000_000, 'nanosecond');
is($t->epoch_ms, 1796906937600, 'epoch_ms');
# beyond 64 bits epoch_ms was a float (3.15570141216864e+19); it is now an exact Math::BigInt
is(Time::EarthMetric->parse('999999999@363.99999999999999')->epoch_ms . '', '31556889832953599999', 'epoch_ms beyond 64 bits is exact');
is(Time::EarthMetric->parse('-999999999@000')->epoch_ms . '', '-31557014135596800000', 'epoch_ms far before 1970 is exact');
isa_ok(Time::EarthMetric->parse('-999999999@000')->epoch_ms, 'Math::BigInt', 'epoch_ms beyond 64 bits');
is(Time::EarthMetric->from_epoch_ms(-1)->epoch_ms, -1, 'epoch_ms floors before 1970');
is($t->iso_week, 50, 'iso_week');
is($t->iso_weekday, 4, 'iso_weekday');
is_deeply($t->fields, { week_year => 2026, day => 346, ns_of_day => 46_137_600_000_000, weekday => 3, week => 49,
    quarter => 3, leap_week => 0, long_year => 1, mjd_day => 61384 }, 'fields');

# 1 January 2027 is still week-year 2026
is(Time::EarthMetric->from_epoch(1798761600)->date, '2026@368', '2027-01-01 is 2026@368');

# constructors agree
ok(Time::EarthMetric->from_epoch(1796906937, 600_000_000) == $t, 'from_epoch');
ok(Time::EarthMetric->from_epoch_ms(1796906937600) == $t, 'from_epoch_ms');
ok(Time::EarthMetric->from_unix_day(20797, 46_137_600_000_000) == $t, 'from_unix_day');
ok(Time::EarthMetric->from_mjd_day(61384, 46_137_600_000_000) == $t, 'from_mjd_day');
ok(Time::EarthMetric->from_unix_ns(Math::BigInt->new('1796906937600000000')) == $t, 'from_unix_ns(Math::BigInt)')
    if eval { require Math::BigInt; 1 };
is(Time::EarthMetric->from_epoch(-1, 999_999_999)->unix_ns, '-1', 'negative instants floor');
is(Time::EarthMetric->from_epoch_ms(-1)->unix_ns, '-1000000', 'negative milliseconds floor');

# no floats, no nonsense
for my $bad (1.5, '1e3', 'abc', '', undef, ' 1', "1\n", '0x10', '1.0') {
    my $shown = defined $bad ? $bad : 'undef';
    $shown =~ s/\n/\\n/;
    ok(!defined eval { Time::EarthMetric->from_unix_ns($bad) }, "from_unix_ns refuses '$shown'");
}
ok(!defined eval { Time::EarthMetric->from_epoch(1.5) }, 'from_epoch refuses a fractional epoch');
ok(!defined eval { Time::EarthMetric->from_fields(2025, 364) }, 'from_fields refuses day 364 of a short year');
ok(!defined eval { Time::EarthMetric->from_fields(2026, 0, 86_400_000_000_000) }, 'from_fields refuses a full day of ns');
ok(!defined eval { Time::EarthMetric->from_fields(2026, -1) }, 'from_fields refuses a negative day');
ok(!defined eval { Time::EarthMetric->parse(undef) }, 'parse refuses undef');
ok(!defined eval { Time::EarthMetric->parse('1234567890@000') }, 'parse refuses a ten-digit year (documented limit)');
ok(defined eval { Time::EarthMetric->parse('999999999@000') }, 'parse accepts a nine-digit year');
ok(defined eval { Time::EarthMetric->parse('-999999999@000') }, 'parse accepts a negative nine-digit year');

# precision limits
ok(!defined eval { $t->stamp(19) }, 'stamp precision above 18 dies');
ok(!defined eval { $t->stamp(-1) }, 'negative precision dies');
ok(!defined eval { $t->time(2) }, 'a time alone needs three digits');
ok(!defined eval { $t->clock(0) }, 'a clock face needs one digit');
is($t->stamp(0), '2026@346', 'stamp(0) is the date');
is($t->short(0), '@346', 'short(0)');
is($t->stamp(18), '2026@346.534000000000000000', '18 digits');
is(Time::EarthMetric->from_unix_ns('1796947199999999999')->stamp(18), '2026@346.999999999999988425', 'truncated at 18 digits');
is(Time::EarthMetric->from_unix_ns('1796947199999999999')->time(18), '999.999999999988425emt', 'time at 18 digits');
is(format_time_of_day(46_147_968_000_000, 5), '534.12emt', 'format_time_of_day');
is(parse_time('534.12emt'), 46_147_968_000_000, 'parse_time');

# MJD on the negative side, including carries in the complement
is(Time::EarthMetric->parse('mjd-0.75')->mjd(3), 'mjd-0.750', 'mjd-0.750 (the specification example)');
is(Time::EarthMetric->parse('mjd-0.75')->unix_ns, '-3506781600000000000', '... is 06:00 on 1858-11-16');
is(Time::EarthMetric->parse('mjd-1')->mjd(3), 'mjd-1.000', 'mjd-1.000');
is(Time::EarthMetric->parse('mjd-1')->plus_ns(-1)->mjd(3), 'mjd-1.001', 'one nanosecond earlier floors away from zero');
is(Time::EarthMetric->parse('mjd-1')->plus_ns(1)->mjd(3), 'mjd-1.000', 'one nanosecond later still floors to -1.000');
is(Time::EarthMetric->parse('mjd-1')->plus_ns(1)->mjd(0), 'mjd-1', '... and to -1');
is(Time::EarthMetric->parse('mjd0')->plus_ns(-1)->mjd(0), 'mjd-1', 'just before MJD 0');
is(Time::EarthMetric->parse('mjd-0.000000000000000001')->unix_ns, '-3506716800000000001', 'a tiny negative MJD floors to -1 ns');
is(Time::EarthMetric->parse('mjd-0.74999999999999')->unix_ns, '-3506781599999999999', 'earliest nanosecond inside a negative MJD interval');
is(Time::EarthMetric->parse('2026@346.193999999999')->unix_ns, '1796877561599999914', '12 digits: the earliest nanosecond inside the interval, not the floor of its start');
is(Time::EarthMetric->parse('2026@346.000000000000000001')->unix_ns, '1796860800000000000', 'an interval holding no nanosecond gives the floor of its start');
is(parse_time('999.999999999988425emt'), 86_399_999_999_999, 'parse_time follows the same rule');
is(Time::EarthMetric->parse('mjd-12.000000000000000000')->mjd(1), 'mjd-12.0', 'negative with a zero fraction');

# arithmetic
is($t->plus_days(1)->date, '2026@347', 'plus_days');
is($t->plus_weeks(-1)->date, '2026@339', 'plus_weeks');
is($t->plus_days(30)->date, '2027@005', 'plus_days across the year end');
is($t->plus_ns(86_400_000_000_000 - 46_137_600_000_000)->stamp(3), '2026@347.000', 'plus_ns carries into the day');
is($t->plus_ns(-46_137_600_000_001)->stamp(3), '2026@345.999', 'plus_ns borrows from the day');
is($t->plus_ns('1000000000000000000000')->unix_ns, '1001796906937600000000', 'plus_ns with a value beyond 64 bits');
is($t->plus_days(1)->diff_ns($t), 86_400_000_000_000, 'diff_ns');
is($t->diff_ns($t->plus_days(1)), -86_400_000_000_000, 'diff_ns negative');
is(Time::EarthMetric->parse('9999@000')->diff_ns(Time::EarthMetric->parse('0000@000')) . '',
   '315538070400000000000', 'diff_ns beyond 64 bits is a Math::BigInt');
ok($t->plus_days(1) > $t && $t < $t->plus_ns(1) && $t == $t->plus_ns(0) && $t != $t->plus_ns(1), 'comparison operators');
is_deeply([map { $_->date } sort { $a <=> $b } $t->plus_days(2), $t, $t->plus_days(1)],
          ['2026@346', '2026@347', '2026@348'], 'sorts with <=>');
ok(!defined eval { $t == 5 }, 'comparing with a plain number dies');
ok(!defined eval { $t->plus_years(1, overflow => 'wrap') }, 'unknown overflow mode dies');
ok(!defined eval { $t->plus_days(1.5) }, 'plus_days refuses a fraction');

# immutability: arithmetic returns new objects
my $before = $t->unix_ns;
$t->plus_days(5); $t->plus_years(3); $t->plus_ns(7);
is($t->unix_ns, $before, 'the original is unchanged');

# durations
is(format_duration(5_400_000_000_000, "\x{b5}d", 0), '62500ud', 'the micro sign is accepted and written as ud');
is(format_duration('-1', 'd', 3), '0.000d', 'no negative zero');
is(format_duration('1000000000000000000000', 'd', 3), '11574074.074d', 'a duration beyond 64 bits');
is(format_duration('9223372036854775807', 'ud', 2), format_duration(Math::BigInt->new('9223372036854775807'), 'ud', 2),
   'the largest 64-bit value takes the Math::BigInt path');
is(Time::EarthMetric->format_duration(5_400_000_000_000, 'md', 1), '62.5md', 'format_duration as a class method');
ok(!defined eval { format_duration(1, 'hd') }, 'unknown unit dies');
ok(!defined eval { format_duration(1.5) }, 'a fractional duration dies');

# now() only reads the clock
my $now = Time::EarthMetric->now;
ok(abs($now->epoch - CORE::time()) <= 2, 'now() agrees with the system clock');

ok(looks_like_stamp('2026@346.534') && !looks_like_stamp('someone@example.com') && !looks_like_stamp("2026\@346\n"),
   'looks_like_stamp');

# --- regressions from the 2026-12-10 pre-release review ---

# S1: every instant that can be constructed can be formatted (the limits follow the week-year range)
{
    my $max   = Time::EarthMetric->from_unix_day(year_start(999_999_999) + year_length(999_999_999) - 1, 86_399_999_999_999);
    is($max->date, '999999999@' . sprintf('%03d', year_length(999_999_999) - 1), 'the last constructible day formats');
    ok(!defined eval { $max->plus_ns(1) }, 'one nanosecond later is refused');
    ok(!defined eval { Time::EarthMetric->from_unix_day(365_249_999_999) }, 'a day past week-year 999999999 is refused (it used to construct and then fail to stamp)');
    ok(!defined eval { Time::EarthMetric->parse('999999999@363')->plus_days(400) }, 'plus_days past the last week-year dies instead of making an unformattable instant');
    my $min = Time::EarthMetric->from_unix_day(year_start(-999_999_999));
    is($min->date, '-999999999@000', 'the first constructible day formats');
    ok(!defined eval { $min->plus_ns(-1) }, 'one nanosecond earlier is refused');
    ok(!defined eval { Time::EarthMetric->from_epoch(86_400 * (year_start(-999_999_999) - 1)) }, 'from_epoch respects the lower limit');
}

# S2: string comparison works on the stamp; numeric comparison orders instants
is($t, '2026@346.53400', 'Test::More is() against a stamp string');
ok($t eq '2026@346.53400' && '2026@346.53400' eq $t && $t ne '2026@346.534', 'eq / ne compare stamp strings');
is_deeply([grep { $_ eq '2026@346.53400' } ($t, $t->plus_days(1))], [$t], 'grep with eq');
ok(Time::EarthMetric->parse('2026@346.534001') eq $t && Time::EarthMetric->parse('2026@346.534001') != $t,
   'eq compares the five-digit strings, == compares instants');

# S3: the SYNOPSIS example prints what its comments say
{
    my $s = Time::EarthMetric->from_epoch(1796906937, 600_000_000);
    is($s->stamp(3), '2026@346.534', 'SYNOPSIS stamp');
    is($s->time, '534emt', 'SYNOPSIS time');
    is($s->words('display'), "Thursday \x{b7} week 50 \x{b7} Q4", 'SYNOPSIS display');
    is($s->words, 'the 11th Thursday of Q4 2026', 'SYNOPSIS words');
    is(Time::EarthMetric->from_epoch(1796906937)->stamp(3), '2026@346.533', 'the whole second alone is .533 (the old SYNOPSIS was wrong)');
}

# S4: format_duration refuses what from_unix_ns refuses
for my $bad ('0x10', ' 5', "5\n", '+5', '1_000', '1e3', 'abc', '', undef) {
    my $shown = defined $bad ? $bad : 'undef';
    $shown =~ s/\n/\\n/;
    ok(!defined eval { format_duration($bad) }, "format_duration refuses '$shown'");
}
is(format_duration('-100000000000000000000', 'd', 2), '-1157407.40d', 'a long decimal string still formats');

# nit: plus_weeks with a huge count says the instant is out of range
eval { $t->plus_weeks('999999999999999999') };
like($@, qr/instant out of range/, 'plus_weeks overflow is reported as out of range');

# S5: one version scheme, the same in all three modules
is($Time::EarthMetric::VERSION, '0.1', 'decimal version 0.1');
require Time::EarthMetric::TimePiece;
is($Time::EarthMetric::TimePiece::VERSION, $Time::EarthMetric::VERSION, 'TimePiece version in sync');
{
    open my $fh, '<', File::Spec->catfile(dirname(__FILE__), '..', 'lib', 'Time', 'EarthMetric', 'DateTime.pm') or die $!;
    my ($v) = map { /\$VERSION = '([^']+)'/ ? $1 : () } <$fh>;
    is($v, $Time::EarthMetric::VERSION, 'DateTime adapter version in sync');
}

# draft 6: the 1-based labels on an instant
is($t->quarter_number, 4, 'quarter_number');
is($t->week_of_quarter, 11, 'week_of_quarter');
is($t->weekday_name, 'Thursday', 'weekday_name');
my $leap = Time::EarthMetric->parse('2026@366');
ok(!defined $leap->quarter_number && !defined $leap->week_of_quarter, 'the leap week has no quarter number');
is($leap->words, 'leap Wednesday 2026', 'leap week in words');
is(Time::EarthMetric::ordinal($_->[0]), $_->[1], "ordinal $_->[0]") for [1,'1st'],[2,'2nd'],[3,'3rd'],[4,'4th'],[11,'11th'],[12,'12th'],[13,'13th'],[21,'21st'],[22,'22nd'],[53,'53rd'],[111,'111th'],[101,'101st'];
is(Time::EarthMetric->from_words('the 3rd Monday of Spring 2026')->date, '2026@105', 'every third Monday of the quarter: day 105 in Q2');

done_testing;
