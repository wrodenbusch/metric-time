use strict;
use warnings;
use File::Basename qw(dirname);
use File::Spec;
use JSON::PP ();

# The shared test suite. In order: $EMT_VECTORS; t/data/vectors.json, the copy shipped in the
# CPAN distribution; vectors/vectors.json at the repository root. t/00-vectors-copy.t checks that
# the shipped copy is byte-identical to the repository's when both are present.
sub vectors_path {
    return $ENV{EMT_VECTORS} if defined $ENV{EMT_VECTORS};
    my $shipped = File::Spec->catfile(dirname(__FILE__), 'data', 'vectors.json');
    return $shipped if -e $shipped;
    return repository_vectors_path();
}

sub repository_vectors_path {
    return File::Spec->catfile(dirname(__FILE__), (File::Spec->updir) x 3, 'vectors', 'vectors.json');
}

sub load_vectors {
    my $path = vectors_path();
    open my $fh, '<:raw', $path or die "cannot open the vectors at $path: $!";
    local $/;
    my $v = JSON::PP->new->utf8->decode(<$fh>);
    close $fh;
    return $v;
}

1;
