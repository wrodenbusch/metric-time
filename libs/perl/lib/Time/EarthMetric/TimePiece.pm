package Time::EarthMetric::TimePiece;

use 5.010;
use strict;
use warnings;
use Carp qw(croak);
use Exporter qw(import);
use Time::Piece ();
use Time::EarthMetric ();

our $VERSION = '0.1.0';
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

=cut
