use strict;
use warnings;
use Test::More;
use File::Basename qw(dirname);
use lib dirname(__FILE__) . '/../lib';
use File::Spec;
require(File::Spec->rel2abs('lib.pl', dirname(__FILE__)));

use Time::EarthMetric;

my $v = load_vectors();

subtest 'Time::Piece' => sub {
    plan skip_all => 'Time::Piece is not installed' unless eval { require Time::EarthMetric::TimePiece; 1 };
    Time::EarthMetric::TimePiece->import(qw(emt_from_time_piece emt_to_time_piece));
    my ($n, $bad, $fields, $exact) = (0, 0, 0, 0);
    for my $r (@{ $v->{instants} }) {
        my $t  = Time::EarthMetric->from_unix_ns($r->{unix_ns});
        my $tp = emt_to_time_piece($t);
        my $back = emt_from_time_piece($tp);
        $n++;
        # Time::Piece holds whole seconds: the round trip is the instant floored to the second.
        my $floored = Time::EarthMetric->from_epoch($t->epoch);
        $bad++, diag("round trip differs for $r->{unix_ns}") unless $back == $floored && $tp->epoch == $t->epoch;
        $exact++ if $back == $t;
        # Cross-check against the C library's own ISO week fields where it formats four-digit years.
        if ($r->{week_year} >= 1000 && $r->{week_year} <= 9999) {
            $fields++;
            my $iso = $tp->strftime('%G %V %u');
            my $want = sprintf('%04d %02d %d', $t->week_year, $t->iso_week, $t->iso_weekday);
            $bad++, diag("strftime gives '$iso', EMT gives '$want' for $r->{unix_ns}") unless $iso eq $want;
        }
    }
    is($bad, 0, "Time::Piece: $n rows round-trip to the second ($exact exactly), $fields cross-checked against strftime %G %V %u");
    is($n, 6576, 'no rows skipped');
    my $local = Time::Piece::localtime(1796906937);
    is(emt_from_time_piece($local)->unix_ns, '1796906937000000000', 'a localtime Time::Piece gives the same instant');
    ok(!defined eval { emt_from_time_piece(1796906937) }, 'a plain number is refused');
};

subtest 'DateTime' => sub {
    plan skip_all => 'DateTime is not installed' unless eval { require DateTime; require Time::EarthMetric::DateTime; 1 };
    Time::EarthMetric::DateTime->import(qw(emt_from_datetime emt_to_datetime));
    my ($n, $bad) = (0, 0);
    for my $r (@{ $v->{instants} }) {
        my $t  = Time::EarthMetric->from_unix_ns($r->{unix_ns});
        my $dt = emt_to_datetime($t);
        $n++;
        $bad++, diag("round trip differs for $r->{unix_ns}") unless emt_from_datetime($dt) == $t;
        # DateTime's own ISO week fields, computed independently
        my ($wy, $wk) = $dt->week;
        my ($rd_days) = $dt->utc_rd_values;    # Rata Die day; MJD = RD - 678576
        $bad++, diag("DateTime week fields differ for $r->{unix_ns}")
            unless $wy == $t->week_year && $wk == $t->iso_week && $dt->day_of_week == $t->iso_weekday
            && $rd_days - 678_576 == $t->mjd_day;
    }
    is($bad, 0, "DateTime: $n rows round-trip exactly and agree with DateTime's week_year, week_number, day_of_week and MJD");
    is($n, 6576, 'no rows skipped');
    my $paris = DateTime->new(year => 2027, month => 1, day => 1, hour => 0, minute => 30, time_zone => 'Europe/Paris');
    is(emt_from_datetime($paris)->stamp(3), '2026@367.979', 'a zoned DateTime converts through the instant');
    ok(!defined eval { emt_from_datetime(DateTime->new(year => 2026)) }, 'a floating DateTime is refused');
    is(emt_to_datetime(Time::EarthMetric->parse('2026@346.534'))->iso8601, '2026-12-10T12:48:57', 'to_datetime is UTC');
    is(emt_to_datetime(Time::EarthMetric->parse('2026@346.534'))->time_zone->name, 'UTC', '... in the UTC zone');
};

done_testing;
