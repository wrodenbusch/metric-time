#!/usr/bin/env perl
# Batch-protocol driver (see PROTOCOL.md) for libs/perl. Calls only the public API.
use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../../perl/lib";
use Time::EarthMetric qw(parse_time format_duration parse_duration spoken year_start year_length);
use Math::BigInt;
use Time::EarthMetric::TimePiece qw(emt_from_time_piece emt_to_time_piece);

my $T = 'Time::EarthMetric';
my $MIN64 = Math::BigInt->new('-9223372036854775808');
my $MAX64 = Math::BigInt->new('9223372036854775807');

sub answer {
    my @f = @_;
    my $op = $f[0];
    if ($op eq 'format') {
        my (undef, $form, $p, $ns) = @f;
        my $t = $T->from_unix_ns($ns);
        return $form eq 'stamp'      ? $t->stamp($p)
             : $form eq 'date'       ? $t->date
             : $form eq 'restricted' ? $t->restricted($p)
             : $form eq 'url'        ? $t->url($p)
             : $form eq 'short'      ? $t->short($p)
             : $form eq 'time'       ? $t->time($p)
             : $form eq 'clock'      ? $t->clock($p)
             : $form eq 'mjd'        ? $t->mjd($p)
             :                         'ERR';
    }
    return $T->parse($f[1])->unix_ns     if $op eq 'parse';
    return $T->parse_url($f[1])->unix_ns if $op eq 'parseurl';
    return '' . parse_time($f[1])        if $op eq 'time';
    if ($op eq 'fields') {
        my $t = $T->from_unix_ns($f[1]);
        return join ' ', $t->week_year, $t->day, $t->ns_of_day, $t->weekday, $t->week, $t->quarter,
            ($t->leap_week ? 1 : 0), ($t->long_year ? 1 : 0), $t->mjd_day;
    }
    return format_duration($f[3], $f[1], $f[2]) if $op eq 'duration';
    if ($op eq 'parseduration') {
        my $ns = parse_duration($f[1]);
        my $b = Math::BigInt->new("$ns");
        return ($b->bcmp($MIN64) >= 0 && $b->bcmp($MAX64) <= 0) ? $b->bstr : 'ERR';
    }
    return spoken($f[1]) if $op eq 'spoken';
    if ($op eq 'plusyears') {
        return $T->from_unix_ns($f[1])->plus_years($f[2], overflow => $f[3])->unix_ns;
    }
    return year_start($f[1]) . ' ' . year_length($f[1]) if $op eq 'yearinfo';
    return $T->from_fields($f[1], $f[2], $f[3])->unix_ns if $op eq 'fromfields';
    if ($op eq 'native') {  # through Time::Piece (scalar context: in list context emt_to_time_piece returns a 9-element list)
        my $tp = emt_to_time_piece($T->from_unix_ns($f[1]));
        return emt_from_time_piece($tp)->stamp(18);
    }
    return 'ERR';
}

binmode STDIN;
binmode STDOUT;
my @out;
while (my $line = <STDIN>) {
    chomp $line;
    my @f = split /\t/, $line, -1;
    my $a = eval { answer(@f) };
    push @out, defined $a ? $a : 'ERR';
}
print map { "$_\n" } @out;
