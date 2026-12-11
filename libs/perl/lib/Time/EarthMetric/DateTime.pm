package Time::EarthMetric::DateTime;

use 5.010;
use strict;
use warnings;
use Carp qw(croak);
use Exporter qw(import);
use Time::EarthMetric ();

our $VERSION = '0.1';
our @EXPORT_OK = qw(emt_from_datetime emt_to_datetime);

# DateTime is loaded on first use, so that this distribution does not depend on it.

# A DateTime in any time zone -> the instant it denotes. The conversion goes through the
# instant (whole POSIX seconds and nanoseconds), never through the calendar fields.
# During a leap second (23:59:60 UTC) DateTime reports the epoch of the following second;
# EMT follows POSIX and cannot represent leap seconds at all.
sub emt_from_datetime {
    my ($dt) = @_;
    croak 'emt_from_datetime needs a DateTime' unless ref $dt && eval { $dt->isa('DateTime') };
    croak 'a floating DateTime is not an instant: give it a time zone first'
        if $dt->time_zone->is_floating;
    return Time::EarthMetric->from_epoch($dt->epoch, $dt->nanosecond);
}

# The instant as a DateTime in UTC, with full nanosecond resolution.
sub emt_to_datetime {
    my ($emt) = @_;
    croak 'emt_to_datetime needs a Time::EarthMetric' unless ref $emt && eval { $emt->isa('Time::EarthMetric') };
    require DateTime;
    my $dt = DateTime->from_epoch(epoch => $emt->epoch, time_zone => 'UTC');
    $dt->set_nanosecond($emt->nanosecond);
    return $dt;
}

1;

__END__

=head1 NAME

Time::EarthMetric::DateTime - convert between DateTime and Earth Metric Time

=head1 SYNOPSIS

    use DateTime;
    use Time::EarthMetric::DateTime qw(emt_from_datetime emt_to_datetime);

    my $emt = emt_from_datetime(DateTime->now);
    my $dt  = emt_to_datetime(Time::EarthMetric->parse('2026@346.534'));   # UTC

=head1 DESCRIPTION

Both directions are exact to the nanosecond and go through the instant. The week-year of the
result equals C<< $dt->week_year >> B<in UTC>, not C<< $dt->year >>, and C<day> equals
C<< ($dt->week_number - 1) * 7 + $dt->day_of_week - 1 >> in UTC. A floating DateTime is refused.

L<DateTime> is not a prerequisite of this distribution; it is loaded on first use.

=head1 FUNCTIONS

Exported on request.

=over 4

=item emt_from_datetime($dt)

A L<DateTime> in any time zone (not floating) to a L<Time::EarthMetric>. During a leap second
(23:59:60 UTC) DateTime reports the epoch of the following second; EMT follows POSIX time and
has no leap seconds.

=item emt_to_datetime($emt)

A L<Time::EarthMetric> to a L<DateTime> in UTC, exact to the nanosecond.

=back

=head1 SEE ALSO

L<Time::EarthMetric>, L<https://earthmetrictime.org>

=head1 BUGS AND REPOSITORY

Source: L<https://github.com/wrodenbusch/metric-time> (directory F<libs/perl>).
Report bugs at L<https://github.com/wrodenbusch/metric-time/issues>.

=head1 AUTHOR

Earth Metric Time contributors

=head1 COPYRIGHT AND LICENSE

Copyright 2026 Earth Metric Time contributors.

Licensed under either of the MIT licence or the Apache License 2.0, at your option. The texts
are in the files F<LICENSE-MIT> and F<LICENSE-APACHE> of this distribution.

=cut
