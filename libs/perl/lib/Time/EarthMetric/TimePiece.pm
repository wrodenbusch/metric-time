package Time::EarthMetric::TimePiece;

use 5.010;
use strict;
use warnings;
use Carp qw(croak);
use Exporter qw(import);
use Time::Piece ();
use Time::EarthMetric ();

our $VERSION = '0.1';
our @EXPORT_OK = qw(emt_from_time_piece emt_to_time_piece);

# A Time::Piece (gmtime or localtime flavoured: both carry the same epoch) -> the instant.
sub emt_from_time_piece {
    my ($tp) = @_;
    croak 'emt_from_time_piece needs a Time::Piece' unless ref $tp && eval { $tp->isa('Time::Piece') };
    return Time::EarthMetric->from_epoch($tp->epoch);
}

# The instant as a UTC Time::Piece. Time::Piece holds whole seconds, so the instant is
# floored to the second (the nanoseconds are dropped, never rounded).
sub emt_to_time_piece {
    my ($emt) = @_;
    croak 'emt_to_time_piece needs a Time::EarthMetric' unless ref $emt && eval { $emt->isa('Time::EarthMetric') };
    return Time::Piece::gmtime($emt->epoch);
}

1;

__END__

=head1 NAME

Time::EarthMetric::TimePiece - convert between Time::Piece and Earth Metric Time

=head1 SYNOPSIS

    use Time::Piece;
    use Time::EarthMetric::TimePiece qw(emt_from_time_piece emt_to_time_piece);

    my $emt = emt_from_time_piece(gmtime);
    my $tp  = emt_to_time_piece($emt);      # UTC, floored to the second

=head1 DESCRIPTION

Converts between L<Time::Piece> (a core module) and L<Time::EarthMetric> through the instant.
Time::Piece holds whole seconds, so the conversion to it floors to the second.

=head1 FUNCTIONS

Exported on request.

=over 4

=item emt_from_time_piece($tp)

A Time::Piece, C<gmtime> or C<localtime> flavoured (both carry the same epoch), to a
L<Time::EarthMetric>.

=item emt_to_time_piece($emt)

A L<Time::EarthMetric> to a UTC Time::Piece, floored to the second (nanoseconds are dropped,
never rounded).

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
